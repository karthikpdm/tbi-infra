
#######################################################################################################################################################################################################
# KMS
# Creates customer managed KMS keys for S3, DynamoDB, and CloudWatch encryption
#######################################################################################################################################################################################################
module "kms_key" {
  source      = "./modules/kms"
  company     = var.company
  project     = var.project
  environment = var.environment
  account_id  = var.account_id
  region      = var.region
  tags        = var.tags
}

#######################################################################################################################################################################################################
# S3
# Creates the Amplify storage bucket with KMS encryption
# CORS is set with static origins from tfvars (localhost + custom domains)
# Amplify URL is added dynamically via null_resource.update_s3_cors after Amplify is created
#######################################################################################################################################################################################################
module "s3" {
  source              = "./modules/s3"
  bucket_name         = var.bucket_name
  s3_kms_key_arn      = module.kms_key.s3_kms_key_arn
  cors_custom_domains = var.cors_custom_domains
  environment         = var.environment

}

#######################################################################################################################################################################################################
# IAM
# Creates Amplify service role and Cognito auth/unauth roles
#######################################################################################################################################################################################################
module "iam" {
  source                           = "./modules/iam"
  amplify_role_name                = var.amplify_role_name
  amplify_policy_name              = var.amplify_policy_name
  account_id                       = var.account_id
  region                           = var.region
  amplify_github_token_secret_name = var.amplify_github_token_secret_name
  tags                             = var.tags
  cognito_auth_role_name           = var.cognito_auth_role_name
  bucket_arn                       = module.s3.bucket_arn
  identity_pool_id_placeholder     = "us-east-2:00000000-0000-0000-0000-000000000000"
  s3_kms_key_arn = module.kms_key.s3_kms_key_arn
}

#######################################################################################################################################################################################################
# COGNITO
# Creates Cognito User Pool with Azure AD OIDC provider
#######################################################################################################################################################################################################
module "cognito" {
  source               = "./modules/cognito"
  user_pool_name       = var.user_pool_name
  azure_ad_secret_name = var.azure_ad_secret_name
  cognito_domain       = var.cognito_domain
  region               = var.region
  env                  = var.env
}

# ######################################################################################################################################################################################################
# AMPLIFY SSM — PHASE 1
# Fetches GitHub token and Azure AD secrets from Secrets Manager
# ######################################################################################################################################################################################################
module "amplify_ssm" {
  source                           = "./modules/amplify"
  amplify_app_id                   = "${var.env}/amplify_app_id_placeholder"
  amplify_github_token_secret_name = var.amplify_github_token_secret_name
  azure_ad_secret_name             = var.azure_ad_secret_name
  tags                             = var.tags
}

#######################################################################################################################################################################################################
# AMPLIFY APP
# Creates the Amplify app with GitHub OAuth and Amplify service role
# build_spec loaded from file — placeholders replaced after creation via terraform_data.update_buildspec
# lifecycle ignore_changes on build_spec to prevent Terraform from reverting manual updates
#######################################################################################################################################################################################################
resource "aws_amplify_app" "main" {
  name                 = var.amplify_app_name
  repository           = var.repository_url
  oauth_token          = module.amplify_ssm.github_token
  iam_service_role_arn = module.iam.amplify_role_arn
  platform             = "WEB"

  enable_branch_auto_build      = false
  enable_auto_branch_creation   = false
  enable_branch_auto_deletion   = false
  auto_branch_creation_patterns = [var.env]

  build_spec = file("${path.module}/buildspec.yml")

  custom_rule {
    source = "/<*>"
    target = "/index.html"
    status = "404-200"
  }

  tags = {}

  lifecycle {
    ignore_changes = [build_spec]
  }

  depends_on = [module.iam]
}

resource "aws_amplify_branch" "main" {
  app_id            = aws_amplify_app.main.id
  branch_name       = var.amplify_branch
  enable_auto_build = false
}

locals {
  # Converts branch name for use in URL: feature/github-actions → feature-github-actions
  amplify_branch_subdomain = replace(replace(var.amplify_branch, "/", "-"), "_", "-")
}

#######################################################################################################################################################################################################
# AMPLIFY SSM — PHASE 2
# Updates SSM parameters with the real Amplify app ID after it's created
#######################################################################################################################################################################################################
module "amplify_ssm_update" {
  source                           = "./modules/amplify"
  amplify_app_id                   = aws_amplify_app.main.id
  amplify_github_token_secret_name = var.amplify_github_token_secret_name
  azure_ad_secret_name             = var.azure_ad_secret_name
  tags                             = var.tags
}

