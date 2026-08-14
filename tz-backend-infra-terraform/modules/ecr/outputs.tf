# ============================================================================
# ECR Module Outputs (modules/batch-ecr/outputs.tf)
# ============================================================================

# ============================================================================
# OUTPUTS
# ============================================================================
output "repository_url" {
  value       = aws_ecr_repository.batch_zip_worker.repository_url
  description = "ECR repository URL for use in Batch job definition"
}

output "repository_arn" {
  value       = aws_ecr_repository.batch_zip_worker.arn
  description = "ECR repository ARN"
}

# output "image_uri_latest" {
#   value       = "${aws_ecr_repository.batch_zip_worker.repository_url}:latest"
#   description = "Full image URI with 'latest' tag"
# }

# output "image_uri_versioned" {
#   value       = "${aws_ecr_repository.batch_zip_worker.repository_url}:${local.docker_tag}"
#   description = "Full image URI with git commit hash tag"
# }

# output "git_commit_hash" {
#   value       = local.docker_tag
#   description = "Git commit hash used for image tag"
# }

# output "image_uri" {
#   value = "${aws_ecr_repository.batch_zip_worker.repository_url}:${null_resource.docker_build.triggers.build_hash}"
# }

# Inside modules/ecr/outputs.tf
output "image_uri" {
  description = "The complete ECR Image URI tagged with our content fingerprint"
  value       = "${aws_ecr_repository.batch_zip_worker.repository_url}:${local.image_tag}"
}
