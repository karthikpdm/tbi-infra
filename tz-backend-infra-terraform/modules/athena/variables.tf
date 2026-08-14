variable "company"      { type = string }
variable "project"      { type = string }
variable "environment"  { type = string }

variable "glue_connection_name" {
  description = "Glue connection name used by the Athena federated connector"
  type        = string
}

variable "athena_spill_bucket" {
  description = "S3 bucket name used as spill bucket for Athena federated queries"
  type        = string
}


variable "athena_workgroup_results_bucket" {
  description = "S3 bucket name for Athena workgroup query results"
  type        = string
}

variable "athena_workgroup_results_prefix" {
  description = "S3 prefix (folder) for Athena workgroup query results"
  type        = string
}

variable "athena_data_catalog_name" {
  description = "data_catalog_name"
  type        = string
}

variable "athena_workgroup_name" {
  description = "data_catalog_name"
  type        = string
}

variable "s3_kms_key_arn" {
  description = "data_catalog_name"
  type        = string
}


variable "account_id" {
  description = "AWS Account ID"
  type        = string
}

variable "tags" {
  description = "Common tags applied to Athena resources"
  type        = map(string)
}




