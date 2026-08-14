
############################################
# GITHUB TOKEN
# Fetches the GitHub OAuth token from Secrets Manager
# The secret is pre-created manually in Secrets Manager
############################################
data "aws_secretsmanager_secret" "github_token" {
  name = var.amplify_github_token_secret_name
}

data "aws_secretsmanager_secret_version" "github_token" {
  secret_id = data.aws_secretsmanager_secret.github_token.id
}

############################################
# AZURE AD SECRETS
# Fetches Azure AD OIDC credentials from Secrets Manager to configure the OIDC identity provider for SSO login
# The secret is pre-created manually in Secrets Manager
############################################
data "aws_secretsmanager_secret" "api_secrets" {
  name = var.azure_ad_secret_name
}

data "aws_secretsmanager_secret_version" "api_secrets" {
  secret_id = data.aws_secretsmanager_secret.api_secrets.id
}

locals {
  # Parses the JSON secret string into a map so individual
  # keys (client_id, client_secret) can be referenced
  api_secrets = jsondecode(data.aws_secretsmanager_secret_version.api_secrets.secret_string)
}

############################################
# SSM PARAMETERS — Amplify Hosting Secrets
# Stores Azure AD credentials as SSM SecureString parameters
# under the Amplify-specific path /amplify/shared/{appId}/
# WHY: Amplify Gen2 reads secrets from this exact SSM path
# at build time and injects them as environment variables
# into the frontend build (used in auth.ts as secret())
############################################
resource "aws_ssm_parameter" "api_client_id_branch" {
  name      = "/amplify/shared/${var.amplify_app_id}/API_CLIENT_ID"
  type      = "SecureString"
  value     = local.api_secrets["client_id"]
  overwrite = true
  tags      = var.tags
}

resource "aws_ssm_parameter" "api_client_secret_branch" {
  name      = "/amplify/shared/${var.amplify_app_id}/API_CLIENT_SECRET"
  type      = "SecureString"
  value     = local.api_secrets["client_secret"]
  overwrite = true
  tags      = var.tags
}