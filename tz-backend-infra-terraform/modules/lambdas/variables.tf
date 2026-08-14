############################################
# LAMBDA MODULE — variables.tf
############################################

variable "function_name" {
  description = "Lambda function name — prefixed with company_project_ and suffixed with _environment in root main.tf e.g. tbi_dems_handleExternalUser_test"
  type        = string
}

variable "cloudwatch_kms_key_arn" {
  description = "Customer managed KMS key ARN — used to encrypt both the CloudWatch log group and Lambda environment variables at rest"
  type        = string
}

variable "description" {
  description = "Lambda function description — shown in AWS console, describes what the function handles e.g. Handles /auth/send-otp and /auth/verify-otp"
  type        = string
}

variable "role_arn" {
  description = "IAM execution role ARN — passed from module.iam_roles[role_key].role_arn in root main.tf, grants the Lambda permissions to access DynamoDB, S3, SES etc"
  type        = string
}

variable "runtime" {
  description = "Lambda runtime — python3.12 for all functions in this project"
  type        = string
}

variable "handler" {
  description = "Lambda handler entry point — always lambda_function.lambda_handler matching the function name in each lambda_function.py file"
  type        = string
}

variable "memory_size" {
  description = "Lambda memory in MB — ranges from 128 to 10240, higher memory also increases CPU proportionally"
  type        = number
}

variable "timeout" {
  description = "Lambda timeout in seconds — API-triggered Lambdas use 3-30s, long-running jobs like transcribe use up to 900s"
  type        = number
}

variable "architectures" {
  description = "CPU architecture — x86_64 for all functions in this project, arm64 is cheaper but requires arm-compatible layers"
  type        = list(string)
}

variable "package_filename" {
  description = "Path to the Lambda source — either a .py file path (directory is auto-resolved) or a directory path containing multiple Python files"
  type        = string
}

variable "env_vars" {
  description = "Lambda environment variables — table names, bucket names, role names passed from tfvars, with COGNITO_CLIENT_ID and KMS_KEY_ARN auto-injected in root main.tf locals"
  type        = map(string)
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days — set to 30 for all Lambdas in this project, logs auto-deleted after this period to control cost"
  type        = number
}

variable "enable_xray" {
  description = "Enable AWS X-Ray tracing — set to false for all Lambdas currently, set to true to trace requests end-to-end through API Gateway and Lambda"
  type        = bool
}

variable "tags" {
  description = "AWS resource tags applied to the Lambda function and log group — inherited from root tags variable"
  type        = map(string)
}

variable "layer_arns" {
  description = "List of Lambda layer ARNs to attach — used for ffmpeg, ffprobe on transcribe Lambdas and reportlab, pdf-fonts on translate Lambdas"
  type        = list(string)
  default     = []
}

# variable "lambda_concurrency" {
#   description = "Reserved concurrent executions cap — limits maximum simultaneous Lambda invocations to prevent runaway costs and downstream throttling, default 5"
#   type        = number
#   default     = 5
# }

variable "private_subnet_ids" {
  description = "Private subnet IDs for Lambda VPC placement — Lambda runs inside the private subnet and reaches AWS services via NAT gateway or VPC endpoints"
  type        = list(string)
}

variable "lambda_sg_ids" {
  description = "Security group IDs for Lambda VPC config — controls outbound traffic from Lambda, scoped to HTTPS port 443 and DNS port 53"
  type        = list(string)
}

variable "lambda_concurrency_limit" {
  description = "lambda_concurrency_limit"
  type = number
}


variable "dlq_arn" {
  description = "Shared Lambda Dead Letter Queue ARN"
  type        = string
}