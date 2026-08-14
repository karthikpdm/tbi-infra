############################################
# COMMON — used across all modules
############################################
variable "company"     { type = string }
variable "project"     { type = string }
variable "environment" { type = string }
variable "account_id"  { type = string }
variable "region"      { type = string }
variable "env"         { type = string }

variable "tags" {
  type    = map(string)
  default = {}
}



############################################
# S3
############################################
variable "bucket_name" {
  description = "S3 bucket name for Amplify storage"
  type        = string
}

variable "cors_custom_domains" {
  description = "CORS origins — add localhost and custom domains here. Amplify URL added automatically via null_resource"
  type        = list(string)
  default     = []
}

############################################
# IAM
############################################
variable "amplify_role_name" {
  description = "IAM role name for Amplify service"
  type        = string
}

variable "amplify_policy_name" {
  description = "IAM policy name for Amplify service"
  type        = string
}

variable "cognito_auth_role_name" {
  description = "IAM role name for Cognito authenticated users"
  type        = string
}

variable "amplify_github_token_secret_name" {
  description = "Secrets Manager secret name for GitHub OAuth token"
  type        = string
}

############################################
# COGNITO
############################################
variable "user_pool_name" {
  description = "Cognito User Pool name"
  type        = string
}

variable "identity_pool_name" {
  description = "Cognito Identity Pool name"
  type        = string
}

variable "cognito_domain" {
  description = "Cognito hosted UI domain prefix"
  type        = string
}

variable "cognito_app_client_name" {
  description = "Cognito User Pool app client name"
  type        = string
}

variable "azure_ad_secret_name" {
  description = "Secrets Manager secret name for Azure AD OIDC client credentials"
  type        = string
}

############################################
# AMPLIFY
############################################
variable "amplify_app_name" {
  description = "Amplify app name"
  type        = string
}

variable "repository_url" {
  description = "GitHub repository URL for Amplify"
  type        = string
}

variable "amplify_branch" {
  description = "Git branch to deploy e.g. feature/github-actions"
  type        = string
}

############################################
# WAF
############################################
variable "cognito_waf_name" {
  description = "WAF name for Cognito User Pool protection — REGIONAL scope"
  type        = string
}

variable "amplify_waf_name" {
  description = "WAF name for Amplify app protection — CLOUDFRONT scope"
  type        = string
}