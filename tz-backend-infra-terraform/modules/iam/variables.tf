variable "role_name" {
  description = "IAM role name for the Lambda execution role"
  type        = string
}

variable "managed_policy_arns" {
  description = "List of AWS-managed (or customer-managed) policy ARNs to attach"
  type        = list(string)
}

variable "inline_policies" {
  description = "Map of policy_name => { statements = [...] }"
  type = map(object({
    statements = list(object({
      sid       = string
      actions   = list(string)
      resources = list(string)
      condition = optional(map(map(list(string)))) #  ✅ Condition block (optional)
    }))
  }))
  default = {}
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
}

variable "assume_services" {
  description = "AWS services allowed to assume this role"
  type        = list(string)
  default     = ["lambda.amazonaws.com"]
}


variable "environment" { type = string }

variable "lambda_dlq_arn" {
  description = "Lambda Dead Letter Queue ARN"
  type        = string
  default     = null
}







