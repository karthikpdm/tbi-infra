

output "arn" {
  description = "DynamoDB table ARN — used in IAM policies to scope Lambda permissions to this specific table"
  value       = aws_dynamodb_table.this.arn
}

output "name" {
  description = "DynamoDB table name — used in Lambda env vars as CASE_TABLE, EVIDENCE_TABLE etc"
  value       = aws_dynamodb_table.this.name
}

output "stream_arn" {
  description = "DynamoDB Stream ARN — used in aws_lambda_event_source_mapping to trigger dbTriggerFunction and cleanUp Lambdas on table changes"
  value       = aws_dynamodb_table.this.stream_arn
}


output "stream_label" {
  value       = try(aws_dynamodb_table.this.stream_label, null)
  description = "DynamoDB streams label"
}

output "has_gsi" {
  value       = local.is_jobs_table
  description = "Whether this table has the requested_by-index GSI"
}

output "gsi_name" {
  value       = local.is_jobs_table ? "requested_by-index" : null
  description = "Name of the GSI (if jobs table)"
}

output "gsi_details" {
  value = local.is_jobs_table ? {
    index_name = "requested_by-index"
    hash_key   = "requested_by"
    range_key  = "created_at"
    status     = "ACTIVE (after table creation)"
    purpose    = "Query downloads by user (requested_by)"
  } : null
  description = "GSI details for jobs table"
}

# output "job_table_query_info" {
#   value = local.is_jobs_table ? {
#     gsi_query_pattern = "Query requested_by-index with user ID to list their downloads"
#     lambda_use_case   = "list-downloads mode in generatePreSignedUrl Lambda"
#     required_iam      = "dynamodb:Query on table/tbi_dems_job_table_${env}/index/*"
#   } : null
#   description = "Information for querying jobs table"
# }