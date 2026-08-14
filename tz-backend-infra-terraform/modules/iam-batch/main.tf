# ============================================================================
# ROOT MODULE: IAM - Batch Roles & Policies
# Location: modules/iam-batch/main.tf
# Purpose: Centralized IAM roles for Batch infrastructure
# Contains: 6 roles with 8 policies for service, EC2, and container access
# ============================================================================

# terraform {
#   required_version = ">= 1.0"
#   required_providers {
#     aws = {
#       source  = "hashicorp/aws"
#       version = "~> 5.0"
#     }
#   }
# }

# # ============================================================================
# # 1. BATCH SERVICE ROLE
# # ============================================================================
# resource "aws_iam_role" "batch_service_role" {
#   name_prefix = "${var.environment}-batch-service-"
#   description = "Service role for AWS Batch"

#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       {
#         Effect = "Allow"
#         Principal = {
#           Service = "batch.amazonaws.com"
#         }
#         Action = "sts:AssumeRole"
#       }
#     ]
#   })

#   tags = var.tags
# }

# resource "aws_iam_role_policy_attachment" "batch_service_role_policy" {
#   role       = aws_iam_role.batch_service_role.name
#   policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBatchServiceRole"
# }

# # ============================================================================
# # 2. SPOT FLEET ROLE
# # ============================================================================
# resource "aws_iam_role" "batch_spot_fleet_role" {
#   name_prefix = "${var.environment}-batch-spot-fleet-"
#   description = "Role for AWS Batch SPOT fleet"

#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       {
#         Effect = "Allow"
#         Principal = {
#           Service = "spotfleet.amazonaws.com"
#         }
#         Action = "sts:AssumeRole"
#       }
#     ]
#   })

#   tags = var.tags
# }

# resource "aws_iam_role_policy_attachment" "spot_fleet_policy" {
#   role       = aws_iam_role.batch_spot_fleet_role.name
#   policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2SpotFleetServiceRole"
# }

# ============================================================================
# 3. EC2 INSTANCE ROLE
# ============================================================================
resource "aws_iam_role" "batch_ec2_instance_role" {
  name_prefix = var.batch_ec2_instance_role
  description = "IAM role for EC2 instances in Batch"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "batch_ec2_ecs_agent_policy" {
  role       = aws_iam_role.batch_ec2_instance_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"
}

resource "aws_iam_role_policy" "batch_ec2_instance_policy" {
  name_prefix = "tbi-dems-batch-ec2-instance-policy-${var.environment}"
  role        = aws_iam_role.batch_ec2_instance_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECRAuthToken"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken"
        ]
        Resource = "*"
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:PutLogEvents",
          "logs:CreateLogStream"
        ]
        Resource = [
          "arn:aws:logs:${var.aws_region}:${var.account_id}:log-group:/aws/batch/*"
        ]
      }
    ]
  })
}

resource "aws_iam_instance_profile" "batch_ec2_instance_profile" {
  name_prefix = "tbi-dems-batch_ec2_instance_profilr-${var.environment}"
  role        = aws_iam_role.batch_ec2_instance_role.name
}

# ============================================================================
# 4. BATCH JOB ROLE (Container task permissions)
# ============================================================================
resource "aws_iam_role" "batch_job_role" {
  name_prefix = var.batch_job_role_name
  description = "IAM role for Batch job containers"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      },
      {
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.batch_ec2_instance_role.arn
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = var.tags
}

# ============================================================================
# 5. JOB ROLE POLICIES
# ============================================================================

# S3 Policy (Read evidence, write delivery)
resource "aws_iam_role_policy" "batch_job_s3_policy" {
  name_prefix = "tbi-dems-batch-job-s3-${var.environment}"
  role        = aws_iam_role.batch_job_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3ReadEvidence"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::${var.amplify_bucket_name}",
          "arn:aws:s3:::${var.amplify_bucket_name}/*"
        ]
      },
      {
        Sid    = "S3WriteDelivery"
        Effect = "Allow"
        Action = [
              "s3:PutObject",
              "s3:CreateMultipartUpload",
              "s3:UploadPart",
              "s3:CompleteMultipartUpload",
              "s3:AbortMultipartUpload",
              "s3:ListMultipartUploadParts",
              "s3:ListBucket"
        ]
        Resource = [
          var.delivery_bucket_arn,
          "${var.delivery_bucket_arn}/downloads/temp/*"
        ]
      }
    ]
  })
}

# DynamoDB Policy (Update job status)
resource "aws_iam_role_policy" "batch_job_dynamodb_policy" {
  name_prefix = "tbi-dems-batch-job-dynamodb-${var.environment}"
  role        = aws_iam_role.batch_job_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DynamoDBJobTable"
        Effect = "Allow"
        Action = [
          "dynamodb:UpdateItem",
          "dynamodb:GetItem",
          "dynamodb:PutItem"
        ]
        Resource = [
          var.dynamodb_jobs_table_arn,
          "${var.dynamodb_jobs_table_arn}/index/*"
        ]
      }
    ]
  })
}

# KMS Policy (Decrypt S3 & DynamoDB)
resource "aws_iam_role_policy" "batch_job_kms_policy" {
  name_prefix = "tbi-dems-batch-job-kms-${var.environment}"
  role        = aws_iam_role.batch_job_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "KMSDecrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:Encrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = [
          var.s3_kms_key_arn,
          var.dynamodb_kms_key_arn
        ]
      }
    ]
  })
}

# CloudWatch Logs Policy
resource "aws_iam_role_policy" "batch_job_logs_policy" {
  name_prefix = "tbi-dems-batch-job-logs-${var.environment}"
  role        = aws_iam_role.batch_job_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:PutLogEvents"
        ]
        Resource = [
          "arn:aws:logs:${var.aws_region}:${var.account_id}:log-group:/aws/batch/*"
        ]
      }
    ]
  })
}

# ECR Policy (Pull images)
resource "aws_iam_role_policy" "batch_job_ecr_policy" {
  name_prefix = "tbi-dems-batch-job-ecr-${var.environment}"
  role        = aws_iam_role.batch_job_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECRPull"
        Effect = "Allow"
        Action = [
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:GetAuthorizationToken"
        ]
        # Resource = [
        #   var.ecr_repository_arn,
        #   "*"
        # ]

        Resource = [
        "arn:aws:ecr:${var.aws_region}:${var.account_id}:repository/${var.ecr_repository_name}"
       ]
      }
    ]
  })
}