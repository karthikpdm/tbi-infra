variable "region" { type = string }
variable "account_id" {type = string}
variable "tags" { type = map(string) }
variable "company" { type = string }
variable "project" { type = string }
variable "environment" { type = string }


variable "vpc_cidr"             { type = string }
variable "public_subnet_az1_cidr" {type = string}
variable "public_subnet_az2_cidr" {type = string}

variable "private_subnet_az1_cidr" {type = string}
variable "private_subnet_az2_cidr" {type = string}
# variable "availability_zone"    { type = string }
variable "vpc_name"             { type = string }
variable "internet_gateway"     { type = string }
variable "public_subnet"        { type = string }
variable "private_subnet"       { type = string }
variable "nat_gateway"          { type = string }
variable "public_route_table"   { type = string }
variable "private_route_table"  { type = string }
variable "security_group_lb"    { type = string }
variable "vpc_endpoint_s3"      { type = string }
variable "vpc_endpoint_dynamodb" { type = string }
# Routes reference lambdas by lambda_key; we resolve the actual ARN in locals
variable "routes" {
  type = list(object({
    method                 = string
    path                   = string
    lambda_key             = string
    auth                   = bool
    timeout_ms             = number
    payload_format_version = string
  }))
}

variable "api_name" { type = string }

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

variable "cognito_user_pool_name" {
  description = "Name of the Cognito User Pool to look up"
  type        = string
}

