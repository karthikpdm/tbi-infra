variable "company"      { type = string }
variable "project"      { type = string }
variable "environment"  { type = string }
variable "region"       { type = string }
variable "account_id" {type = string}

variable "glue_connection_name" {
  type = string
}

variable "glue_crawler_name" {
  type = string
}

variable "glue_catalog_database_name" {
  type = string
}


variable "athena_spill_bucket" {
  description = "S3 bucket used for Athena federated spill data"
  type        = string
}

variable "athena_spill_prefix" {
  description = "S3 bucket used for Athena federated spill data"
  type        = string
}

variable "quicksight_dynamodb_table_name" {
  description = "S3 bucket used for Athena federated spill data"
  type        = string
}

variable "tags" {
  type = map(string)
}



# IAM role purpose name
variable "glue_crawler_role_name" {
  description = "Purpose name for Glue crawler IAM role"
  type        = string
}





