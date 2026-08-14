#################################################################
# S3 KMS Outputs
#################################################################
output "s3_kms_key_id" {
  description = "KMS Key ID used for S3 encryption"
  value       = aws_kms_key.s3.id
}

output "s3_kms_key_arn" {
  description = "KMS Key ARN used for S3 encryption"
  value       = aws_kms_key.s3.arn
}

output "s3_kms_alias_name" {
  description = "Alias name for S3 KMS key"
  value       = aws_kms_alias.s3.name
}

#################################################################
# DynamoDB KMS Outputs
#################################################################
output "dynamodb_kms_key_id" {
  description = "KMS Key ID used for DynamoDB encryption"
  value       = aws_kms_key.dynamodb.id
}

output "dynamodb_kms_key_arn" {
  description = "KMS Key ARN used for DynamoDB encryption"
  value       = aws_kms_key.dynamodb.arn
}

output "dynamodb_kms_alias_name" {
  description = "Alias name for DynamoDB KMS key"
  value       = aws_kms_alias.dynamodb.name
}

#################################################################
# CloudWatch Logs KMS Outputs
#################################################################
output "cloudwatch_kms_key_id" {
  description = "KMS Key ID used for CloudWatch Logs encryption"
  value       = aws_kms_key.cloudwatch_logs.id
}

output "cloudwatch_kms_key_arn" {
  description = "KMS Key ARN used for CloudWatch Logs encryption"
  value       = aws_kms_key.cloudwatch_logs.arn
}

output "cloudwatch_kms_alias_name" {
  description = "Alias name for CloudWatch Logs KMS key"
  value       = aws_kms_alias.dynamodb.name
}


# ... existing outputs ...

output "sqs_kms_key_arn" {
  description = "KMS Key ARN for SQS encryption"
  value       = aws_kms_key.sqs.arn
}

output "sqs_kms_key_id" {
  description = "KMS Key ID for SQS encryption"
  value       = aws_kms_key.sqs.id
}

output "ddb_backup_kms_key_arn" {
  description = "AWS Backup KMS Key ARN"
  value       = aws_kms_key.backup.arn
}

output "ddb_backup_kms_alias" {
  description = "AWS Backup KMS Alias"
  value       = aws_kms_alias.backup_alias.name
}