

output "bucket_arn" {
  description = "S3 bucket ARN — used by IAM module to scope auth/unauth role S3 access policies"
  value       = aws_s3_bucket.this.arn
}

output "bucket_name" {
  description = "S3 bucket name — passed to buildspec.yml placeholder replacement and Lambda env vars as BUCKET"
  value       = aws_s3_bucket.this.bucket
}

output "access_logs_bucket_name" {
  description = "S3 access logs bucket name — stores all S3 access requests for security audit"
  value       = aws_s3_bucket.access_logs.bucket
}