variable "authorizer" {
  type = object({
    name            = string
    identity_source = string
    # issuer          = string
    # audience        = list(string)
  })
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

# One Lambda per key; role_key must match a key in iam_roles
variable "lambdas" {
  type = map(object({
    role_key           = string
    function_name      = string
    description        = string
    runtime            = string
    handler            = string
    memory_size        = number
    timeout            = number
    architectures      = list(string)
    layers             = list(string)
    bucket_key         = string
    package_filename   = string
    env_vars           = map(string)
    log_retention_days = number
    enable_xray        = bool
    lambda_concurrency_limit = number
  }))
}

# Map of DynamoDB tables keyed by an id you choose
variable "dynamodb_tables" {
  type = map(object({
    name         = string
    billing_mode = string
    hash_key = object({
      name = string
      type = string
    })
    range_key = optional(object({
      name = string
      type = string
    }))
    global_secondary_indexes = optional(list(object({
      name = string
      hash_key = object({
        name = string
        type = string
      })
      range_key = optional(object({
        name = string
        type = string
      }))
      projection_type    = string
      non_key_attributes = optional(list(string))
    })))
    pitr_enabled = bool
    ttl = optional(object({
      enabled        = bool
      attribute_name = optional(string)
    }))
    stream_enabled   = bool
    stream_view_type = optional(string)
  }))
}

# map of s3s

variable "s3_buckets" {

  type = map(object({
    bucket_name = string
    # versioning  = bool
  }))

}

variable "amplify_bucket_name_arn" {
  type        = string
  description = "S3 bucket arn created by Amplify frontend"
}

variable "amplify_bucket_name" {
  type        = string
  description = "S3 bucket arn created by Amplify frontend"
}

variable "user_pool_id" {
  type = string
  description = "user pool id"
}



variable "ssm_parameters" {
  description = "Map of SSM parameters to create"
  type = map(object({
    description = string
    type        = string        # String or StringList
    value       = list(string)  # always a list in tfvars
  }))
}


variable "layers" {
  type = map(object({
    zip_path = string
    runtimes = list(string)
  }))
}


variable "enable_apigw_access_logs" {
  type    = bool
  default = false
}

variable "apigw_log_retention_days" {
  type    = number
  default = 14
}

variable "glue_crawler_role_name" { type = string }
variable "glue_connection_name" { type = string }
variable "glue_crawler_name" { type = string }
variable "glue_catalog_database_name" { type = string }

variable "quicksight_dynamodb_table_name" { type = string }

variable "athena_spill_bucket" { type = string }
variable "athena_spill_prefix" { type = string }

variable "athena_workgroup_name" { type = string }
variable "athena_workgroup_results_bucket" { type = string }
variable "athena_workgroup_results_prefix" { type = string }
variable "athena_data_catalog_name" { type = string }

variable "transcribe_output_bucket_name" {
  type    = string
  description = "output bucket for transcribe purpose"
}

variable "quick_sight_embeded_user_arn" {
type = string
description = "default user for quicksight"
}

# variable "bundle_zip_path" {
#   description = "Path to the QuickSight asset bundle zip file"
#   type        = string
# }

variable "qs_dashboard_id" {
  description = "QuickSight Dashboard ID"
  type        = string
}

variable "qs_analysis_id" {
  description = "QuickSight Analysis ID"
  type        = string
}

variable "qs_dataset_caseevent_id" {
  description = "List of QuickSight Dataset IDs"
  type        = string
}

variable "qs_dataset_caseeventlogtemp_id" {
  description = "List of QuickSight Dataset IDs"
  type        = string
}

variable "qs_datasource_caseeventlogtemp_id" {
  description = "List of QuickSight DataSource IDs"
  type        = string
}

variable "qs_datasource_caseevent_id" {
  description = "List of QuickSight DataSource IDs"
  type        = string
}

variable "qs_admin_group_name" {
  description = "qs_readonly_admin_name"
  type        = string
}

variable "qs_readonly_group_name" {
  description = "qs_readonly_group_name"
  type        = string
}

variable "quicksight_bundle_zip" {
  description = "List of QuickSight DataSource IDs"
  type        = string
}

variable "ses_email" {
  description = "email"
  type        = string
}

variable "access_log_bucket" {
  type    = string
  default = null
}

# variable "amplify_waf_name" {
#   description = "Name for Amplify WAF resources — used as WAF ACL name and CloudWatch log group prefix. Format: tbi-dems-amplify-waf-{env}"
#   type        = string
# }

variable "amplify_app_id" {
  description = "Amplify app ARN — target for CLOUDFRONT WAF association to protect the frontend. Passed from aws_amplify_app.main.arn in root main.tf"
  type        = string
}

# variable "lambda_concurrency_limit" {
#   description = "lambda_concurrency_limit"
#   type = number
# }


##################################################
# Backup Vault Name
##################################################

variable "ddb_backup_vault_name" {
  description = "AWS Backup Vault name for DynamoDB backups"
  type        = string
}

##################################################
# Backup Plan Name
##################################################

variable "ddb_backup_plan" {
  description = "AWS Backup Plan name"
  type        = string
}

##################################################
# Backup Schedule
##################################################

variable "backup_schedule" {
  description = "AWS Backup schedule expression"
  type        = string
  default     = "cron(0 5 * * ? *)"
}

##################################################
# Backup Retention
##################################################

variable "retention_days" {
  description = "Number of days to retain backups"
  type        = number
  default     = 35
}


# variable "cognito_user_pool_arn" {
#   type        = string
#   description = "The absolute AWS Regional ARN of your Cognito User Pool."
# }

variable "log_retention_days" {
  type        = number
  description = "Audit log archive lifecycle window in days matching CJIS / FedRAMP auditing mandates."
  default     = 365
}

variable "cognito_waf_name" {
  type        = string
  description = "The absolute AWS Regional ARN of your Cognito User Pool."
}

variable "allowed_country_codes" {
  type = list(string)
}

variable "throttling_burst_limit" {
  description = "API Gateway throttling burst limit"
  type        = number
}

variable "throttling_rate_limit" {
  description = "API Gateway throttling rate limit"
  type        = number
}



# ============================================================================
# ECR MODULE VARIABLES
# ============================================================================

variable "dockerfile_path" {
  description = "Path to Dockerfile and entrypoint.sh"
  type        = string
  # Example: "${path.module}/../data"
}

variable "build_context_dir" {
  description = "Temporary directory for Docker build context"
  type        = string
  default     = "/tmp/terraform-docker-build"
}

# ============================================================================
# IAM-BATCH MODULE VARIABLES
# ============================================================================

# (All S3, DynamoDB, KMS, ECR ARNs are passed from modules, not variables)

# ============================================================================
# BATCH MODULE VARIABLES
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
  description = "AWS Batch ECS image type"
  type        = string
  default     = "ECS_AL2023"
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

variable "batch_instance_types" {
  description = "EC2 instance types for Batch (SPOT optimized)"
  type        = list(string)
  default     = ["c5n.large", "c5n.xlarge"]
  validation {
    condition     = length(var.batch_instance_types) > 0
    error_message = "Must specify at least one instance type"
  }
}

variable "batch_job_vcpu" {
  description = "vCPUs per Batch job"
  type        = number
  default     = 2
  validation {
    condition     = var.batch_job_vcpu > 0 && var.batch_job_vcpu <= 16
    error_message = "batch_job_vcpu must be between 1 and 16"
  }
}

variable "batch_job_memory_mb" {
  description = "Memory per Batch job (in MB)"
  type        = number
  default     = 4096
  validation {
    condition     = var.batch_job_memory_mb >= 512 && var.batch_job_memory_mb <= 122880
    error_message = "batch_job_memory_mb must be between 512 and 122880 MB"
  }
}

variable "batch_job_timeout_seconds" {
  description = "Job timeout in seconds"
  type        = number
  default     = 86400  # 24 hours
  # validation {
  #   condition     = var.batch_job_timeout_seconds > 0 && var.batch_job_timeout_seconds <= 259200
  #   error_message = "batch_job_timeout_seconds must be between 1 and 259200 (72 hours)"
  # }
}

variable "batch_job_retry_attempts" {
  description = "Number of times to retry failed jobs"
  type        = number
  default     = 1
  # validation {
  #   condition     = var.batch_job_retry_attempts >= 0 && var.batch_job_retry_attempts <= 5
  #   error_message = "batch_job_retry_attempts must be between 0 and 5"
  # }
}

variable "batch_chunk_target_bytes" {
  description = "Target size per chunk for downloads"
  type        = string
  default     = "75000000000"  # 75GB
  # This controls bin-packing size for large folders
  # Example values:
  #   dev:      "10000000000"    (10GB - smaller for testing)
  #   staging:  "50000000000"    (50GB - medium)
  #   prod:     "100000000000"   (100GB - large)
}

variable "batch_log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 30
  # validation {
  #   condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.batch_log_retention_days)
  #   error_message = "batch_log_retention_days must be a valid CloudWatch value (1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653)"
  # }
}

variable "batch_job_role_name" {
  description = "ECR repository name"
  type        = string
  # Example: "tbi-dems-zip-worker-dev"
}


variable "batch_ec2_instance_role" {
  description = "ECR repository name"
  type        = string
  # Example: "tbi-dems-zip-worker-dev"
}

# variable "batch_service_role_arn" {
#   description = "ARN of DynamoDB jobs table"
#   type        = string
# }

# variable "batch_spot_fleet_role_arn" {
#   description = "KMS key ARN for S3"
#   type        = string
# }

# # variable "batch_ec2_instance_profile_arn" {
# #   description = "KMS key ARN for DynamoDB"
# #   type        = string
# # }

# variable "batch_job_role_arn" {
#   description = "ECR repository ARN"
#   type        = string
# }


variable "batch_compute_environment_name" {
  type = string
}

variable "batch_job_queue_name" {
  type = string
}

variable "batch_job_definition_name" {
  type = string
}

variable "ecr_repository_name" {
  description = "Name of the Batch job definition"
  type        = string
  # Example: "tbi_dems_zip_worker_jobdef_dev"
}