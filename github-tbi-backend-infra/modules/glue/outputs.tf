output "glue_connection_name" {
  description = "Glue connection name — passed to the Athena module as glue_connection_name to register the DynamoDB connection in the Athena federated data catalog"
  value       = aws_glue_connection.athena_dynamodb_connection.name
}

output "glue_connection_id" {
  description = "Glue connection ID — used as a dependency reference to confirm the connection exists before the Athena connector uses it"
  value       = aws_glue_connection.athena_dynamodb_connection.id
}

output "glue_catalog_database_name" {
  description = "Glue catalog database name — passed to the Athena and QuickSight modules to identify the database containing the crawled DynamoDB schema"
  value       = aws_glue_catalog_database.dynamodb_db.name
}

output "glue_crawler_name" {
  description = "Glue crawler name — used in the post-crawl datetime format fix provisioner and for manual crawler runs via AWS CLI"
  value       = aws_glue_crawler.dynamodb_crawler.name
}

output "glue_crawler_id" {
  description = "Glue crawler ID — used as a trigger in null_resource.fix_glue_datetime_format to re-run the datetime patch when the crawler is recreated"
  value       = aws_glue_crawler.dynamodb_crawler.id
}

output "glue_crawler_role_name" {
  description = "Glue crawler IAM role name — referenced in the transcribe output bucket policy to grant the crawler role write access to S3"
  value       = aws_iam_role.glue_crawler_role.name
}

output "glue_crawler_role_arn" {
  description = "Glue crawler IAM role ARN — used in IAM policies and the KMS key policy to grant the crawler role encrypt and decrypt permissions"
  value       = aws_iam_role.glue_crawler_role.arn
}