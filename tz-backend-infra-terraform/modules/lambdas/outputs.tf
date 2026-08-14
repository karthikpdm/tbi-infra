output "name" {
  description = "Lambda function name — used in aws_lambda_permission and aws_lambda_event_source_mapping to reference this specific function"
  value       = aws_lambda_function.this.function_name
}

output "arn" {
  description = "Lambda function ARN — used in aws_lambda_permission source_arn and S3 bucket notification lambda_function_arn"
  value       = aws_lambda_function.this.arn
}

output "invoke_arn" {
  description = "Lambda invoke ARN — passed to the API Gateway integration as integration_uri so API Gateway can call this Lambda via AWS_PROXY"
  value       = aws_lambda_function.this.invoke_arn
}
