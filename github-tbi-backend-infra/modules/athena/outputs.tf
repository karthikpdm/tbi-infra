
output "athena_catalog_name" {
  description = "Athena federated data catalog name — passed to QuickSight module as athena_catalog_name to configure the QuickSight data source connection"
  value       = aws_athena_data_catalog.federated.name
}

output "athena_workgroup_name" {
  description = "Athena workgroup name — passed to QuickSight module as athena_workgroup_name to scope all QuickSight queries to this workgroup for cost control and encryption enforcement"
  value       = aws_athena_workgroup.main.name
}