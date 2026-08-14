############################################
# COMMON
############################################
output "aws_region" {
  description = "AWS region where resources are deployed"
  value       = var.region
}

############################################
# COGNITO
############################################
output "cognito_user_pool_id" {
  description = "Cognito User Pool ID — used in Lambda env vars and frontend config"
  value       = module.cognito.user_pool_id
}

output "cognito_user_pool_client_id" {
  description = "Cognito App Client ID — used in frontend Amplify config"
  value       = aws_cognito_user_pool_client.app_client.id
}

output "cognito_identity_pool_id" {
  description = "Cognito Identity Pool ID — used for Amplify Storage auth"
  value       = aws_cognito_identity_pool.this.id
}

output "cognito_domain_url" {
  description = "Cognito hosted UI full URL — used for SSO login redirect"
  value       = module.cognito.cognito_domain_url
}

############################################
# S3
############################################
output "s3_bucket_name" {
  description = "Amplify storage S3 bucket name — used in frontend config"
  value       = module.s3.bucket_name
}

############################################
# AMPLIFY
############################################
output "amplify_app_id" {
  description = "Amplify app ID — used to construct branch URL and trigger builds"
  value       = aws_amplify_app.main.id
}

output "amplify_app_url" {
  description = "Amplify branch URL — used for CORS, Cognito callbacks, and QuickSight domain"
  value       = "https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com"
}