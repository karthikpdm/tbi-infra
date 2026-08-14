
output "s3_kms_key_id" {
  description = "KMS key ID — used as target_key_id when creating additional aliases"
  value       = aws_kms_key.s3.id
}

output "s3_kms_key_arn" {
  description = "KMS key ARN — passed to module.s3 as s3_kms_key_arn for bucket encryption configuration"
  value       = aws_kms_key.s3.arn
}

output "s3_kms_alias_name" {
  description = "KMS key alias name — used to identify the key in AWS console and CLI"
  value       = aws_kms_alias.s3.name
}