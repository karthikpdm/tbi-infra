
############################################
# KMS KEY FOR S3 ENCRYPTION
# Creates a customer-managed KMS key for
# encrypting Amplify S3 storage bucket at rest
# enable_key_rotation = true — AWS auto-rotates
# the key material annually for security best practice
# deletion_window_in_days = 30 — 30 day safety window
# before permanent deletion if key is accidentally destroyed
#
# Key Policy:
# KeyAdministration — root account has full key admin rights
# AllowS3Usage — any principal in this account can use the key
# ONLY when the request comes via S3 service (kms:ViaService)
# WHY kms:ViaService: prevents direct key usage outside S3 —
# ensures key is only used for S3 encryption/decryption
############################################
resource "aws_kms_key" "s3" {
  description             = "Customer managed KMS key for Amplify S3 storage bucket encryption"
  enable_key_rotation     = true
  deletion_window_in_days = 30

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "KeyAdministration"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${var.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowS3Usage"
        Effect    = "Allow"
        Principal = "*"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            # Restricts key usage to this account only
            "kms:CallerAccount" = var.account_id
            # Restricts key usage to S3 service only — prevents direct API calls
            "kms:ViaService" = "s3.${var.region}.amazonaws.com"
          }
        }
      },
      
      {
        # SECURITY FIX: Allow CloudTrail to use this key
        # WHY: If CloudTrail is enabled to audit S3 access,
        # it needs to encrypt its log files using this key
        Sid    = "AllowCloudTrailUsage"
        Effect = "Allow"
        Principal = {
          Service = "cloudtrail.amazonaws.com"
        }
        Action = [
          "kms:GenerateDataKey*",
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = "*"
      }
    ]
  })

  tags = var.tags
}

############################################
# KMS KEY ALIAS
# Human-readable name for the KMS key
############################################
resource "aws_kms_alias" "s3" {
  name          = "alias/${var.company}-${var.project}-amplify-s3-kmskey-${var.environment}"
  target_key_id = aws_kms_key.s3.id
}