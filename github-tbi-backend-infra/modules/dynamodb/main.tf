

############################################
# LOCAL ATTRIBUTE COLLECTION
# Purpose: Dynamically collects all attributes used in table & GSIs into a single map
############################################
locals {

  # Base Attribute (Partition Key) Stores primary hash key definition
  base_attrs = {
    (var.hash_key.name) = var.hash_key.type
  }

  # Optional Range Key Attribute Adds sort key only if defined  
  range_attr = (
    try(var.range_key.name, null) != null &&
    try(var.range_key.type, null) != null
    ? { (var.range_key.name) = var.range_key.type }
    : {}
  )

  # GSI Hash Keys  Purpose: Collects all GSI partition keys
  gsi_hash_attrs = {
    for g in var.global_secondary_indexes :
    g.hash_key.name => g.hash_key.type
  }

  # GSI Range Keys (optional)  Collects all GSI sort keys if present
  gsi_range_attrs = {
    for g in var.global_secondary_indexes :
    g.range_key.name => g.range_key.type
    if try(g.range_key.name, null) != null &&
       try(g.range_key.type, null) != null
  }

  # Merge All Attributes  Combines table + GSI attributes into a single map for dynamic creation
  all_attrs = merge(
    local.base_attrs,
    local.range_attr,
    local.gsi_hash_attrs,
    local.gsi_range_attrs
  )
}






############################################
# DynamoDB Table
# Purpose: Creates a flexible, reusable DynamoDB table with optional GSIs, TTL, streams, and encryption
############################################
resource "aws_dynamodb_table" "this" {
  name         = var.name
  billing_mode = var.billing_mode

  
  # Primary Key Configuration  # Purpose: Defines partition key and optional sort key
  hash_key  = var.hash_key.name
  range_key = try(var.range_key.name, null)

  
  # Attribute Definitions  ynamically creates attributes required by table and GSIs
  dynamic "attribute" {
    for_each = local.all_attrs
    content {
      name = attribute.key
      type = attribute.value
    }
  }

  # Global Secondary Indexes (GSI)
  # Purpose: Adds alternate query patterns for efficient access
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
    }
  }

  # Point-in-Time Recovery (PITR) Enables continuous backups for data recovery
  point_in_time_recovery {
    enabled = true
  }

  # TTL (Time-to-Live) Automatically deletes expired items to save cost
  dynamic "ttl" {
    for_each = var.ttl.enabled ? [1] : []
    content {
      attribute_name = var.ttl.attribute_name
      enabled        = true
    }
  }

  # Streams nables change data capture for event-driven processing
  stream_enabled   = var.stream_enabled
  stream_view_type = var.stream_enabled ? var.stream_view_type : null

  # Server-side Encryption using KMS
  server_side_encryption {
    enabled     = true
    kms_key_arn = var.dynamodb_kms_key_arn
  }

  tags = var.tags
}

