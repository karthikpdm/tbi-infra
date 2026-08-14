variable "queue_name" {
  type        = string
  description = "Name of the SQS queue"
}

variable "visibility_timeout" {
  type        = number
  default     = 600
}

variable "message_retention_seconds" {
  type        = number
  default     = 345600 # 4 days
}

variable "max_message_size" {
  type        = number
  default     = 262144 # 256 KiB (AWS SQS max)
}

variable "sqs_kms_key_arn" {
  description = "Customer managed KMS key ARN for SQS encryption — provides audit trail and revocation capability"
  type        = string
}
