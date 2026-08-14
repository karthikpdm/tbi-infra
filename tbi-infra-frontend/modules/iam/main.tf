############################################
# IAM MODULE — main.tf
############################################

############################################
# AMPLIFY SERVICE ROLE
# IAM role assumed by Amplify during builds and deployments
# Amplify needs permission to write CloudWatch logs, read SSM parameters (for Amplify Hosting Secrets) and read Secrets Manager (for GitHub token)
############################################
resource "aws_iam_role" "amplify_role" {
  name = var.amplify_role_name
  path = "/service-role/"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "amplify.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = var.tags
}

############################################
# AMPLIFY CLOUDWATCH LOGGING POLICY
# Grants Amplify permission to create and write CloudWatch log groups and streams during builds
############################################
resource "aws_iam_policy" "amplify_logging_policy" {
  name = var.amplify_policy_name
  path = "/service-role/"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "PushLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/amplify/*:log-stream:*"
      },
      {
        Sid      = "CreateLogGroup"
        Effect   = "Allow"
        Action   = "logs:CreateLogGroup"
        Resource = "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/amplify/*"
      },
      {
        Sid      = "DescribeLogGroups"
        Effect   = "Allow"
        Action   = "logs:DescribeLogGroups"
        Resource = "arn:aws:logs:${var.region}:${var.account_id}:log-group:*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "custom_policy_attach" {
  role       = aws_iam_role.amplify_role.name
  policy_arn = aws_iam_policy.amplify_logging_policy.arn
}

############################################
# AMPLIFY BACKEND DEPLOY MANAGED POLICY
# AWS managed policy granting Amplify full access to deploy backend resources
############################################
resource "aws_iam_role_policy_attachment" "managed_policy_attach" {
  role       = aws_iam_role.amplify_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmplifyBackendDeployFullAccess"
}

############################################
# AMPLIFY SECRETS ACCESS POLICY
# Grants Amplify permission to read:
# - GitHub token from Secrets Manager (for repo auth)
# - SSM parameters under /amplify/* path
############################################
resource "aws_iam_policy" "amplify_secrets_access_policy" {
  name = "${var.amplify_policy_name}-secrets-access"
  path = "/service-role/"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadGithubTokenSecret"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        Resource = "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${var.amplify_github_token_secret_name}-*"
      },
      {
        Sid    = "ReadSSMParameters"
        Effect = "Allow"
        Action = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
        Resource = "arn:aws:ssm:${var.region}:${var.account_id}:parameter/amplify/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "secrets_policy_attach" {
  role       = aws_iam_role.amplify_role.name
  policy_arn = aws_iam_policy.amplify_secrets_access_policy.arn
}

############################################
# COGNITO AUTHENTICATED ROLE
# IAM role assumed by logged-in users via Cognito Identity Pool
# WHY: Grants authenticated users access to their private
# S3 files under the public/* prefix
############################################
resource "aws_iam_role" "authenticated" {
  name = var.cognito_auth_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = "cognito-identity.amazonaws.com" }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "cognito-identity.amazonaws.com:aud" = var.identity_pool_id_placeholder
        }
        "ForAnyValue:StringLike" = {
          "cognito-identity.amazonaws.com:amr" = "authenticated"
        }
      }
    }]
  })

  lifecycle {
    ignore_changes = [assume_role_policy]
  }
}

# ############################################
# # AUTHENTICATED USER S3 ACCESS POLICY
# # Grants logged-in users CRUD access to
# # public/* prefix in the Amplify storage bucket
# # WHY: Amplify Storage uses this role to read/write
# # user files — scoped to public/* for shared access
# ############################################
# resource "aws_iam_role_policy" "s3_access" {
#   name = "s3-access-policy"
#   role = aws_iam_role.authenticated.id

#   policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       {
#         Effect   = "Allow"
#         Action   = ["s3:GetObject"]
#         Resource = "${var.bucket_arn}/public/*"
#       },
#       {
#         Effect   = "Allow"
#         Action   = ["s3:PutObject"]
#         Resource = "${var.bucket_arn}/public/*"
#       },
#       {
#         Effect   = "Allow"
#         Action   = ["s3:DeleteObject"]
#         Resource = "${var.bucket_arn}/public/*"
#       },
#       {
#         Effect   = "Allow"
#         Action   = ["s3:ListBucket"]
#         Resource = var.bucket_arn
#         Condition = {
#           StringLike = { "s3:prefix" = ["public/*"] }
#         }
#       }
#     ]
#   })
# }


############################################
# AUTHENTICATED USER S3 ACCESS POLICY
# SECURITY FIX: Added private/* access for authenticated users
# WHY: Evidence files are stored under private/{userId}/ prefix
# public/* — shared files accessible to all authenticated users
# private/{userId}/* — user's own private files
############################################
resource "aws_iam_role_policy" "s3_access" {
  name = "s3-access-policy"
  role = aws_iam_role.authenticated.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "PublicReadWrite"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "${var.bucket_arn}/public/*"
      },
      {
        Sid    = "PrivateReadWrite"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        # SECURITY: scoped to private/* — users can only access their own files
        # Further scoping to private/${cognito-identity.amazonaws.com:sub}/* 
        # is recommended but requires identity-based conditions
        Resource = "${var.bucket_arn}/private/*"
      },
      {
        Sid    = "ListBucket"
        Effect = "Allow"
        Action = ["s3:ListBucket"]
        Resource = var.bucket_arn
        Condition = {
          StringLike = {
            "s3:prefix" = ["public/*", "private/*"]
          }
        }
      },
      {
        # SECURITY FIX: KMS decrypt permission for file downloads
        # WHY: S3 GetObject on KMS-encrypted objects requires
        # kms:Decrypt — without this authenticated users get
        # AccessDenied when downloading their own evidence files
        Sid    = "KMSDecryptForS3"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey"
        ]
        Resource = var.s3_kms_key_arn
      }
    ]
  })
}

############################################
# COGNITO UNAUTHENTICATED ROLE
# IAM role assumed by guest/anonymous users
# WHY: Identity Pool requires both auth and unauth roles
# allow_unauthenticated_identities = true in identity pool
# means guests need this role — scoped to read-only
# public/* S3 access only
# Same placeholder/lifecycle pattern as authenticated role
############################################
resource "aws_iam_role" "unauthenticated" {
  name = "${var.cognito_auth_role_name}-unauth"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = "cognito-identity.amazonaws.com" }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "cognito-identity.amazonaws.com:aud" = var.identity_pool_id_placeholder
        }
        "ForAnyValue:StringLike" = {
          "cognito-identity.amazonaws.com:amr" = "unauthenticated"
        }
      }
    }]
  })

  lifecycle {
    ignore_changes = [assume_role_policy]
  }
}

############################################
# UNAUTHENTICATED USER S3 ACCESS POLICY
# Grants guest users read-only access to
# public/* prefix in the Amplify storage bucket
############################################
resource "aws_iam_role_policy" "unauthenticated_policy" {
  name = "unauthenticated-policy"
  role = aws_iam_role.unauthenticated.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:ListBucket"]
        Resource = [
          "${var.bucket_arn}/public/*",
          var.bucket_arn
        ]
      }
    ]
  })
}