output "admin_group_arn" {
  value       = aws_quicksight_group.admin.arn
  description = "ARN of the admin group"
}

output "readonly_group_arn" {
  value       = aws_quicksight_group.readonly.arn
  description = "ARN of the readonly group"
}