
############################################
# AZURE AD SECRET
# Reads Azure AD OIDC credentials from Secrets Manager and tenant_id to federate with Azure AD for SSO login
############################################
data "aws_secretsmanager_secret" "azure_ad" {
  name = var.azure_ad_secret_name
}

data "aws_secretsmanager_secret_version" "azure_ad" {
  secret_id = data.aws_secretsmanager_secret.azure_ad.id
}

locals {
  # Parses JSON secret into map for individual key access
  azure_ad = jsondecode(data.aws_secretsmanager_secret_version.azure_ad.secret_string)
}

############################################
# COGNITO USER POOL
# Central auth store for all users
# username_attributes = ["email"] — users log in with email not username
# auto_verified_attributes = [] — no auto verification since SSO handles it
# mfa_configuration = "OFF" — SSO via Azure AD handles MFA
# custom attributes: azure_sub (Azure AD subject), roles (user roles from Azure AD)
############################################
resource "aws_cognito_user_pool" "this" {
  name                     = var.user_pool_name
  username_attributes      = ["email"]
  auto_verified_attributes = []

  email_configuration {
    email_sending_account = "COGNITO_DEFAULT"
  }

  # Disable verification before update — SSO users don't go through email verification
  user_attribute_update_settings {
    attributes_require_verification_before_update = []
  }

  # Standard email attribute — required for all users
  schema {
    name                = "email"
    attribute_data_type = "String"
    required            = true
    mutable             = true
    string_attribute_constraints {
      min_length = "0"
      max_length = "2048"
    }
  }

  # Azure AD subject ID — used by preSignUp Lambda to link SSO user to local user
  schema {
    name                     = "azure_sub"
    attribute_data_type      = "String"
    mutable                  = true
    required                 = false
    developer_only_attribute = false
    string_attribute_constraints {
      min_length = "0"
      max_length = "2048"
    }
  }

  # User roles from Azure AD — used by Lambdas for authorization (DEM-Administrator, DEM-Agent)
  schema {
    name                     = "roles"
    attribute_data_type      = "String"
    mutable                  = true
    required                 = false
    developer_only_attribute = false
    string_attribute_constraints {
      min_length = "0"
      max_length = "2048"
    }
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  mfa_configuration = "OFF"

  password_policy {
    minimum_length                   = 8
    require_lowercase                = true
    require_numbers                  = true
    require_symbols                  = true
    require_uppercase                = true
    temporary_password_validity_days = 7
  }

  # # SECURITY FIX: Enable advanced security mode
  # # WHY: Detects compromised credentials, enables adaptive
  # # authentication, and provides risk-based auth controls
  # # AUDIT mode logs but doesn't block — change to ENFORCED
  # # once you have reviewed the CloudWatch logs and confirmed
  # # no false positives on legitimate SSO logins
  # user_pool_add_ons {
  #   advanced_security_mode = "AUDIT"
  # }

  lifecycle {
    ignore_changes = [user_attribute_update_settings]
  }
}

############################################
# AZURE AD OIDC IDENTITY PROVIDER
# Configures Cognito to federate with Azure AD via OIDC
# provider_name = "PROVIDER-AZUREAD" — must match the name
# used in the frontend auth.ts OIDC config and preSignUp Lambda
############################################
resource "aws_cognito_identity_provider" "azure_ad" {
  user_pool_id  = aws_cognito_user_pool.this.id
  provider_name = "PROVIDER-AZUREAD"
  provider_type = "OIDC"

  provider_details = {
    client_id                     = local.azure_ad["client_id"]
    client_secret                 = local.azure_ad["client_secret"]
    attributes_request_method     = "GET"
    oidc_issuer                   = "https://login.microsoftonline.com/${local.azure_ad["tenant_id"]}/v2.0"
    authorize_scopes              = "openid email profile"
    attributes_url_add_attributes = "false"
  }

  attribute_mapping = {
    "custom:azure_sub" = "sub"
    "custom:roles"     = "roles"
    "email"            = "upn"
    "family_name"      = "family_name"
    "given_name"       = "given_name"
    "name"             = "name"
    "username"         = "sub"
  }
}

############################################
# COGNITO USER POOL DOMAIN
# Creates the hosted UI domain for OAuth2/OIDC flows
# Format: https://{cognito_domain}.auth.{region}.amazoncognito.com
# WHY: Required for the SSO login redirect — Amplify frontend
# redirects to this domain for Azure AD login then back to the app
############################################
resource "aws_cognito_user_pool_domain" "this" {
  domain       = var.cognito_domain
  user_pool_id = aws_cognito_user_pool.this.id
}