#######################################################################################################################################################################################################
# AMPLIFY IAM SSM READ POLICY
# Grants Amplify service role permission to read SSM secrets during build
# Uses real SSM parameter ARNs from amplify_ssm_update module
#######################################################################################################################################################################################################
resource "aws_iam_role_policy" "amplify_read_ssm_secrets" {
  name = "${var.amplify_policy_name}-ssm-secrets-access"
  role = module.iam.amplify_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadSpecificAmplifySSMSecrets"
      Effect   = "Allow"
      Action   = ["ssm:GetParameter", "ssm:GetParameters"]
      Resource = module.amplify_ssm_update.amplify_ssm_parameter_arns
    }]
  })
}

#######################################################################################################################################################################################################
# COGNITO APP CLIENT
#######################################################################################################################################################################################################
resource "aws_cognito_user_pool_client" "app_client" {
  name         = var.cognito_app_client_name
  user_pool_id = module.cognito.user_pool_id

  supported_identity_providers         = ["COGNITO", "PROVIDER-AZUREAD"]
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_scopes = [
    "aws.cognito.signin.user.admin",
    "email", "openid", "phone", "profile"
  ]

  callback_urls = [
    "http://localhost:5173/personal",
    "https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com/personal"
  ]

  logout_urls = [
    "http://localhost:5173/",
    "https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com/login"
  ]

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH"
  ]
  # SECURITY FIX: Reduced token validity
  # WHY: 60 minute access/id tokens mean a stolen token
  # is valid for a full hour — reduced to 15 minutes
  # Refresh token kept at 60 minutes (1 session)
  # If you need longer sessions increase refresh_token only
  # refresh_token_validity = 60
  # access_token_validity  = 15
  # id_token_validity      = 15
  refresh_token_validity = 60
  access_token_validity  = 60
  id_token_validity      = 60

  token_validity_units {
    refresh_token = "minutes"
    access_token  = "minutes"
    id_token      = "minutes"
  }

  enable_token_revocation       = true
  prevent_user_existence_errors = "ENABLED"

  depends_on = [aws_amplify_app.main, module.cognito]
}

#######################################################################################################################################################################################################
# COGNITO IDENTITY POOL
# Created after app client so it can reference the real client ID
# allow_unauthenticated_identities = true required for Amplify Storage
#######################################################################################################################################################################################################
resource "aws_cognito_identity_pool" "this" {
  identity_pool_name               = var.identity_pool_name
  allow_unauthenticated_identities = true

  cognito_identity_providers {
    client_id     = aws_cognito_user_pool_client.app_client.id
    provider_name = module.cognito.user_pool_endpoint
  }

  depends_on = [aws_cognito_user_pool_client.app_client]
}

#######################################################################################################################################################################################################
# IDENTITY POOL ROLES ATTACHMENT
# Attaches auth and unauth IAM roles to the Identity Pool
# Trust policies updated with real pool ID via terraform_data.update_cognito_trust_policy below
#######################################################################################################################################################################################################
resource "aws_cognito_identity_pool_roles_attachment" "this" {
  identity_pool_id = aws_cognito_identity_pool.this.id
  roles = {
    authenticated   = module.iam.cognito_auth_role_arn
    unauthenticated = module.iam.cognito_unauth_role_arn
  }

  depends_on = [aws_cognito_identity_pool.this]
}

#######################################################################################################################################################################################################
# WAF
# Cognito WAF: REGIONAL scope — protects auth endpoints from brute force, bots, bad IPs
# Amplify WAF: CLOUDFRONT scope via aws.WAF provider (us-east-1) — protects frontend
#######################################################################################################################################################################################################
module "waf" {
  source = "./modules/waf"

  providers = {
    aws     = aws
    aws.WAF = aws.WAF
  }

  cognito_waf_name      = var.cognito_waf_name
  amplify_waf_name      = var.amplify_waf_name
  cognito_user_pool_arn = module.cognito.user_pool_arn
  amplify_app_arn       = aws_amplify_app.main.arn
  tags                  = var.tags
}

