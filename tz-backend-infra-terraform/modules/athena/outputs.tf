
output "athena_catalog_name" {
  value = aws_athena_data_catalog.federated.name
}

output "athena_workgroup_name" {
  value = aws_athena_workgroup.main.name
}
