

# ############################################
# # LOCAL ATTRIBUTE COLLECTION
# # Purpose: Dynamically collects all attributes used in table & GSIs into a single map
# ############################################
# locals {

#   # Base Attribute (Partition Key) Stores primary hash key definition
#   base_attrs = {
#     (var.hash_key.name) = var.hash_key.type
#   }

#   # Optional Range Key Attribute Adds sort key only if defined  
#   range_attr = (
#     try(var.range_key.name, null) != null &&
#     try(var.range_key.type, null) != null
#     ? { (var.range_key.name) = var.range_key.type }
#     : {}
#   )

#   # GSI Hash Keys  Purpose: Collects all GSI partition keys
#   gsi_hash_attrs = {
#     for g in var.global_secondary_indexes :
#     g.hash_key.name => g.hash_key.type
#   }

#   # GSI Range Keys (optional)  Collects all GSI sort keys if present
#   gsi_range_attrs = {
#     for g in var.global_secondary_indexes :
#     g.range_key.name => g.range_key.type
#     if try(g.range_key.name, null) != null &&
#        try(g.range_key.type, null) != null
#   }

#   # Merge All Attributes  Combines table + GSI attributes into a single map for dynamic creation
#   all_attrs = merge(
#     local.base_attrs,
#     local.range_attr,
#     local.gsi_hash_attrs,
#     local.gsi_range_attrs
#   )
# }






# ############################################
# # DynamoDB Table
# # Purpose: Creates a flexible, reusable DynamoDB table with optional GSIs, TTL, streams, and encryption
# ############################################
# resource "aws_dynamodb_table" "this" {
#   name         = var.name
#   billing_mode = var.billing_mode

#   # CRITICAL COMPLIANCE FIX: Protects the table from accidental deletion via Terraform
#   deletion_protection_enabled = true

#   # Primary Key Configuration  # Purpose: Defines partition key and optional sort key
#   hash_key  = var.hash_key.name
#   range_key = try(var.range_key.name, null)

  
#   # Attribute Definitions  ynamically creates attributes required by table and GSIs
#   dynamic "attribute" {
#     for_each = local.all_attrs
#     content {
#       name = attribute.key
#       type = attribute.value
#     }
#   }

#   # Global Secondary Indexes (GSI)
#   # Purpose: Adds alternate query patterns for efficient access
#   dynamic "global_secondary_index" {
#     for_each = var.global_secondary_indexes
#     content {
#       name            = global_secondary_index.value.name
#       hash_key        = global_secondary_index.value.hash_key.name
#       range_key       = try(global_secondary_index.value.range_key.name, null)
#       projection_type = global_secondary_index.value.projection_type

#       non_key_attributes = (
#         global_secondary_index.value.projection_type == "INCLUDE" &&
#         try(length(global_secondary_index.value.non_key_attributes), 0) > 0
#       ) ? global_secondary_index.value.non_key_attributes : null
#     }
#   }

#   # Point-in-Time Recovery (PITR) Enables continuous backups for data recovery
#   point_in_time_recovery {
#     enabled = true
#   }

#   # TTL (Time-to-Live) Automatically deletes expired items to save cost
#   dynamic "ttl" {
#     for_each = var.ttl.enabled ? [1] : []
#     content {
#       attribute_name = var.ttl.attribute_name
#       enabled        = true
#     }
#   }

#   # Streams nables change data capture for event-driven processing
#   stream_enabled   = var.stream_enabled
#   stream_view_type = var.stream_enabled ? var.stream_view_type : null

#   # Server-side Encryption using KMS
#   server_side_encryption {
#     enabled     = true
#     kms_key_arn = var.dynamodb_kms_key_arn
#   }

#   tags = var.tags
# }




# data "aws_caller_identity" "current" {}

# ############################################
# # DYNAMODB RESOURCE POLICY
# # Denies access from external accounts
# ############################################
# resource "aws_dynamodb_resource_policy" "this" {
#   resource_arn = aws_dynamodb_table.this.arn

#   policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       # Your original cross-account protection rule
#       {
#         Sid       = "DenyCrossAccountAccess"
#         Effect    = "Deny"
#         Principal = "*"
#         Action    = ["dynamodb:*"] # Broadened to protect control plane too
#         Resource  = aws_dynamodb_table.this.arn
#         Condition = {
#           StringNotEquals = {
#             "aws:PrincipalAccount" = data.aws_caller_identity.current.account_id
#           }
#         }
#       },
#       # NEW COMPLIANCE RULE: Enforce TLS 1.2+ and Secure Transport
#       {
#         Sid       = "EnforceSecureTLS"
#         Effect    = "Deny"
#         Principal = "*"
#         Action    = ["dynamodb:*"]
#         Resource  = aws_dynamodb_table.this.arn
#         Condition = {
#           Bool = {
#             "aws:SecureTransport" = "false" # Blocks unencrypted HTTP traffic
#           }
#           NumericLessThan = {
#             "aws:TLSVersion" = "1.2" # Blocks TLS 1.0 and 1.1
#           }
#         }
#       }
#     ]
#   })
# }




