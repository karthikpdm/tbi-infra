############################################
# COGNITO MODULE — outputs.tf
############################################

output "user_pool_id" {
  description = "Cognito User Pool ID — used in Lambda env vars (USER_POOL_ID) and frontend Amplify config"
  value       = aws_cognito_user_pool.this.id
}

output "user_pool_arn" {
  description = "Cognito User Pool ARN — used by WAF to associate the REGIONAL web ACL for auth endpoint protection"
  value       = aws_cognito_user_pool.this.arn
}

output "user_pool_endpoint" {
  description = "Cognito User Pool endpoint — used as provider_name in the Cognito Identity Pool to link the User Pool"
  value       = aws_cognito_user_pool.this.endpoint
}

output "cognito_domain_url" {
  description = "Full Cognito hosted UI URL — used in frontend Amplify config for SSO login redirect"
  value       = "https://${aws_cognito_user_pool_domain.this.domain}.auth.${var.region}.amazoncognito.com"
}

output "cognito_domain_only" {
  description = "Cognito domain without https:// — used in buildspec.yml placeholder replacement for COGNITO_DOMAIN env var"
  value       = "${aws_cognito_user_pool_domain.this.domain}.auth.${var.region}.amazoncognito.com"
}