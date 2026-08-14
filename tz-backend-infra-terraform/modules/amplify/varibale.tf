# ############################################
# # VARIABLES
# ############################################

# variable "amplify_app_id" {
#   description = "Amplify App ID — passed from root after aws_amplify_app.main is created. Used to construct the SSM parameter path /amplify/shared/{appId}/ which Amplify reads at build time"
#   type        = string
# }

# variable "amplify_github_token_secret_name" {
#   description = "Secrets Manager secret name containing the GitHub OAuth token — used to authenticate Amplify with the GitHub repository"
#   type        = string
# }

# variable "azure_ad_secret_name" {
#   description = "Secrets Manager secret name containing Azure AD OIDC credentials as JSON — keys client_id and client_secret are extracted and stored in SSM for Amplify build injection"
#   type        = string
# }

# variable "tags" {
#   description = "Resource tags applied to all SSM parameters"
#   type        = map(string)
#   default     = {}
# }