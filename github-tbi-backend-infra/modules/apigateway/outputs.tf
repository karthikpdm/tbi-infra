

output "api_id" {
  description = "API Gateway ID — used in root main.tf to construct Lambda invoke ARNs and the full API URL"
  value       = aws_apigatewayv2_api.this.id
}

output "api_arn" {
  description = "API Gateway ARN — used in IAM policies that need to reference this specific API"
  value       = aws_apigatewayv2_api.this.arn
}

output "default_invoke_url" {
  description = "Base URL for the $default stage — format: https://{api-id}.execute-api.{region}.amazonaws.com/ — returns null if default stage not created"
  value       = try(aws_apigatewayv2_stage.default[0].invoke_url, null)
}

output "dev_invoke_url" {
  description = "URL for the named environment stage — format: https://{api-id}.execute-api.{region}.amazonaws.com/{stage}/ — used by the Amplify frontend as API base URL"
  value       = try(aws_apigatewayv2_stage.dev[0].invoke_url, null)
}