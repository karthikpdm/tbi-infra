variable "api_name" {
  type = string
}


variable "cognito_user_pool_name" {
  description = "Name of the Cognito User Pool"
  type        = string
}


variable "cors" {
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
  type = object({
    name            = string
    identity_source = string # e.g., "$request.header.Authorization"
    # issuer          = string           # e.g., "https://cognito-idp.us-west-2.amazonaws.com/<poolId>"
    # audience        = list(string)     # e.g., ["<appClientId>"]
  })
}

# Each route is already resolved with Lambda ARN at the root (we’ll compute it there)
variable "routes" {
  type = list(object({
    method = string # "GET" | "POST" | ...
    path   = string # "/cases"
    //    lambda_arn               = string
    auth                   = bool   # true => attach JWT authorizer
    timeout_ms             = number # 30000
    payload_format_version = string # "2.0"
    lambda_invoke_arn      = string
    lambda_function_arn    = string

  }))
}

variable "stage" {
  type = string
}

variable "stages" {
  type = object({
    create_default      = bool
    default_auto_deploy = bool
    create_env          = bool
    env_auto_deploy     = bool
  })
}

variable "tags" {
  type = map(string)
}


variable "enable_apigw_access_logs" {
  type    = bool
  default = false
}
variable "apigw_log_retention_days" {
  type    = number
  default = 14
}
variable "environment" { type = string }

variable "cloudwatch_kms_key_arn" {
  description = "Customer managed KMS key ARN — used to encrypt both the CloudWatch log group and Lambda environment variables at rest"
  type        = string
}


variable "throttling_burst_limit" {
  description = "API Gateway throttling burst limit"
  type        = number
}

variable "throttling_rate_limit" {
  description = "API Gateway throttling rate limit"
  type        = number
}