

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