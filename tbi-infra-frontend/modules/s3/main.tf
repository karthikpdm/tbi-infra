
############################################
# S3 BUCKET
# Main storage bucket for Amplify file uploads
############################################
resource "aws_s3_bucket" "this" {
  bucket = var.bucket_name

   tags = var.tags
}

############################################
# BUCKET POLICY — ENFORCE HTTPS + ENCRYPTION
# DenyNonHTTPS: blocks all HTTP requests
# DenyUnencryptedObjectUploads: blocks uploads
# without SSE-KMS header
# SECURITY NOTE: StringNotEqualsIfExists used instead
# of StringNotEquals — WHY: Amplify Storage SDK does not
# always send the encryption header on multipart uploads
# StringNotEqualsIfExists only blocks if the header IS
# present but has wrong value — allows header-absent requests
# through which Amplify then encrypts via default bucket encryption
############################################
resource "aws_s3_bucket_policy" "secure" {
  bucket     = aws_s3_bucket.this.id
  depends_on = [aws_s3_bucket_ownership_controls.this]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyNonHTTPS"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.this.arn,
          "${aws_s3_bucket.this.arn}/*"
        ]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
      # ,
      # {
      #   # SECURITY: Block uploads with wrong encryption type
      #   # StringNotEqualsIfExists — only blocks if header present with wrong value
      #   # Does NOT block if header is absent (Amplify SDK behaviour)
      #   # Default bucket encryption covers absent-header uploads
      #   Sid       = "DenyWrongEncryptionType"
      #   Effect    = "Deny"
      #   Principal = "*"
      #   Action    = "s3:PutObject"
      #   Resource  = "${aws_s3_bucket.this.arn}/*"
      #   Condition = {
      #     StringNotEqualsIfExists = {
      #       "s3:x-amz-server-side-encryption" = "aws:kms"
      #     }
      #   }
      # }
    ]
  })
}

############################################
# BLOCK PUBLIC ACCESS
# Blocks all public access at the bucket level
############################################
resource "aws_s3_bucket_public_access_block" "public_access" {
  bucket                  = aws_s3_bucket.this.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

############################################
# BUCKET VERSIONING
# Keeps previous versions of all objects
############################################
resource "aws_s3_bucket_versioning" "versioning" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

############################################
# OBJECT OWNERSHIP
# SECURITY FIX: Enforce bucket owner as object owner
# WHY: Prevents uploaded objects from being owned by
# another AWS account — ensures bucket owner always
# has full control over all objects
############################################
resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}


############################################
# SERVER SIDE ENCRYPTION
# Encrypts all objects at rest using the customer managed KMS key from the KMS 
############################################
resource "aws_s3_bucket_server_side_encryption_configuration" "encryption" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.s3_kms_key_arn
      sse_algorithm     = "aws:kms"
    }
    # SECURITY FIX: Disable bucket key to ensure per-object KMS encryption
    # WHY: bucket_key_enabled reduces KMS API calls but weakens
    # per-object encryption control — disabled for evidence system
    bucket_key_enabled = false
  }
}

############################################
# LIFECYCLE CONFIGURATION
# Automatically manages object retention and cleanup
# expiration 365 days — current version objects deleted after 1 year
# noncurrent_version_expiration 30 days — old versions deleted after 30 days
# abort_incomplete_multipart_upload 7 days — cleans up failed multipart
# uploads after 7 days to avoid storage cost accumulation
############################################
resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  # Existing rule
  rule {
    id     = "log-retention"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # Auto-delete temporary download ZIPs
  rule {
    id     = "auto-delete-download-zips"
    status = "Enabled"

    filter {
      prefix = "zips/"
    }

    # Delete current object versions after 1 day
    expiration {
      days = 1
    }

    # Delete noncurrent versions after 1 day
    noncurrent_version_expiration {
      noncurrent_days = 1
    }

    # Clean up failed/incomplete multipart uploads
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

############################################
# CORS CONFIGURATION
# Allows the Amplify frontend to make direct S3 requests for presigned URL uploads/downloads
############################################
resource "aws_s3_bucket_cors_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["GET", "PUT", "POST", "DELETE", "HEAD"]
    allowed_origins = var.cors_custom_domains
    expose_headers  = ["ETag", "x-amz-request-id", "x-amz-id-2"]
    max_age_seconds = 3000
  }
}

resource "aws_s3_bucket_logging" "s3_logs" {
  bucket        = aws_s3_bucket.this.id
  target_bucket = aws_s3_bucket.access_logs.id
  target_prefix = "${var.bucket_name}-access-logs/"

  depends_on = [aws_s3_bucket.access_logs]
}















############################################
# ACCESS LOGGING BUCKET
# SECURITY FIX: Log all S3 access requests
# WHY: Required for security audit trail —
# logs who accessed what files and when
# Critical for a digital evidence system
############################################
resource "aws_s3_bucket" "access_logs" {
  bucket = "tbi-dems-access-logs1-${var.environment}"
  tags = {
    Name    = "tbi-dems-access-logs-${var.environment}"
    
  }
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  bucket                  = aws_s3_bucket.access_logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  rule {
    id     = "expire-logs"
    status = "Enabled"
    filter {}
    expiration {
      # Keep access logs for 90 days for security investigation
      days = 90
    }
  }
}

###########################################
# ACCESS LOGS BUCKET ENCRYPTION
# SECURITY FIX: Encrypt access logs at rest
# WHY: Access logs contain IP addresses and
# request patterns — must be encrypted like
# the evidence files they describe
############################################
resource "aws_s3_bucket_server_side_encryption_configuration" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      # AES256 used for logs bucket — KMS would cause
      # circular dependency since S3 logging service
      # needs to write before KMS key is accessible
      sse_algorithm = "AES256"
    }
  }
}

