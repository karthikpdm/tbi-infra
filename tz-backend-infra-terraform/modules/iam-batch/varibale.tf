variable "environment" {
  description = "Environment name"
  type        = string
#   validation {
#     condition     = contains(["dev", "staging", "prod"], var.environment)
#     error_message = "Must be dev, staging, or prod"
#   }
}

variable "account_id" {
  description = "AWS Account ID"
  type        = string
}

variable "aws_region" {
  description = "AWS Region"
  type        = string
  default     = "us-east-2"
}

variable "evidence_bucket_arn" {
  description = "ARN of evidence S3 bucket (source)"
  type        = string
}

variable "delivery_bucket_arn" {
  description = "ARN of delivery S3 bucket (output)"
  type        = string
}

variable "dynamodb_jobs_table_arn" {
  description = "ARN of DynamoDB jobs table"
  type        = string
}

variable "s3_kms_key_arn" {
  description = "KMS key ARN for S3"
  type        = string
}

variable "dynamodb_kms_key_arn" {
  description = "KMS key ARN for DynamoDB"
  type        = string
}

# variable "ecr_repository_arn" {
#   description = "ECR repository ARN"
#   type        = string
# }

variable "ecr_repository_name" {
  description = "ECR repository name"
  type        = string
  # Example: "tbi-dems-zip-worker-dev"
}

variable "batch_job_role_name" {
  description = "ECR repository name"
  type        = string
  # Example: "tbi-dems-zip-worker-dev"
}

variable "amplify_bucket_name" {
  description = "ECR repository name"
  type        = string
  # Example: "tbi-dems-zip-worker-dev"
}

variable "batch_ec2_instance_role" {
  description = "ECR repository name"
  type        = string
  # Example: "tbi-dems-zip-worker-dev"
}
variable "tags" {
  description = "Common tags"
  type        = map(string)
  default = {
    Project = "tbi-dems"
    Managed = "terraform"
  }
}
