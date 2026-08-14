

variable "api_name" {
  description = "API Gateway display name — prefixed with company_project_ in root main.tf to produce tbi_dems_apig-test_test"
  type        = string
}

variable "cognito_user_pool_name" {
  description = "Cognito User Pool name — used by data source to look up the pool ID and client IDs for the JWT authorizer"
  type        = string
}

variable "cors" {
  description = "Full CORS configuration — controls which browser origins, headers, and methods are allowed to call the API"
  type = object({
    allow_origins     = list(string)
    allow_headers     = list(string)
    allow_methods     = list(string)
    expose_headers    = list(string)
    allow_credentials = bool
    max_age           = number
  })
}

variable "authorizer" {
  description = "JWT authorizer config — name is the display name in AWS console, identity_source is always $request.header.Authorization"
  type = object({
    name            = string
    identity_source = string
  })
}

variable "routes" {
  description = "List of all API routes with pre-resolved Lambda ARNs — lambda_invoke_arn used for integration, lambda_function_arn used for invoke permission"
  type = list(object({
    method                 = string
    path                   = string
    auth                   = bool
    timeout_ms             = number
    payload_format_version = string
    lambda_invoke_arn      = string
    lambda_function_arn    = string
  }))
}

variable "stage" {
  description = "Named environment stage — becomes the URL path prefix e.g. test produces .amazonaws.com/test/"
  type        = string
}

variable "stages" {
  description = "Controls which stages are created and whether they auto-deploy on route or integration changes"
  type = object({
    create_default      = bool
    default_auto_deploy = bool
    create_env          = bool
    env_auto_deploy     = bool
  })
}

variable "tags" {
  description = "AWS resource tags applied to the API and both stages"
  type        = map(string)
}

variable "enable_apigw_access_logs" {
  description = "Master switch for API access logging — true creates the CloudWatch log group and configures both stages to stream logs"
  type        = bool
  default     = false
}

variable "apigw_log_retention_days" {
  description = "Days to retain API access logs in CloudWatch before auto-deletion — set to 14 in dev, use 90+ in production for compliance"
  type        = number
  default     = 365
}

variable "environment" {
  description = "Environment name e.g. test, dev — appended to CloudWatch log group name to keep log groups unique per environment"
  type        = string
}

variable "cloudwatch_logs_kms_key_arn" {
  description = "Customer managed KMS key ARN for CloudWatch log encryption — passed from module.kms_key.cloudwatch_kms_key_arn in root main.tf"
  type        = string
}

variable "amplify_app_name" {
  type = string
}


variable "amplify_branch_name" {
  type = string
}

variable "custom_domain" {
  type    = string
  default = null
}