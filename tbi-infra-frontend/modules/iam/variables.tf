############################################
# IAM MODULE — variables.tf
############################################

variable "amplify_role_name" {
  description = "IAM role name for Amplify service — assumes amplify.amazonaws.com principal"
  type        = string
}

variable "amplify_policy_name" {
  description = "IAM policy name for Amplify CloudWatch logging — attached to amplify_role"
  type        = string
}

variable "account_id" {
  description = "AWS account ID — used to scope IAM policy resource ARNs"
  type        = string
}

variable "region" {
  description = "AWS region — used to scope IAM policy resource ARNs"
  type        = string
}

variable "amplify_github_token_secret_name" {
  description = "Secrets Manager secret name for GitHub token — used to scope the secrets read policy to this specific secret"
  type        = string
}

variable "cognito_auth_role_name" {
  description = "IAM role name for Cognito authenticated users — trust policy uses placeholder pool ID initially, updated with real ID via terraform_data"
  type        = string
}

variable "bucket_arn" {
  description = "Amplify S3 storage bucket ARN — used to scope S3 access policies for auth and unauth roles"
  type        = string
}

variable "identity_pool_id_placeholder" {
  description = "Placeholder Identity Pool ID used in IAM trust policy to break the IAM → Identity Pool cycle. Real ID injected after pool is created via terraform_data.update_cognito_trust_policy in root main.tf"
  type        = string
  default     = "us-east-2:00000000-0000-0000-0000-000000000000"
}

variable "tags" {
  description = "Resource tags applied to all IAM roles and policies"
  type        = map(string)
  default     = {}
}

# ADDED: KMS key ARN for authenticated user download permission
# WHY: Authenticated users need kms:Decrypt to download
# KMS-encrypted evidence files from S3
variable "s3_kms_key_arn" {
  description = "S3 KMS key ARN — grants authenticated Cognito users kms:Decrypt to download encrypted evidence files"
  type        = string
}