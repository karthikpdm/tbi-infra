
#######################################################################################################################################
#                                              # KMS Key for S3 Encryption                                                                #
#######################################################################################################################################



# Purpose: Creates a customer-managed KMS key used to encrypt S3 bucket data at rest
resource "aws_kms_key" "s3" {
  description             = "kms key for the s3 encryption"
  enable_key_rotation     = true
  deletion_window_in_days = 30

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "KeyAdministration"
        Effect    = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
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
            "kms:CallerAccount" = var.account_id
            "kms:ViaService"    = "s3.${var.region}.amazonaws.com"
          }
        }
      },
      {
        Sid    = "AllowTranscribeServiceDecrypt"
        Effect = "Allow"
        Principal = {
          Service = "transcribe.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:CallerAccount" = var.account_id
          }
        }
      }
    ]
  })

  tags = var.tags
}

# KMS Alias
resource "aws_kms_alias" "s3" {
  name          = "alias/${var.company}-${var.project}-s3-kmskey-${var.environment}"
  target_key_id = aws_kms_key.s3.id
}



#######################################################################################################################################
#                                               DynamoDB Encryption                                                                  #
#######################################################################################################################################


# KMS Key for DynamoDB Encryption: Creates a customer-managed KMS key for encrypting DynamoDB tables
resource "aws_kms_key" "dynamodb" {
  description             = "${var.company}-${var.project}-dynamodb-${var.environment}"
  enable_key_rotation     = true
  deletion_window_in_days = 30

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [

      # Root Access :Purpose: Allows full administrative control of the KMS key to the AWS account root
      {
        Sid       = "EnableRootAccess"
        Effect    = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },

      # Allow DynamoDB Service Usage   Purpose: Allows DynamoDB service to encrypt/decrypt data using this KMS key
      {
        Sid       = "AllowDynamoDBUsage"
        Effect    = "Allow"
        Principal = "*"
        Action    = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey",
          "kms:CreateGrant"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:CallerAccount" = var.account_id
            "kms:ViaService"    = "dynamodb.${var.region}.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = var.tags
}

# KMS Alias
resource "aws_kms_alias" "dynamodb" {
  name          = "alias/${var.company}-${var.project}-dynamodb-${var.environment}"
  target_key_id = aws_kms_key.dynamodb.key_id
}




#######################################################################################################################################
#                                               Cloudwatch logs +  lambda   Encryption                                                                  #
#######################################################################################################################################


resource "aws_kms_key" "cloudwatch_logs" {
  description             = "${var.company}-${var.project}-cloudwatch-lambda-${var.environment}"
  enable_key_rotation     = true
  deletion_window_in_days = 30

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [

      # Root gets full access — this is the AWS recommended baseline
      # Without kms:* on root, you can permanently lose access to the key
      {
        Sid    = "KeyAdministration"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },

      # CloudWatch Logs service — NO conditions at all
      # Conditions on service principals cause AccessDenied
      # because the service calls come from AWS infrastructure
      # not from within your account context
      {
        Sid    = "AllowCloudWatchLogsUsage"
        Effect = "Allow"
        Principal = {
          Service = "logs.${var.region}.amazonaws.com"
        }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:DescribeKey",
          "kms:CreateGrant"
        ]
        Resource = "*"
      }
    ]
  })

  tags = var.tags
}

resource "aws_kms_alias" "cloudwatch_logs" {
  name          = "alias/${var.company}-${var.project}-cloudwatch-lambda-${var.environment}"
  target_key_id = aws_kms_key.cloudwatch_logs.key_id
}




#######################################################################################################################################
#                                             # KMS Key for SQS Encryption
#######################################################################################################################################


# WHY: Provides CloudTrail audit logs for all queue encryption/decryption operations
resource "aws_kms_key" "sqs" {
  description             = "${var.company}-${var.project}-sqs-${var.environment}"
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
        Sid    = "AllowSQSUsage"
        Effect = "Allow"
        Principal = "*"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:CallerAccount" = var.account_id
            "kms:ViaService"    = "sqs.${var.region}.amazonaws.com"
          }
        }
      },
      {
        # SNS/Lambda need to decrypt messages from SQS
        Sid    = "AllowLambdaServiceDecrypt"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:CallerAccount" = var.account_id
          }
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_kms_alias" "sqs" {
  name          = "alias/${var.company}-${var.project}-sqs-${var.environment}"
  target_key_id = aws_kms_key.sqs.key_id
}



#######################################################################################################################################
# KMS Key for AWS Backup (DynamoDB Backups)
#######################################################################################################################################

resource "aws_kms_key" "backup" {
  description             = "${var.company}-${var.project}-ddb-backup-${var.environment}"
  enable_key_rotation     = true
  deletion_window_in_days = 30

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [

      ##################################################
      # Root Administration
      ##################################################
      {
        Sid    = "EnableRootPermissions"
        Effect = "Allow"

        Principal = {
          AWS = "arn:aws:iam::${var.account_id}:root"
        }

        Action   = "kms:*"
        Resource = "*"
      },

      ##################################################
      # AWS Backup Key Usage
      ##################################################
      {
        Sid    = "AllowAWSBackupUsage"
        Effect = "Allow"

        Principal = {
          Service = "backup.amazonaws.com"
        }

        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncryptFrom",
          "kms:ReEncryptTo",
          "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext",
          "kms:DescribeKey"
        ]

        Resource = "*"

        Condition = {
          StringEquals = {
            "kms:CallerAccount" = var.account_id
            "kms:ViaService"    = "backup.${var.region}.amazonaws.com"
          }
        }
      },

      ##################################################
      # AWS Backup Grant Management
      ##################################################
      {
        Sid    = "AllowAWSBackupGrantManagement"
        Effect = "Allow"

        Principal = {
          Service = "backup.amazonaws.com"
        }

        Action = [
          "kms:CreateGrant",
          "kms:ListGrants",
          "kms:RevokeGrant"
        ]

        Resource = "*"

        Condition = {
          Bool = {
            "kms:GrantIsForAWSResource" = true
          }

          StringEquals = {
            "kms:CallerAccount" = var.account_id
          }
        }
      }
    ]
  })

  tags = merge(
    var.tags,
    {
      Service = "AWSBackup"
      Purpose = "DynamoDBBackupEncryption"
    }
  )
}

#######################################################################################################################################
# KMS Alias for AWS Backup
#######################################################################################################################################

resource "aws_kms_alias" "backup_alias" {
  name          = "alias/${var.company}-${var.project}-ddb-backup-${var.environment}"
  target_key_id = aws_kms_key.backup.key_id
}