############################################
# WAF MODULE — versions.tf
#
# configuration_aliases = [aws.WAF] declares
# that this module accepts a second AWS provider
# passed in with the alias "WAF"
# WHY: CLOUDFRONT scope WAF must be created in
# us-east-1 regardless of the deployment region
# The root module passes aws.WAF (us-east-1 alias)
# into this module via:
#   providers = {
#     aws     = aws        ← default provider (deployment region)
#     aws.WAF = aws.WAF    ← us-east-1 provider for Amplify WAF
#   }
# All Amplify WAF resources use provider = aws.WAF
# All Cognito WAF resources use the default provider
############################################
terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = "~> 5.50"
      configuration_aliases = [aws.WAF]
    }
  }
}