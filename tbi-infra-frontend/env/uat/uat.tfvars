
############################################
# COMMON — used across all modules
############################################
region      = "us-west-2"
account_id  = "770410989764"
company     = "tbi"
project     = "dems"
environment = "uat"
env         = "uat"

tags = {
  app   = "tbi-dems"
  env   = "uat"
  owner = "infra"
}


############################################
# IAM
# amplify_role_name — Amplify service role assumed by amplify.amazonaws.com
# cognito_auth_role_name — base name for auth/unauth Cognito roles
# unauth role = cognito_auth_role_name + "-unauth" (auto-suffixed in IAM module)
############################################
amplify_role_name      = "tbi_dems_amplify_role_uat"
amplify_policy_name    = "tbi_dems_amplify_role_policy_uat"
cognito_auth_role_name = "tbi_dems_cognito_auth_role_uat"



############################################
# AMPLIFY
############################################
amplify_app_name                 = "tbi_dems_amplify_uat"
repository_url                   = "https://github.com/Karthik-TBI/TBI-S3-Storage-Browser"
amplify_branch                   = "uat"
amplify_github_token_secret_name = "tbi_dems_amplify_github_token_secret_uat"
azure_ad_secret_name             = "tbi_dems_azure_ad_secret_uat"



############################################
# WAF
############################################
cognito_waf_name = "tbi-dems-cognito-waf-uat"
amplify_waf_name = "tbi-dems-amplify-waf-uat"



############################################
# S3
############################################
bucket_name = "tbi-dems-amplify-storage3-uat"
cors_custom_domains = [
  "https://*.amplifyapp.com",
  "http://localhost:5173"
  # Add custom domain here when confirmed:
  # "https://yourdomain.com"
]



############################################
# COGNITO
############################################
user_pool_name          = "tbi_dems_amplify_userpool_uat"
identity_pool_name      = "tbi_dems_amplify_identitypool_uat"
cognito_app_client_name = "tbi_dems_app_client_uat"
cognito_domain          = "tbi-dems-auth-domain-uat"