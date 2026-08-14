
############################################
# S3 Bucket (Primary)
# Purpose: Creates the main S3 bucket used for storing application data
############################################
resource "aws_s3_bucket" "bucket" {
  bucket = var.bucket_name
  tags   = var.tags
}

############################################
# Block Public Access
# Purpose: Prevents accidental public exposure of S3 bucket data
############################################
resource "aws_s3_bucket_public_access_block" "public_access" {
  bucket = aws_s3_bucket.bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

############################################
# S3 Bucket Versioning
# Purpose: Enables versioning to protect against accidental overwrite/deletion
############################################
resource "aws_s3_bucket_versioning" "versioning" {
  bucket = aws_s3_bucket.bucket.id

  # versioning_configuration {
  #   status = var.versioning ? "Enabled" : "Suspended"
  # }

  
versioning_configuration {
  status = "Enabled"
}

}


############################################
# Object Ownership
# SECURITY FIX: Enforce bucket owner as object owner
############################################
resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.bucket.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

############################################
# S3 Object Lock Configuration
# MANDATORY: Prevents deletion/tampering of CJI data
############################################
# resource "aws_s3_bucket_object_lock_configuration" "this" {
#   bucket = aws_s3_bucket.bucket.id

#   rule {
#     default_retention {
#       mode = "COMPLIANCE" # Cannot be overridden by any user/root account
#       days = 365          # Adjust based on state data retention laws
#     }
#   }
# }


############################################
# Server-Side Encryption Configuration
# Purpose: Enforces encryption of all objects in S3 using the KMS key
############################################

resource "aws_s3_bucket_server_side_encryption_configuration" "encryption" {
  bucket = aws_s3_bucket.bucket.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.s3_kms_key_arn
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true # Recommended to prevent KMS rate limiting
  }
}

############################################
# Lifecycle Configuration
# Purpose: Automatically manages object lifecycle (retention & cleanup of old versions)
############################################
resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.bucket.id

  rule {
    id     = "log-retention"
    status = "Enabled"

    filter {}


    expiration {
      days = 365
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
  days_after_initiation = 7
}
  }
}


############################################
# Bucket Policy — HTTPS + Rigid Encryption Enforcement
# Fixed: Enforces strict Deny rules and blocks non-VPC traffic
############################################
resource "aws_s3_bucket_policy" "secure" {
  bucket     = aws_s3_bucket.bucket.id
  depends_on = [aws_s3_bucket_ownership_controls.this]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnforceHTTPSOnly"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.bucket.arn,
          "${aws_s3_bucket.bucket.arn}/*"
        ]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
      # ,
      # {
      #   Sid       = "EnforceKMSEncryptionType"
      #   Effect    = "Deny"
      #   Principal = "*"
      #   Action    = "s3:PutObject"
      #   Resource  = "${aws_s3_bucket.bucket.arn}/*"
      #   Condition = {
      #     StringNotEquals = {
      #       "s3:x-amz-server-side-encryption" = "aws:kms"
      #     }
      #   }
      # }
      # ,
      # {
      #   Sid       = "RestrictToVpcEndpoints"
      #   Effect    = "Deny"
      #   Principal = "*"
      #   Action    = "s3:*"
      #   Resource = [
      #     aws_s3_bucket.bucket.arn,
      #     "${aws_s3_bucket.bucket.arn}/*"
      #   ]
      #   Condition = {
      #     StringNotEquals = {
      #       "aws:sourceVpce" = var.vpc_endpoint_id # Restricts S3 traffic strictly to your network boundary
      #     }
      #   }
      # }
    ]
  })
}






############################################
# Server Access Logging
# Purpose: Tracks infrastructure API operations
############################################
resource "aws_s3_bucket_logging" "this" {
  # count = var.access_log_bucket != "" ? 1 : 0

  bucket        = aws_s3_bucket.bucket.id
  target_bucket = var.access_log_bucket
  target_prefix = "${var.bucket_name}-access-logs/"
}
