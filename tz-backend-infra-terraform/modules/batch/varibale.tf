# ============================================================================
# MODULE: AWS Batch - Variables
# Location: modules/batch/variables.tf
# ============================================================================

variable "batch_compute_environment_name" {
  description = "Name of the Batch compute environment"
  type        = string
  # Example: "tbi_dems_zip_worker_ce_dev"
}

variable "batch_job_queue_name" {
  description = "Name of the Batch job queue"
  type        = string
  # Example: "tbi_dems_zip_worker_queue_dev"
}

variable "batch_job_definition_name" {
  description = "Name of the Batch job definition"
  type        = string
  # Example: "tbi_dems_zip_worker_jobdef_dev"
}

variable "environment" {
  description = "Environment (dev, staging, prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Must be dev, staging, or prod"
  }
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

variable "vpc_id" {
  description = "VPC ID for Batch compute environment"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block for security group rules"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for Batch compute environment"
  type        = list(string)
  # Example: ["subnet-12345678", "subnet-87654321"]
}

# ============================================================================
# Batch Compute Environment Configuration
# ============================================================================

variable "min_vcpus" {
  description = "Maximum vCPUs for Batch compute environment"
  type        = number
  default     = 16
}

variable "max_vcpus" {
  description = "Maximum vCPUs for Batch compute environment"
  type        = number
  default     = 16
}
variable "image_type" {
  description = "Maximum vCPUs for Batch compute environment"
  type        = string
  default     = 16
}
variable "desired_vcpus" {
  description = "Maximum vCPUs for Batch compute environment"
  type        = number
  default     = 16
}

variable "sourcePath" {
  description = "Maximum vCPUs for Batch compute environment"
  type        = string
  
}
variable "containerPath" {
  description = "Maximum vCPUs for Batch compute environment"
  type        = string
}

variable "instance_types" {
  description = "EC2 instance types for Batch (SPOT optimized)"
  type        = list(string)
  default     = ["c5n.large", "c5n.xlarge"]
  # c5n: compute-optimized with network optimization (good for large downloads)
  # Examples: c5.large, c5.xlarge, c5n.large, c5n.xlarge, m5.large, m5.xlarge
}

variable "launch_template_id" {
  description = "EC2 Launch Template ID (optional, for advanced AMI configuration)"
  type        = string
  default     = null
  # If null, uses default ECS-optimized AMI (AL2023)
}

variable "launch_template_version" {
  description = "EC2 Launch Template version"
  type        = string
  default     = "$Latest"
}

variable "ami_id" {
  description = "Custom AMI ID for Batch instances (optional)"
  type        = string
  default     = null
}

# ============================================================================
# Batch Job Definition Configuration
# ============================================================================

variable "container_image" {
  description = "Docker image URL for zip-worker (from ECR module output)"
  type        = string
  # Example: "123456789012.dkr.ecr.us-east-2.amazonaws.com/tbi-dems-zip-worker-dev:v1"
}

# variable "container_image_uri" {
#   description = "Full Docker image URI with tag (from ECR module)"
#   type        = string
#   # This is the output from ECR module: module.batch_ecr.image_uri_latest
# }

variable "job_vcpu" {
  description = "Number of vCPUs per job"
  type        = number
  default     = 2
  validation {
    condition     = var.job_vcpu > 0 && var.job_vcpu <= 16
    error_message = "job_vcpu must be between 1 and 16"
  }
}

variable "job_memory_mb" {
  description = "Memory (MB) per job"
  type        = number
  default     = 4096
  validation {
    condition     = var.job_memory_mb >= 512 && var.job_memory_mb <= 122880
    error_message = "job_memory_mb must be between 512 and 122880"
  }
}

variable "job_timeout_seconds" {
  description = "Job timeout in seconds"
  type        = number
  default     = 86400  # 24 hours (good for very large downloads)
  validation {
    condition     = var.job_timeout_seconds >= 60 && var.job_timeout_seconds <= 86400
    error_message = "job_timeout_seconds must be between 60 and 86400"
  }
}

variable "job_retry_attempts" {
  description = "Number of retries for failed jobs"
  type        = number
  default     = 1
  validation {
    condition     = var.job_retry_attempts >= 0 && var.job_retry_attempts <= 10
    error_message = "job_retry_attempts must be between 0 and 10"
  }
}

variable "job_environment_variables" {
  description = "Environment variables passed to the job container"
  type        = map(string)
  default = {}
  # Example: {
  #   CHUNK_TARGET_BYTES  = "75000000000"
  #   SCRATCH_DIR         = "/mnt/batch-scratch"
  # }
}

# ============================================================================
# S3 & DynamoDB Configuration
# ============================================================================

variable "evidence_bucket_arn" {
  description = "ARN of the evidence S3 bucket (source for downloads)"
  type        = string
  # Example: "arn:aws:s3:::tbi-dems-evidence-dev"
}

variable "delivery_bucket_arn" {
  description = "ARN of the delivery S3 bucket (output for zips)"
  type        = string
  # Example: "arn:aws:s3:::tbi-dems-delivery-dev"
}

variable "dynamodb_jobs_table_arn" {
  description = "ARN of the DynamoDB jobs table"
  type        = string
  # Example: "arn:aws:dynamodb:us-east-2:123456789012:table/tbi_dems_job_table_dev"
}

# ============================================================================
# Encryption Configuration
# ============================================================================

variable "s3_kms_key_arn" {
  description = "ARN of KMS key for S3 encryption"
  type        = string
}

variable "dynamodb_kms_key_arn" {
  description = "ARN of KMS key for DynamoDB encryption"
  type        = string
}

variable "cloudwatch_kms_key_arn" {
  description = "ARN of KMS key for CloudWatch Logs encryption"
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository for container images"
  type        = string
  # From ECR module output
}

# ============================================================================
# Logging Configuration
# ============================================================================

variable "log_retention_days" {
  description = "CloudWatch Logs retention period (days)"
  type        = number
  default     = 30
  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.log_retention_days)
    error_message = "Must be a valid CloudWatch retention value"
  }
}

# ============================================================================
# Tags
# ============================================================================

variable "tags" {
  description = "Common tags for all resources"
  type        = map(string)
  default = {
    Project = "tbi-dems"
    Managed = "terraform"
  }
}


variable "batch_job_role_arn" {
  description = "ARN of Batch job IAM role"
  type        = string
}

# variable "batch_spot_fleet_role_arn" {
#   description = "ARN of Batch job IAM role"
#   type        = string
# }

variable "batch_ec2_instance_profile_arn" {
  description = "ARN of Batch job IAM role"
  type        = string
}

# variable "batch_service_role_arn" {
#   description = "ARN of Batch job IAM role"
#   type        = string
# }

