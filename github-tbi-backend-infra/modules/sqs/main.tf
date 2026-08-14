resource "aws_sqs_queue" "this" {
  name                      = var.queue_name
  visibility_timeout_seconds = var.visibility_timeout
  message_retention_seconds  = var.message_retention_seconds
  max_message_size = var.max_message_size

  # kms_master_key_id = "alias/aws/sqs"

    # SECURITY FIX: Use customer managed KMS key instead of alias/aws/sqs
  # WHY: Customer managed key gives you:
  # 1. Full audit trail via CloudTrail
  # 2. Ability to revoke access by disabling the key
  # 3. Cross-account access control
  # alias/aws/sqs is AWS-managed — you cannot audit or revoke it
  kms_master_key_id                 = var.sqs_kms_key_arn
  kms_data_key_reuse_period_seconds = 300

  
}


