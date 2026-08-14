
variable "bundle_zip_path" {
  description = "Path to the QuickSight asset bundle zip file"
  type        = string
}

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


variable "company"      { type = string }
variable "project"      { type = string }
variable "environment"  { type = string }
variable "region" { type = string }
variable "account_id" {type = string}


variable "athena_workgroup_name" {
  description = "Athena workgroup name"
  default     = "tbi_dems_athena_workgroup_dev"
}

variable "athena_catalog_name" {
  description = "Athena federated Lambda catalog name"
  default     = "tbi_dems_athena_catalog_dev"
}

variable "glue_database_name" {
  description = "Glue catalog database name"
  default     = "tbi_dems_glue_catalog_dev"
}

variable "glue_connection_name" {
  description = "Glue connection name used by Lambda connector"
  default     = "tbi_dems_glue_connection_dev"
}

variable "athena_results_bucket" {
  description = "S3 bucket for Athena query results and spill"
  default     = "tbi-dems-athena1-dev"
}

variable "athena_connector_lambda_name" {
  description = "Primary Athena DynamoDB connector Lambda function name"
  default     = "tbi-dems-athena-connector-dev"
}

variable "athena_connector_lambda_name_alt" {
  description = "Alternate Athena connector Lambda name referenced in Glue connection"
  default     = "tbi_dems_athena_connector_dev"
}

variable "qs_admin_group_name" {
  description = "qs_readonly_admin_name"
  type        = string
}

variable "qs_readonly_group_name" {
  description = "qs_readonly_group_name"
  type        = string
}