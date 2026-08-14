############################################
# Amplify Bucket Public Access Block
############################################
resource "aws_s3_bucket_public_access_block" "amplify_public_access" {
  bucket = var.amplify_bucket_name

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

############################################
# Amplify Bucket Versioning
############################################
resource "aws_s3_bucket_versioning" "amplify_versioning" {
  bucket = var.amplify_bucket_name

  versioning_configuration {
    status = "Enabled"
  }
}

############################################
# Amplify Bucket Ownership Controls
############################################
resource "aws_s3_bucket_ownership_controls" "amplify_ownership" {
  bucket = var.amplify_bucket_name

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

############################################
# Amplify Bucket Encryption
############################################
resource "aws_s3_bucket_server_side_encryption_configuration" "amplify_encryption" {
  bucket = var.amplify_bucket_name

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = module.kms_key.s3_kms_key_arn
      sse_algorithm     = "aws:kms"
    }

    bucket_key_enabled = true
  }
}

############################################
# Amplify Bucket Lifecycle
############################################
resource "aws_s3_bucket_lifecycle_configuration" "amplify_lifecycle" {
  bucket = var.amplify_bucket_name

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
# Amplify Bucket Policy
############################################
resource "aws_s3_bucket_policy" "amplify_secure" {
  bucket     = var.amplify_bucket_name
  depends_on = [aws_s3_bucket_ownership_controls.amplify_ownership]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnforceHTTPSOnly"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          var.amplify_bucket_name_arn,
          "${var.amplify_bucket_name_arn}/*"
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
      #   Resource  = "${var.amplify_bucket_name_arn}/*"
      #   Condition = {
      #     StringNotEquals = {
      #       "s3:x-amz-server-side-encryption" = "aws:kms"
      #     }
      #   }
      # }
    ]
  })
}