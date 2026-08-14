############################################
# COGNITO MODULE — variables.tf
############################################

variable "user_pool_name" {
  description = "Cognito User Pool name — must match the pool name referenced by backend Lambda data sources"
  type        = string
}

variable "cognito_domain" {
  description = "Cognito hosted UI domain prefix — must be globally unique. Full URL: {domain}.auth.{region}.amazoncognito.com"
  type        = string
}

variable "region" {
  description = "AWS region — used to construct the Cognito hosted UI domain URL"
  type        = string
}

variable "env" {
  description = "Environment name e.g. test, dev — used for resource naming"
  type        = string
}

variable "azure_ad_secret_name" {
  description = "Secrets Manager secret name containing Azure AD OIDC credentials as JSON with keys: client_id, client_secret, tenant_id"
  type        = string
}

variable "amplify_branch" {
  description = "Amplify branch subdomain e.g. feature-github-actions — used for callback URL construction"
  type        = string
  default     = "feature-github-actions"
}