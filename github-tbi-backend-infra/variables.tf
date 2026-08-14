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
  }))

}

# variable "cors_allowed_origins" {
#   description = "List of allowed origins for CORS"
#   type        = list(string)
#   default     = []
# }

variable "amplify_bucket_name_arn" {
  type        = string
  description = "S3 bucket arn created by Amplify frontend"
}

variable "amplify_bucket_name" {
  type        = string
  description = "S3 bucket arn created by Amplify frontend"
}

# variable "amplify_app_name" {
#   type = string
# }

# variable "amplify_branch_name" {
#   type = string
# }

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

variable "quicksight_bundle_zip" {
  description = "List of QuickSight DataSource IDs"
  type        = string
}

variable "access_log_bucket" {
  description = "Existing S3 bucket name for access logs"
  type        = string
  default     = ""
}

variable "ses_email" {
  description = "email"
  type        = string
}


variable "amplify_app_name" {
  type = string
}

variable "custom_domain" {
  type    = string
  default = null
}

variable "amplify_branch_name" {
  type = string
}

# variable "s3_kms_key_arn" {
#   type = string
# }

variable "qs_admin_group_name" {
  description = "qs_readonly_admin_name"
  type        = string
}

variable "qs_readonly_group_name" {
  description = "qs_readonly_group_name"
  type        = string
}