# ============================================================================
# COMPLETE: DynamoDB Module with GSI
# Location: modules/dynamodb/main.tf
# Purpose: Create DynamoDB tables with optional GSIs (jobs table auto-gets GSI)
# ============================================================================



# ============================================================================
# LOCAL ATTRIBUTE COLLECTION
# Purpose: Dynamically collects all attributes used in table & GSIs into a single map
# ============================================================================
locals {

  # Base Attribute (Partition Key) - Stores primary hash key definition
  base_attrs = {
    (var.hash_key.name) = var.hash_key.type
  }

  # Optional Range Key Attribute - Adds sort key only if defined  
  range_attr = (
    try(var.range_key.name, null) != null &&
    try(var.range_key.type, null) != null
    ? { (var.range_key.name) = var.range_key.type }
    : {}
  )

  # ========================================================================
  # ✨ NEW: Auto-detect if this is the jobs table
  # ========================================================================
  is_jobs_table = try(
    contains([
      "tbi_dems_job_table_${var.environment}"
      # ,
      # "tbi_dems_job_table_dev",
      # "tbi_dems_job_table_staging",
      # "tbi_dems_job_table_prod",
      # "job_table"
    ], var.name),
    false
  )

  # ========================================================================
  # ✨ NEW: GSI attributes (only for jobs table)
  # ========================================================================
  gsi_attrs = local.is_jobs_table ? {
    requested_by = "S"  # User ID who requested download
    created_at   = "S"  # Timestamp for sorting
  } : {}

  # GSI Hash Keys
  gsi_hash_attrs = {
    for g in var.global_secondary_indexes :
    g.hash_key.name => g.hash_key.type
  }

  # GSI Range Keys (optional)
  gsi_range_attrs = {
    for g in var.global_secondary_indexes :
    g.range_key.name => g.range_key.type
    if try(g.range_key.name, null) != null &&
       try(g.range_key.type, null) != null
  }

  # Merge All Attributes - Combines table + GSI attributes into a single map for dynamic creation
  all_attrs = merge(
    local.base_attrs,
    local.range_attr,
    local.gsi_attrs,        # ✨ NEW: Add GSI attrs for jobs table
    local.gsi_hash_attrs,
    local.gsi_range_attrs
  )
}

