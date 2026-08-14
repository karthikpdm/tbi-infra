############################################
# API outputs
############################################

output "api_id" { value = module.api.api_id }
# output "default_invoke" { value = module.api.default_invoke_url }
output "dev_invoke" { value = module.api.dev_invoke_url }
output "lambda_arns" { value = { for k, m in module.lambda : k => m.arn } }



############################################
# Lambda outputs
############################################

output "lambda_invoke_arns" {
  value = { for k, m in module.lambda : k => m.invoke_arn }
}


output "lambda_names" {
  value = {for k, m in module.lambda : k => m.name}
}

output "arn" {
  value = {for k, m in module.lambda : k => m.arn}
}

############################################
# IAM role arn outputs
############################################

output "iam_role_arns" {
  value = { for k, m in module.iam_roles : k => m.role_arn }
}

############################################
# S3 outputs
############################################

output "bucket_name" {
  value = module.s3_buckets["tbi-transcribe-output1"].bucket_name
}

output "bucket_id" {
  value = module.s3_buckets["tbi-transcribe-output1"].bucket_id
}

output "bucket_arn" {
  value = module.s3_buckets["tbi-transcribe-output1"].bucket_arn
}



############################################
# DynamoDB outputs
############################################

output "dynamodb_table_arns" {
  value = { for k, m in module.ddb_tables : k => m.arn }
}

output "dynamodb_table_names" {
  value = { for k, m in module.ddb_tables : k => m.name }
}

output "dynamodb_stream_arn" {
  value = { for k, m in module.ddb_tables : k => m.stream_arn }
}



############################################
# Glue & Athena outputs
############################################

output "athena_workgroup_name" {
  value = module.athena.athena_workgroup_name
}

output "athena_catalog_name" {
  value = module.athena.athena_catalog_name
}

output "glue_connection_name" {
  value = module.glue.glue_connection_name
}

output "glue_crawler_name" {
  value = module.glue.glue_crawler_name
}



############################################
# SSM outputs
############################################

output "ssm_parameter_names" {
  value = { for k, m in module.ssm_parameters : k => m.parameter_name }
}