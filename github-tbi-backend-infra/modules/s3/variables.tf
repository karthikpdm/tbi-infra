
variable "tags" { type = map(string) }

variable "bucket_name" {
  description = "name of the primary storage bucket"
  type        = string
}

# variable "versioning" {
#   type = string
# }

variable "s3_kms_key_arn" {
  type = string
}

# 
# variable "cors_allowed_origins" {
#   description = "List of allowed origins for CORS"
#   type        = list(string)
#   default     = []
# }

variable "access_log_bucket" {
  description = "Existing S3 bucket name for access logs"
  type        = string
  default     = ""
}
