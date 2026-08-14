# ============================================================================
# OUTPUTS
# ============================================================================
# output "batch_service_role_arn" {
#   value = aws_iam_role.batch_service_role.arn
# }

# output "batch_service_role_name" {
#   value = aws_iam_role.batch_service_role.name
# }

# output "batch_spot_fleet_role_arn" {
#   value = aws_iam_role.batch_spot_fleet_role.arn
# }

output "batch_ec2_instance_role_arn" {
  value = aws_iam_role.batch_ec2_instance_role.arn
}

output "batch_ec2_instance_profile_arn" {
  value = aws_iam_instance_profile.batch_ec2_instance_profile.arn
}

output "batch_job_role_arn" {
  value = aws_iam_role.batch_job_role.arn
}

output "batch_job_role_name" {
  value = aws_iam_role.batch_job_role.name
}
