output "api_id" {
  value = aws_apigatewayv2_api.this.id
}

output "api_arn" {
  value = aws_apigatewayv2_api.this.arn
}

# output "default_invoke_url" {
#   value = try(aws_apigatewayv2_stage.default[0].invoke_url, null)
# }

output "dev_invoke_url" {
  value = try(aws_apigatewayv2_stage.dev[0].invoke_url, null)
}

output "dev_stage_arn" {
  description = "The Amazon Resource Name of the development API Gateway stage"
  # Uses conditional fetching to safely read the ARN if the stage count is set to 1
  value       = length(aws_apigatewayv2_stage.dev) > 0 ? aws_apigatewayv2_stage.dev[0].arn : null
}
