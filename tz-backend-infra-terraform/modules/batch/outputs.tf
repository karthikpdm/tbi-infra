# ============================================================================
# Batch Module Outputs (modules/batch/outputs.tf)
# ============================================================================

output "batch_compute_environment_arn" {
  value       = aws_batch_compute_environment.compute_environment.arn
  description = "ARN of the Batch compute environment"
}

output "batch_compute_environment_name" {
  value       = aws_batch_compute_environment.compute_environment.compute_environment_name
  description = "Name of the Batch compute environment"
}

output "batch_job_queue_arn" {
  value       = aws_batch_job_queue.batch_job_queue.arn
  description = "ARN of the Batch job queue"
}

output "batch_job_queue_name" {
  value       = aws_batch_job_queue.batch_job_queue.name
  description = "Name of the Batch job queue (use in Lambda SubmitJob calls)"
}

output "batch_job_definition_arn" {
  value       = aws_batch_job_definition.job_definition.arn
  description = "ARN of the Batch job definition (includes latest revision)"
}

output "batch_job_definition_name" {
  value       = aws_batch_job_definition.job_definition.name
  description = "Name of the Batch job definition"
}

output "batch_job_definition_revision" {
  value       = aws_batch_job_definition.job_definition.revision
  description = "Revision number of the job definition"
}

output "batch_security_group_id" {
  value       = aws_security_group.batch_compute.id
  description = "Security group ID for Batch compute environment"
}

output "batch_log_group_name" {
  value       = aws_cloudwatch_log_group.batch_job_logs.name
  description = "CloudWatch Log Group name for Batch job logs"
}

output "batch_log_group_arn" {
  value       = aws_cloudwatch_log_group.batch_job_logs.arn
  description = "CloudWatch Log Group ARN for Batch job logs"
}

# ============================================================================
# Cross-Module Reference Outputs (for main.tf)
# ============================================================================

# output "batch_configuration_summary" {
#   value = {
#     compute_environment   = aws_batch_compute_environment.zip_worker.compute_environment_name
#     job_queue            = aws_batch_job_queue.zip_worker.name
#     job_definition       = aws_batch_job_definition.zip_worker.name
#     max_vcpus            = aws_batch_compute_environment.zip_worker.compute_resources[0].max_vcpus
#     instance_types       = aws_batch_compute_environment.zip_worker.compute_resources[0].instance_type
#     job_vcpu             = var.job_vcpu
#     job_memory_mb        = var.job_memory_mb
#     job_timeout_hours    = var.job_timeout_seconds / 3600
#     container_image      = var.container_image
#   }
#   description = "Summary of Batch configuration for reference"
# }