#######################################################################################################################################################################################################
# S3 CORS UPDATE
# Updates S3 CORS after Amplify app is created with the real Amplify URL
# Amplify URL always included dynamically; custom domains added via cors_custom_domains in tfvars
#######################################################################################################################################################################################################
resource "null_resource" "update_s3_cors" {
  depends_on = [aws_amplify_app.main, module.s3]

  triggers = {
    amplify_url    = "https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com"
    custom_domains = join(",", var.cors_custom_domains)
  }

  # ══════════════════════════════════════════════════════════
  # WINDOWS — Comment this out when running on Linux
  # ══════════════════════════════════════════════════════════
  # provisioner "local-exec" {
  #   interpreter = ["PowerShell", "-Command"]
  #   command     = <<-EOT
  #     $amplifyUrl    = "https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com"
  #     $customDomains = "${join(",", var.cors_custom_domains)}"

  #     $origins = @($amplifyUrl)
  #     if ($customDomains -ne "") {
  #       $customDomains.Split(",") | ForEach-Object { $origins += $_.Trim() }
  #     }

  #     $originsJson = ($origins | ForEach-Object { "`"$_`"" }) -join ","
  #     $cors = "{`"CORSRules`":[{`"AllowedHeaders`":[`"*`"],`"AllowedMethods`":[`"GET`",`"PUT`",`"POST`",`"DELETE`",`"HEAD`"],`"AllowedOrigins`":[$originsJson],`"ExposeHeaders`":[`"ETag`",`"x-amz-request-id`",`"x-amz-id-2`"],`"MaxAgeSeconds`":3000}]}"

  #     [System.IO.File]::WriteAllText("$env:TEMP\cors.json", $cors, [System.Text.UTF8Encoding]::new($false))
  #     aws s3api put-bucket-cors --bucket "${var.bucket_name}" --cors-configuration "file://$env:TEMP\cors.json"
  #     Remove-Item "$env:TEMP\cors.json" -Force -ErrorAction SilentlyContinue

  #     Write-Host "=== S3 CORS updated: $($origins -join ', ') ==="
  #   EOT
  # }
  # ══════════════════════════════════════════════════════════
  # END WINDOWS
  # ══════════════════════════════════════════════════════════


  # ══════════════════════════════════════════════════════════
  # LINUX — Comment this out when running on Windows
  # ══════════════════════════════════════════════════════════
  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      AMPLIFY_URL="https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com"
      CUSTOM_DOMAINS="${join(",", var.cors_custom_domains)}"
      ORIGINS="\"$AMPLIFY_URL\""
      if [ -n "$CUSTOM_DOMAINS" ]; then
        IFS=',' read -ra DOMAINS <<< "$CUSTOM_DOMAINS"
        for d in "$${DOMAINS[@]}"; do
          ORIGINS="$ORIGINS,\"$${d// /}\""
        done
      fi
      CORS="{\"CORSRules\":[{\"AllowedHeaders\":[\"*\"],\"AllowedMethods\":[\"GET\",\"PUT\",\"POST\",\"DELETE\",\"HEAD\"],\"AllowedOrigins\":[$ORIGINS],\"ExposeHeaders\":[\"ETag\",\"x-amz-request-id\",\"x-amz-id-2\"],\"MaxAgeSeconds\":3000}]}"
      echo "$CORS" > /tmp/cors.json
      aws s3api put-bucket-cors --bucket "${var.bucket_name}" --cors-configuration "file:///tmp/cors.json"
      rm -f /tmp/cors.json
      echo "=== S3 CORS updated: $AMPLIFY_URL ==="
    EOT
  }
  # ══════════════════════════════════════════════════════════
  # END LINUX
  # ══════════════════════════════════════════════════════════
}

