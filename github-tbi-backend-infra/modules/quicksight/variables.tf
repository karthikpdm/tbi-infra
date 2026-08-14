############################################
# QUICKSIGHT MODULE — variables.tf
############################################

variable "bundle_zip_path" {
  description = "Absolute path to the QuickSight asset bundle zip file — contains exported dashboard, analysis, datasets, and datasources to import into QuickSight"
  type        = string
}

variable "qs_dashboard_id" {
  description = "QuickSight dashboard ID — used in the bundle import provisioner to check if the dashboard already exists before importing and in the destroy provisioner to delete it"
  type        = string
}

variable "qs_analysis_id" {
  description = "QuickSight analysis ID — used in the destroy provisioner to delete the analysis before deleting datasets and datasources"
  type        = string
}

variable "qs_dataset_caseevent_id" {
  description = "QuickSight CaseEvent dataset ID — used in the set_permissions provisioner to grant admin and readonly group access to this dataset"
  type        = string
}

variable "qs_dataset_caseeventlogtemp_id" {
  description = "QuickSight CaseEventLogTemp dataset ID — used in the set_permissions provisioner to grant admin and readonly group access to this dataset"
  type        = string
}

variable "qs_datasource_caseeventlogtemp_id" {
  description = "QuickSight CaseEventLogTemp datasource ID — used in the set_permissions provisioner to grant admin and readonly group access to this datasource"
  type        = string
}

variable "qs_datasource_caseevent_id" {
  description = "QuickSight CaseEvent datasource ID — used in the set_permissions provisioner to grant admin and readonly group access to this datasource"
  type        = string
}

variable "company" {
  description = "Company name — used to construct the Athena connector Lambda ARN in the QuickSight service role policy"
  type        = string
}

variable "project" {
  description = "Project name — used to construct the Athena connector Lambda ARN in the QuickSight service role policy"
  type        = string
}

variable "environment" {
  description = "Environment name e.g. test, dev, prod — used to construct the Athena connector Lambda ARN in the QuickSight service role policy"
  type        = string
}

variable "region" {
  description = "AWS deployment region — used to construct scoped IAM policy resource ARNs for Athena, Glue, S3, and Lambda"
  type        = string
}

variable "account_id" {
  description = "AWS account ID — used to construct scoped IAM policy resource ARNs for all QuickSight service role permissions"
  type        = string
}

variable "athena_workgroup_name" {
  description = "Athena workgroup name — scoped in the QuickSight service role policy to allow QuickSight to execute queries only in this workgroup"
  type        = string
  default     = "tbi_dems_athena_workgroup_dev"
}

variable "athena_catalog_name" {
  description = "Athena federated data catalog name — scoped in the QuickSight service role policy to allow QuickSight to access only this catalog"
  type        = string
  default     = "tbi_dems_athena_catalog_dev"
}

variable "glue_database_name" {
  description = "Glue catalog database name — scoped in the QuickSight service role policy to restrict Glue read access to this specific database and its tables"
  type        = string
  default     = "tbi_dems_glue_catalog_dev"
}

variable "glue_connection_name" {
  description = "Glue connection name — scoped in the QuickSight service role policy to allow QuickSight to read the DynamoDB Glue connection configuration"
  type        = string
  default     = "tbi_dems_glue_connection_dev"
}

variable "athena_results_bucket" {
  description = "S3 bucket name for Athena query results — QuickSight needs full read/write access to this bucket to execute and retrieve query results"
  type        = string
  default     = "tbi-dems-athena1-dev"
}

variable "athena_connector_lambda_name" {
  description = "Athena connector Lambda function name — used for reference, actual ARN is constructed from company, project, environment variables in the policy"
  type        = string
  default     = "tbi-dems-athena-connector-dev"
}

variable "athena_connector_lambda_name_alt" {
  description = "Alternate Athena connector Lambda name format using underscores — referenced in Glue connection configuration"
  type        = string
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