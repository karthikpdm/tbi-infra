

variable "cloudwatch_kms_key_arn" {
  description = "ARN of the KMS key for CloudWatch Logs encryption"
  type        = string
}

# ============================================================================
# ROOT MODULE: ECR - Variables
# Location: modules/ecr/variables.tf
# ============================================================================

variable "ecr_repository_name" {
  description = "ECR repository name"
  type        = string
  # Example: "tbi-dems-zip-worker-dev"
}

variable "environment" {
  description = "Environment name"
  type        = string
  
}

variable "dockerfile_path" {
  description = "Path to Dockerfile and entrypoint.sh (build context directory)"
  type        = string
  # Example: "${path.module}/../../../data"  (relative to module)
  # Example: "/path/to/infrastructure/data" (absolute path)
}

variable "build_context_dir" {
  description = "Temporary directory for build context"
  type        = string
  default     = "/tmp/terraform-docker-build"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN for ECR image encryption"
  type        = string
}

# variable "batch_ec2_instance_role_arn" {
#   description = "ARN of Batch EC2 instance IAM role (for ECR pull permissions)"
#   type        = string
# }

variable "log_retention_days" {
  description = "ARN of Batch EC2 instance IAM role (for ECR pull permissions)"
  type        = string
}

variable "batch_ec2_instance_role_arn" {
  description = "ARN of Batch EC2 instance IAM role (for ECR pull permissions)"
  type        = string
}


variable "tags" {
  description = "Common tags"
  type        = map(string)
  default = {
    Project = "tbi-dems"
    Managed = "terraform"
  }
}