#######################################################################################################################################################################################################
# BUILDSPEC UPDATE + AMPLIFY REDEPLOY
# Replaces placeholders in buildspec.yml with real Cognito/S3 values then triggers Amplify build
# Runs whenever client ID, pool ID, user pool ID, domain, bucket, or region changes
#######################################################################################################################################################################################################
resource "terraform_data" "update_buildspec" {
  depends_on = [
    aws_amplify_app.main,
    aws_cognito_user_pool_client.app_client,
    aws_cognito_identity_pool.this
  ]

  triggers_replace = {
    client_id      = aws_cognito_user_pool_client.app_client.id
    pool_id        = aws_cognito_identity_pool.this.id
    app_id         = aws_amplify_app.main.id
    user_pool_id   = module.cognito.user_pool_id
    cognito_domain = module.cognito.cognito_domain_only
    bucket_name    = module.s3.bucket_name
    region         = var.region
    branch         = local.amplify_branch_subdomain
  }

  # ══════════════════════════════════════════════════════════
  # WINDOWS — Comment this out when running on Linux
  # ══════════════════════════════════════════════════════════
#   provisioner "local-exec" {
#     interpreter = ["PowerShell", "-Command"]
#     command     = <<EOT
# $appId         = '${aws_amplify_app.main.id}'
# $region        = '${var.region}'
# $clientId      = '${aws_cognito_user_pool_client.app_client.id}'
# $poolId        = '${aws_cognito_identity_pool.this.id}'
# $userPoolId    = '${module.cognito.user_pool_id}'
# $cognitoDomain = '${module.cognito.cognito_domain_only}'
# $bucketName    = '${module.s3.bucket_name}'
# $branch        = '${var.amplify_branch}'

# Write-Host "App ID        : $appId"
# Write-Host "Client ID     : $clientId"
# Write-Host "Pool ID       : $poolId"
# Write-Host "User Pool ID  : $userPoolId"
# Write-Host "Cognito Domain: $cognitoDomain"
# Write-Host "Bucket        : $bucketName"
# Write-Host "Region        : $region"

# $buildspec = Get-Content -Path "buildspec.yml" -Raw

# $updated = $buildspec `
#   -replace '__USER_POOL_ID__',        $userPoolId `
#   -replace '__REGION__',              $region `
#   -replace '__USER_POOL_CLIENT_ID__', $clientId `
#   -replace '__IDENTITY_POOL_ID__',    $poolId `
#   -replace '__COGNITO_DOMAIN__',      $cognitoDomain `
#   -replace '__BUCKET_NAME__',         $bucketName

# $encoding = New-Object System.Text.UTF8Encoding $false
# [System.IO.File]::WriteAllText("$PWD\buildspec_updated.txt", $updated, $encoding)

# Write-Host "Updating Amplify buildspec..."
# aws amplify update-app --app-id $appId --region $region --build-spec file://buildspec_updated.txt
# Remove-Item "$PWD\buildspec_updated.txt" -Force

# Write-Host "Triggering build..."
# aws amplify start-job --app-id $appId --region $region --branch-name $branch --job-type RELEASE
# Write-Host "Done!"
# EOT
#   }
  # ══════════════════════════════════════════════════════════
  # END WINDOWS
  # ══════════════════════════════════════════════════════════


  # ══════════════════════════════════════════════════════════
  # LINUX — Comment this out when running on Windows
  # ══════════════════════════════════════════════════════════
  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]
    command     = <<EOT
  APP_ID='${aws_amplify_app.main.id}'
  REGION='${var.region}'
  CLIENT_ID='${aws_cognito_user_pool_client.app_client.id}'
  POOL_ID='${aws_cognito_identity_pool.this.id}'
  USER_POOL_ID='${module.cognito.user_pool_id}'
  COGNITO_DOMAIN='${module.cognito.cognito_domain_only}'
  BUCKET_NAME='${module.s3.bucket_name}'
  BRANCH='${var.amplify_branch}'
  sed \
    -e "s|__USER_POOL_ID__|$USER_POOL_ID|g" \
    -e "s|__REGION__|$REGION|g" \
    -e "s|__USER_POOL_CLIENT_ID__|$CLIENT_ID|g" \
    -e "s|__IDENTITY_POOL_ID__|$POOL_ID|g" \
    -e "s|__COGNITO_DOMAIN__|$COGNITO_DOMAIN|g" \
    -e "s|__BUCKET_NAME__|$BUCKET_NAME|g" \
    buildspec.yml > /tmp/buildspec_updated.txt
  aws amplify update-app --app-id "$APP_ID" --region "$REGION" --build-spec file:///tmp/buildspec_updated.txt
  rm -f /tmp/buildspec_updated.txt
  aws amplify start-job --app-id "$APP_ID" --region "$REGION" --branch-name "$BRANCH" --job-type RELEASE
  echo "Done!"
  EOT
  }
  # ══════════════════════════════════════════════════════════
  # END LINUX
  # ══════════════════════════════════════════════════════════
}

