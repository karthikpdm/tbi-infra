output "glue_connection_name" {
  description = "Name of the Glue connection for Athena federated queries"
  value       = aws_glue_connection.athena_dynamodb_connection.name
}

output "glue_connection_id" {
  description = "ID of the Glue connection"
  value       = aws_glue_connection.athena_dynamodb_connection.id
}

output "glue_catalog_database_name" {
  description = "Name of the Glue catalog database"
  value       = aws_glue_catalog_database.dynamodb_db.name
}

output "glue_crawler_name" {
  description = "Name of the Glue crawler"
  value       = aws_glue_crawler.dynamodb_crawler.name
}

output "glue_crawler_id" {
  description = "ID of the Glue crawler"
  value       = aws_glue_crawler.dynamodb_crawler.id
}


output "glue_crawler_role_name" {
  description = "Name of the Glue crawler IAM role"
  value       = aws_iam_role.glue_crawler_role.name
}

output "glue_crawler_role_arn" {
  description = "ARN of the Glue crawler IAM role"
  value       = aws_iam_role.glue_crawler_role.arn
}

