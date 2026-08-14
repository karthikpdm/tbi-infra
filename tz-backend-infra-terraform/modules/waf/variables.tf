
variable "cognito_waf_name" {
  description = "Name for Cognito WAF resources — used as WAF ACL name and CloudWatch log group prefix. Format: tbi-dems-cognito-waf-{env}"
  type        = string
}

# variable "amplify_waf_name" {
#   description = "Name for Amplify WAF resources — used as WAF ACL name and CloudWatch log group prefix. Format: tbi-dems-amplify-waf-{env}"
#   type        = string
# }


variable "amplify_app_id" {
  description = "Amplify app ARN — target for CLOUDFRONT WAF association to protect the frontend. Passed from aws_amplify_app.main.arn in root main.tf"
  type        = string
}


variable "cloudwatch_kms_key_arn" {
  description = "Customer managed KMS key ARN — used to encrypt both the CloudWatch log group and Lambda environment variables at rest"
  type        = string
}

variable "tags" {
  description = "Resource tags applied to all WAF and CloudWatch resources"
  type        = map(string)
  default     = {}
}

# variable "waf_amplify" { type = string }
# variable "project" { type = string }
variable "environment" { type = string }


variable "apigw_waf_name" { type = string }

variable "target_apigw_stage_arn" {
  type        = string
  description = "The ARN of the regional API Gateway stage to attach the WAF to"
  default     = null
}

variable "log_retention_days" {
  type        = number
  description = "Log retention period. FedRAMP/CJIS requirements generally dictate minimum 365 days or offloading to central S3."
  default     = 365
}



variable "user_pool_id" {
  type = string
  description = "user pool id"
}





# --- RULE PARAMETERS ---

variable "rate_limit_threshold" {
  type        = number
  description = "The maximum number of allowed requests per IP in a rolling 5-minute window."
  default     = 100
}

variable "allowed_country_codes" {
  type        = list(string)
  description = "List of allowed ISO country codes. Restricted strictly to US for local/federal data sovereignty regulations."
  default     = ["US"]
}

variable "common_rules_count_overrides" {
  type        = list(string)
  description = "List of sub-rule names within the CRS group to put into COUNT mode (used to clear Cognito JWT false positives)."
  default     = ["EC2MetaDataSSRF_QUERYARGUMENTS"]
}

# variable "bot_control_inspection_level" {
#   type        = string
#   description = "Inspection level for Bot Control. Options are 'COMMON' or 'TARGETED'."
#   default     = "COMMON"
# }