# ============================================================================
# DYNAMODB TABLE
# Purpose: Creates a flexible, reusable DynamoDB table with optional GSIs, TTL, streams, and encryption
# ============================================================================
resource "aws_dynamodb_table" "this" {
  name         = var.name
  billing_mode = var.billing_mode

  # CRITICAL COMPLIANCE FIX: Protects the table from accidental deletion via Terraform
  deletion_protection_enabled = true

  # Primary Key Configuration
  # Purpose: Defines partition key and optional sort key
  hash_key  = var.hash_key.name
  range_key = try(var.range_key.name, null)

  
  # Attribute Definitions
  # Purpose: Dynamically creates attributes required by table and GSIs
  dynamic "attribute" {
    for_each = local.all_attrs
    content {
      name = attribute.key
      type = attribute.value
    }
  }

  # ========================================================================
  # ✨ NEW: Global Secondary Index for Jobs Table
  # ========================================================================
  dynamic "global_secondary_index" {
    for_each = local.is_jobs_table ? [1] : []
    content {
      name            = "requested_by-index"
      hash_key        = "requested_by"
      range_key       = "created_at"
      projection_type = "ALL"
      
      # DynamoDB on-demand billing for GSI (auto-scales)
      # If you use PROVISIONED billing mode, add:
      # read_capacity_units  = 5
      # write_capacity_units = 5
    }
  }

  # Existing GSIs (from var.global_secondary_indexes)
  dynamic "global_secondary_index" {
    for_each = var.global_secondary_indexes
    content {
      name            = global_secondary_index.value.name
      hash_key        = global_secondary_index.value.hash_key.name
      range_key       = try(global_secondary_index.value.range_key.name, null)
      projection_type = global_secondary_index.value.projection_type

      non_key_attributes = (
        global_secondary_index.value.projection_type == "INCLUDE" &&
        try(length(global_secondary_index.value.non_key_attributes), 0) > 0
      ) ? global_secondary_index.value.non_key_attributes : null

      # Provisioned throughput (if PROVISIONED billing mode)
      # dynamic "provisioned_throughput" {
      #   for_each = var.billing_mode == "PROVISIONED" ? [1] : []
      #   content {
      #     read_capacity_units  = try(global_secondary_index.value.read_capacity, 5)
      #     write_capacity_units = try(global_secondary_index.value.write_capacity, 5)
      #   }
      # }
    }
  }

  # # Provisioned Throughput (if not on-demand)
  # dynamic "provisioned_throughput" {
  #   for_each = var.billing_mode == "PROVISIONED" ? [1] : []
  #   content {
  #     read_capacity_units  = try(var.read_capacity, 5)
  #     write_capacity_units = try(var.write_capacity, 5)
  #   }
  # }

  # Point-in-Time Recovery (PITR)
  # Purpose: Enables continuous backups for data recovery
  point_in_time_recovery {
    enabled = true
  }

  # TTL (Time-to-Live)
  # Purpose: Automatically deletes expired items to save cost
  dynamic "ttl" {
    for_each = var.ttl.enabled ? [1] : []
    content {
      attribute_name = var.ttl.attribute_name
      enabled        = true
    }
  }

  # Streams
  # Purpose: Enables change data capture for event-driven processing
  stream_enabled   = var.stream_enabled
  stream_view_type = var.stream_enabled ? var.stream_view_type : null

  # Server-side Encryption using KMS
  server_side_encryption {
    enabled     = true
    kms_key_arn = var.dynamodb_kms_key_arn
  }

  tags = var.tags
  # tags = merge(
  #   var.tags,
  #   {
  #     Name           = var.name
  #     HasGSI         = local.is_jobs_table ? "true" : "false"
  #     GSIName        = local.is_jobs_table ? "requested_by-index" : "none"
  #     Environment    = try(split("-", var.name)[length(split("-", var.name)) - 1], "unknown")
  #   }
  # )

  lifecycle {
    # Allow stream view type to change without replacement
    ignore_changes = [stream_view_type]
  }
}

# ============================================================================
# DATA SOURCE: Get Current AWS Account
# Purpose: For resource policy conditions
# ============================================================================
data "aws_caller_identity" "current" {}

# ============================================================================
# DYNAMODB RESOURCE POLICY
# Purpose: Denies access from external accounts and enforces secure transport
# ============================================================================
resource "aws_dynamodb_resource_policy" "this" {
  resource_arn = aws_dynamodb_table.this.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Rule 1: Your original cross-account protection rule
      {
        Sid       = "DenyCrossAccountAccess"
        Effect    = "Deny"
        Principal = "*"
        Action    = ["dynamodb:*"]  # Broadened to protect control plane too
        Resource  = aws_dynamodb_table.this.arn
        Condition = {
          StringNotEquals = {
            "aws:PrincipalAccount" = data.aws_caller_identity.current.account_id
          }
        }
      },
      # Rule 2: Enforce TLS 1.2+ and Secure Transport
      {
        Sid       = "EnforceSecureTLS"
        Effect    = "Deny"
        Principal = "*"
        Action    = ["dynamodb:*"]
        Resource  = aws_dynamodb_table.this.arn
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"  # Blocks unencrypted HTTP traffic
          }
          NumericLessThan = {
            "aws:TLSVersion" = "1.2"  # Blocks TLS 1.0 and 1.1
          }
        }
      }
    ]
  })
}


# ============================================================================
# NOTES ON GSI
# ============================================================================
#
# How the GSI works:
# ===================
# 1. Jobs table is auto-detected by name (contains "job_table")
# 2. requested_by-index is automatically added to that table ONLY
# 3. Other tables remain completely unchanged
#
# GSI Details:
# ============
# Index Name:     requested_by-index
# Hash Key:       requested_by (user ID/email from Cognito)
# Range Key:      created_at (timestamp, enables sorting)
# Projection:     ALL (all attributes included)
#
# Use Case:
# =========
# Lambda "list-downloads" mode:
#   aws dynamodb query \
#     --table-name tbi_dems_job_table_dev \
#     --index-name requested_by-index \
#     --key-condition-expression 'requested_by = :uid' \
#     --expression-attribute-values '{":uid":{"S":"user@example.com"}}' \
#     --scan-index-forward false \  # Most recent first
#     --limit 50
#
# Lambda IAM Must Include:
# =========================
# dynamodb:Query on: table/tbi_dems_job_table_${env}/index/*
#
# DynamoDB Pricing Impact:
# ========================
# With PAY_PER_REQUEST billing: Reads on GSI cost same as table reads
# With PROVISIONED billing: GSI can have separate throughput