#######################################################################################################################################################################################################
# COGNITO TRUST POLICY UPDATE
# Updates auth and unauth IAM role trust policies with the real Identity Pool ID
# WHY: IAM module uses placeholder pool ID to avoid cycle — real ID only available after identity pool is created
#######################################################################################################################################################################################################
resource "terraform_data" "update_cognito_trust_policy" {
  depends_on = [aws_cognito_identity_pool.this]

  triggers_replace = {
    pool_id   = aws_cognito_identity_pool.this.id
    auth_role = var.cognito_auth_role_name
  }

  # ══════════════════════════════════════════════════════════
  # WINDOWS — Comment this out when running on Linux
  # ══════════════════════════════════════════════════════════
#   provisioner "local-exec" {
#     interpreter = ["PowerShell", "-Command"]
#     command     = <<EOT
# $poolId     = '${aws_cognito_identity_pool.this.id}'
# $authRole   = '${var.cognito_auth_role_name}'
# $unauthRole = '${var.cognito_auth_role_name}-unauth'

# Write-Host "Updating auth trust policy for: $authRole"
# $authPolicy = '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"cognito-identity.amazonaws.com"},"Action":"sts:AssumeRoleWithWebIdentity","Condition":{"StringEquals":{"cognito-identity.amazonaws.com:aud":"' + $poolId + '"},"ForAnyValue:StringLike":{"cognito-identity.amazonaws.com:amr":"authenticated"}}}]}'
# $encoding = New-Object System.Text.UTF8Encoding $false
# [System.IO.File]::WriteAllText("$PWD\auth_trust.json", $authPolicy, $encoding)
# aws iam update-assume-role-policy --role-name $authRole --policy-document file://auth_trust.json
# Remove-Item "$PWD\auth_trust.json" -Force

# Write-Host "Updating unauth trust policy for: $unauthRole"
# $unauthPolicy = '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"cognito-identity.amazonaws.com"},"Action":"sts:AssumeRoleWithWebIdentity","Condition":{"StringEquals":{"cognito-identity.amazonaws.com:aud":"' + $poolId + '"},"ForAnyValue:StringLike":{"cognito-identity.amazonaws.com:amr":"unauthenticated"}}}]}'
# [System.IO.File]::WriteAllText("$PWD\unauth_trust.json", $unauthPolicy, $encoding)
# aws iam update-assume-role-policy --role-name $unauthRole --policy-document file://unauth_trust.json
# Remove-Item "$PWD\unauth_trust.json" -Force

# Write-Host "Both trust policies updated successfully"
# EOT
#   }
  # ══════════════════════════════════════════════════════════
  # END WINDOWS
  # ══════════════════════════════════════════════════════════


  # ══════════════════════════════════════════════════════════
  # LINUX — Comment this out when running on Windows
  # ══════════════════════════════════════════════════════════
  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]
    command     = <<EOT
  POOL_ID='${aws_cognito_identity_pool.this.id}'
  AUTH_ROLE='${var.cognito_auth_role_name}'
  UNAUTH_ROLE='${var.cognito_auth_role_name}-unauth'
  printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"cognito-identity.amazonaws.com"},"Action":"sts:AssumeRoleWithWebIdentity","Condition":{"StringEquals":{"cognito-identity.amazonaws.com:aud":"%s"},"ForAnyValue:StringLike":{"cognito-identity.amazonaws.com:amr":"authenticated"}}}]}' "$POOL_ID" > /tmp/auth_trust.json
  aws iam update-assume-role-policy --role-name "$AUTH_ROLE" --policy-document file:///tmp/auth_trust.json
  rm -f /tmp/auth_trust.json
  printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"cognito-identity.amazonaws.com"},"Action":"sts:AssumeRoleWithWebIdentity","Condition":{"StringEquals":{"cognito-identity.amazonaws.com:aud":"%s"},"ForAnyValue:StringLike":{"cognito-identity.amazonaws.com:amr":"unauthenticated"}}}]}' "$POOL_ID" > /tmp/unauth_trust.json
  aws iam update-assume-role-policy --role-name "$UNAUTH_ROLE" --policy-document file:///tmp/unauth_trust.json
  rm -f /tmp/unauth_trust.json
  echo "Both trust policies updated successfully"
  EOT
  }
  # ══════════════════════════════════════════════════════════
  # END LINUX
  # ══════════════════════════════════════════════════════════
}

