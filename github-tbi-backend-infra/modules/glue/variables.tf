
variable "company" {
  description = "Company name — used in resource naming convention {company}_{project}_{name}_{environment}"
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

variable "region" {
  description = "AWS region — used to construct scoped IAM policy ARNs and the CloudWatch Logs KMS condition"
  type        = string
}

variable "account_id" {
  description = "AWS account ID — used to construct scoped IAM policy resource ARNs for DynamoDB, Glue catalog, and CloudWatch"
  type        = string
}

variable "glue_connection_name" {
  description = "Glue connection name suffix — prefixed with company_project_ to produce the full connection name e.g. tbi_dems_glue_connection_test"
  type        = string
}

variable "glue_crawler_name" {
  description = "Glue crawler name suffix — prefixed with company_project_ to produce the full crawler name e.g. tbi_dems_glue_crawler_test"
  type        = string
}

variable "glue_catalog_database_name" {
  description = "Glue catalog database name suffix — prefixed with company_project_ to produce the full database name used by Athena for federated queries"
  type        = string
}

variable "athena_spill_bucket" {
  description = "S3 bucket name for Athena connector spill data — used when federated query intermediate results exceed Lambda memory limits"
  type        = string
}

variable "athena_spill_prefix" {
  description = "S3 key prefix for Athena spill files — organises spill data under a specific folder within the spill bucket"
  type        = string
}

variable "quicksight_dynamodb_table_name" {
  description = "DynamoDB table name to crawl — the crawler scans this table to discover its schema and writes it to the Glue catalog for Athena SQL queries"
  type        = string
}

variable "glue_crawler_role_name" {
  description = "Glue crawler IAM role name suffix — prefixed with company_project_ to produce the full role name e.g. tbi_dems_glue_crawler_role_test"
  type        = string
}

variable "tags" {
  description = "AWS resource tags applied to all Glue resources — inherited from root tags variable"
  type        = map(string)
}