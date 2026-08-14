##################################################
# Environment
##################################################

variable "environment" {
  description = "Deployment environment"
  type        = string
}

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



##################################################
# DynamoDB Table ARNs
##################################################

variable "ddb_table_arns" {
  description = "List of DynamoDB table ARNs to protect with AWS Backup"
  type        = list(string)
}

##################################################
# Resource Tags
##################################################

variable "tags" {
  description = "Tags applied to AWS Backup resources"
  type        = map(string)
  default     = {}
}


variable "ddb_backup_kms_key_arn" {
  description = "ddb_backup_kms_key_arn"
  type        = string
}
