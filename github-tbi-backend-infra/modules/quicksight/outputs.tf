############################################
# QUICKSIGHT MODULE — outputs.tf
############################################

output "admin_group_arn" {
  description = "QuickSight admin group ARN — used in the bundle import permissions provisioner to grant full CRUD access on dashboards, datasets, and datasources"
  value       = aws_quicksight_group.admin.arn
}

output "readonly_group_arn" {
  description = "QuickSight readonly group ARN — used in the bundle import permissions provisioner to grant view-only access on dashboards and datasets"
  value       = aws_quicksight_group.readonly.arn
}