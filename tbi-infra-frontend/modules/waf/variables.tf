
variable "cognito_waf_name" {
  description = "Name for Cognito WAF resources — used as WAF ACL name and CloudWatch log group prefix. Format: tbi-dems-cognito-waf-{env}"
  type        = string
}

variable "amplify_waf_name" {
  description = "Name for Amplify WAF resources — used as WAF ACL name and CloudWatch log group prefix. Format: tbi-dems-amplify-waf-{env}"
  type        = string
}

variable "cognito_user_pool_arn" {
  description = "Cognito User Pool ARN — target for REGIONAL WAF association to protect auth endpoints"
  type        = string
}

variable "amplify_app_arn" {
  description = "Amplify app ARN — target for CLOUDFRONT WAF association to protect the frontend. Passed from aws_amplify_app.main.arn in root main.tf"
  type        = string
}

variable "tags" {
  description = "Resource tags applied to all WAF and CloudWatch resources"
  type        = map(string)
  default     = {}
}