variable "company" {
  description = "Company name — used in resource naming convention {company}-{project}-athena-connector-{environment}"
  type        = string
}

variable "project" {
  description = "Project name — used in resource naming convention"
  type        = string
}

variable "environment" {
  description = "Environment name e.g. test, dev, prod — appended to all resource names to keep environments isolated"
  type        = string
}

variable "glue_connection_name" {
  description = "Glue connection name — passed to the SAR connector stack so the Athena Lambda connector uses the correct DynamoDB Glue connection for schema discovery"
  type        = string
}

variable "athena_spill_bucket" {
  description = "S3 bucket name for Athena connector spill data — used when federated query results exceed Lambda memory limits during large DynamoDB scans"
  type        = string
}

variable "athena_workgroup_results_bucket" {
  description = "S3 bucket name where Athena writes query result CSV files — referenced as the output_location in the workgroup result configuration"
  type        = string
}

variable "athena_workgroup_results_prefix" {
  description = "S3 key prefix for Athena query results — organises result files under a specific folder e.g. tbi_dems_athena_results within the results bucket"
  type        = string
}

variable "athena_data_catalog_name" {
  description = "Athena data catalog name suffix — prefixed with company_project_ and suffixed with _environment in the resource to produce tbi_dems_{name}_{environment}"
  type        = string
}

variable "athena_workgroup_name" {
  description = "Athena workgroup name suffix — prefixed with company_project_ and suffixed with _environment to produce tbi_dems_{name}_{environment}"
  type        = string
}

variable "tags" {
  description = "AWS resource tags applied to the Athena workgroup — inherited from root tags variable"
  type        = map(string)
}

variable "athena_kms_key_arn" {
  description = "Customer managed KMS key ARN for Athena query result encryption — replaces SSE_S3 to provide CloudTrail audit logs for all evidence query result encrypt/decrypt operations"
  type        = string
}