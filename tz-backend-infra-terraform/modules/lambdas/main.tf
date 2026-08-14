# Log group first (so retention is applied before first writes)

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}




############################################
# CLOUDWATCH LOG GROUP
# Pre-creates the log group before the Lambda exists so retention and KMS encryption are applied from the first invocation
# WHY: If Lambda creates the log group itself it uses AWS defaults — no retention, no encryption
############################################
resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = var.log_retention_days
  kms_key_id = var.cloudwatch_kms_key_arn
  tags              = var.tags
}





##################################################
# Determine base path (file or directory)
##################################################
locals {
  base_path = endswith(var.package_filename, ".py") ? dirname(var.package_filename) : var.package_filename

  ##################################################
  # Only include Python files for hashing ✅
  ##################################################
  lambda_files = fileset(local.base_path, "**/*.py")

  ##################################################
  # Stable hash based on actual file content ✅
  ##################################################
  lambda_hash = base64sha256(join("", [
    for f in local.lambda_files :
    filesha256("${local.base_path}/${f}")
  ]))
}

##################################################
# ARCHIVE FILE — AUTO ZIP
# Automatically zips the Lambda source directory on every Terraform run
# output_path places the zip next to the source
##################################################
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = local.base_path
  output_path = "${local.base_path}/${var.function_name}.zip"
}



##################################################
# Dead Letter Queue (DLQ)
# Purpose: Captures failed Lambda events for retry/debugging
##################################################
# resource "aws_sqs_queue" "dlq" {
#   name = "${var.function_name}-dlq"

#   kms_master_key_id = "alias/aws/sqs"
# }

##################################################
# Code Signing Config (Optional enforcement)
# Purpose: Ensures only trusted/signed code can be deployed to Lambda
##################################################
# resource "aws_lambda_code_signing_config" "this" {
#   allowed_publishers {
#     signing_profile_version_arns = var.code_signing_arn_list
#   }

#   policies {
#     untrusted_artifact_on_deployment = "Enforce"
#   }
# }


# resource "aws_sqs_queue" "shared_dlq" {
#   name = "tbi-dems-lambda-dlq-${var.environment}"
# }
##################################################
# CONFIGURATION FINGERPRINT TRACKER
# Creates a combined signature of every config variable.
# If ANY variable changes, this resource registers an update.
##################################################
resource "terraform_data" "config_trigger" {
  input = md5(jsonencode({
    description        = var.description
    runtime            = var.runtime
    handler            = var.handler
    memory_size        = var.memory_size
    timeout            = var.timeout
    architectures      = var.architectures
    layer_arns         = var.layer_arns
    env_vars           = var.env_vars
    kms_key_arn        = var.cloudwatch_kms_key_arn
    concurrency_limit  = var.lambda_concurrency_limit
    private_subnet_ids = var.private_subnet_ids
    lambda_sg_ids      = var.lambda_sg_ids
    enable_xray        = var.enable_xray
    tags               = var.tags
  }))
}


##################################################
# LAMBDA FUNCTION
# Creates the Lambda function with VPC placement,
# KMS encryption, concurrency limit, and X-Ray tracing
##################################################
resource "aws_lambda_function" "this" {
  function_name = var.function_name
  description   = var.description
  role          = var.role_arn

  runtime       = var.runtime
  handler       = var.handler
  memory_size   = var.memory_size
  timeout       = var.timeout
  architectures = var.architectures
  layers        = var.layer_arns

  # ZIP file used for deployment 
  filename = data.archive_file.lambda_zip.output_path
  
  # SCENARIO 1: Kept stable so ONLY the Lambda with code changes gets code updates

  # FIX: Use stable content-based hash
  source_code_hash = local.lambda_hash
  # source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  # Environment variables
  environment {
    variables = var.env_vars
  }

  kms_key_arn = var.cloudwatch_kms_key_arn


  
  # Dead Letter Queue
  dead_letter_config {
  target_arn = var.dlq_arn
  }

  # Concurrency Limit : Purpose: Prevents runaway cost / throttling issues
  reserved_concurrent_executions = var.lambda_concurrency_limit
  # reserved_concurrent_executions = -1

  # VPC Configuration Purpose: Runs Lambda inside private network (security best practice)
  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = var.lambda_sg_ids
  }


  # Code Signing
  # code_signing_config_arn = aws_lambda_code_signing_config.this.arn

  # X-Ray tracing
  tracing_config {
    mode = var.enable_xray ? "Active" : "PassThrough"
  }


  ##################################################
  # SCENARIO 2: CONFIGURATION CHANGES ✅
  # Triggers an in-place update if ANY variable configuration changes
  ##################################################
  lifecycle {
    replace_triggered_by = [
      terraform_data.config_trigger
    ]
  }

  depends_on = [aws_cloudwatch_log_group.this]

  tags = var.tags

  

}





 