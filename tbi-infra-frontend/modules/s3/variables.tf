
variable "environment" {
  description = "Environment name e.g. test, dev — used in KMS alias naming convention"
  type        = string
}

variable "bucket_name" {
  description = "S3 bucket name for Amplify storage — passed directly from tfvars, used as the bucket identifier"
  type        = string
}

variable "s3_kms_key_arn" {
  description = "KMS key ARN from KMS module — used for server side encryption of all S3 objects at rest"
  type        = string
}

variable "cors_custom_domains" {
  description = "Static CORS origins for S3 — include localhost for local dev and confirmed custom domains. Amplify URL is added automatically via null_resource.update_s3_cors in root main.tf after Amplify is created"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Resource tags applied to all WAF and CloudWatch resources"
  type        = map(string)
  default     = {}
}

