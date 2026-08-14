variable "name" {
  description = "Full DynamoDB table name — prefixed in root main.tf as tbi_dems_{name}_{environment} e.g. tbi_dems_TbiCaseRepositories_test"
  type        = string
}


variable "environment" {
  description = "Environment name"
  type        = string
  
}

variable "billing_mode" {
  description = "Billing mode for the table — PAY_PER_REQUEST scales automatically with no capacity planning, PROVISIONED requires manual capacity configuration"
  type        = string
}

variable "hash_key" {
  description = "Primary partition key — spreads data across DynamoDB partitions, must be unique per item when no range key is defined"
  type = object({
    name = string # Attribute name e.g. case_number, user_name, pk
    type = string # S = String, N = Number, B = Binary
  })
}

variable "range_key" {
  description = "Primary sort key — optional, enables range queries and composite keys within a partition e.g. case_number within user_name partition"
  type = object({
    name = optional(string)
    type = optional(string)
  })
  default = {}
}

variable "global_secondary_indexes" {
  description = "List of GSIs — each adds an alternate query pattern on non-primary-key attributes e.g. query cases by access_email or case_number"
  type = list(object({
    name = string
    hash_key = object({
      name = string
      type = string
    })
    range_key = optional(object({
      name = string
      type = string
    }))
    projection_type    = string           # ALL, KEYS_ONLY, or INCLUDE
    non_key_attributes = optional(list(string)) # Only used when projection_type = INCLUDE
  }))
  default = []
}

variable "pitr_enabled" {
  description = "Point-in-time recovery toggle — passed from tfvars but PITR is always forced to true in the resource for evidence integrity compliance"
  type        = bool
}

variable "ttl" {
  description = "TTL configuration — when enabled DynamoDB auto-deletes items when the Unix timestamp in attribute_name expires, used on ExternalShares and ExternalUserOtp tables"
  type = object({
    enabled        = bool
    attribute_name = optional(string) # e.g. expiresAt
  })
  default = {
    enabled = false
  }
}

variable "stream_enabled" {
  description = "Enable DynamoDB Streams — when true captures item-level changes that trigger dbTriggerFunction and cleanUp Lambdas via event source mappings"
  type        = bool
}

variable "stream_view_type" {
  description = "What data the stream captures — NEW_AND_OLD_IMAGES captures both before and after state, required by dbTriggerFunction for metrics calculation"
  type        = string # NEW_IMAGE | OLD_IMAGE | NEW_AND_OLD_IMAGES | KEYS_ONLY
  default     = null
}

variable "dynamodb_kms_key_arn" {
  description = "Customer managed KMS key ARN for DynamoDB encryption — passed from module.kms_key.dynamodb_kms_key_arn in root main.tf, provides CloudTrail audit logs for all encrypt/decrypt operations"
  type        = string
}

variable "tags" {
  description = "AWS resource tags applied to the DynamoDB table — inherited from root tags variable"
  type        = map(string)
}