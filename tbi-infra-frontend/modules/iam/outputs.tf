

output "cognito_auth_role_arn" {
  description = "Authenticated IAM role ARN — attached to Identity Pool for logged-in users"
  value       = aws_iam_role.authenticated.arn
}

output "cognito_auth_role_name" {
  description = "Authenticated IAM role name — used by terraform_data.update_cognito_trust_policy to update trust policy with real pool ID"
  value       = aws_iam_role.authenticated.name
}

output "amplify_role_arn" {
  description = "Amplify service role ARN — passed to aws_amplify_app.main.iam_service_role_arn for build permissions"
  value       = aws_iam_role.amplify_role.arn
}

output "amplify_role_name" {
  description = "Amplify service role name — used by aws_iam_role_policy.amplify_read_ssm_secrets to attach SSM read policy"
  value       = aws_iam_role.amplify_role.name
}

output "cognito_unauth_role_arn" {
  description = "Unauthenticated IAM role ARN — attached to Identity Pool for guest users"
  value       = aws_iam_role.unauthenticated.arn
}

output "cognito_unauth_role_name" {
  description = "Unauthenticated IAM role name — used by terraform_data.update_cognito_trust_policy to update trust policy with real pool ID"
  value       = aws_iam_role.unauthenticated.name
}