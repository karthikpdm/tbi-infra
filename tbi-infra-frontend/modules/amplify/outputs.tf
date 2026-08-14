############################################
# OUTPUTS
############################################

output "amplify_ssm_parameter_arns" {
  description = "ARNs of the SSM parameters storing Azure AD credentials — used by Amplify IAM role policy to grant read access during builds"
  value = [
    aws_ssm_parameter.api_client_id_branch.arn,
    aws_ssm_parameter.api_client_secret_branch.arn
  ]
}

output "github_token" {
  description = "GitHub OAuth token — passed to aws_amplify_app.main.oauth_token to authenticate with GitHub repository. Marked sensitive to prevent exposure in logs"
  value     = data.aws_secretsmanager_secret_version.github_token.secret_string
  sensitive = true
}