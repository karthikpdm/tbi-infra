############################################
# ATHENA DYNAMODB CONNECTOR — SAR STACK
# Deploys the AWS Serverless Application Repository app that creates a Lambda-based Athena connector
# WHY: Athena cannot query DynamoDB natively — this connector bridges them via federated queries allowing QuickSight to visualize DynamoDB data through Athena without ETL pipelines
############################################


resource "aws_serverlessapplicationrepository_cloudformation_stack" "athena_connector" {
  name = "${var.company}-${var.project}-athena-connector-${var.environment}"

  # Public SAR application published by AWS
  # Deploys the official Athena DynamoDB federated connector with Glue connection support for schema discovery
  application_id = "arn:aws:serverlessrepo:us-east-1:292517598671:applications/AthenaDynamoDBConnectorWithGlueConnection"

  capabilities = [
    "CAPABILITY_IAM",
    "CAPABILITY_AUTO_EXPAND",
    "CAPABILITY_RESOURCE_POLICY"
  ]

  parameters = {
    LambdaFunctionName = "${var.company}-${var.project}-athena-connector-${var.environment}"
    GlueConnection     = var.glue_connection_name
    SpillBucket        = var.athena_spill_bucket
  }

  lifecycle {
    ignore_changes = [
      semantic_version,
      parameters
    ]
  }

  tags        = var.tags
}

###########################################
# CONNECTOR LAMBDA DATA SOURCE
# Fetches the Lambda function that was created by the SAR CloudFormation stack above
# WHY: The connector Lambda ARN is needed to register it as the handler in the Athena data catalog depends_on ensures the stack is fully deployed first
############################################
data "aws_lambda_function" "connector" {
  function_name = "${var.company}-${var.project}-athena-connector-${var.environment}"
  depends_on = [aws_serverlessapplicationrepository_cloudformation_stack.athena_connector]
}



############################################
# ATHENA FEDERATED DATA CATALOG
# Registers the DynamoDB connector Lambda as a custom data catalog in Athena
# WHY: Athena needs to know which Lambda handles queries for this data source — the catalog is the bridge between Athena SQL and DynamoDB
############################################
resource "aws_athena_data_catalog" "federated" {
  name        = "${var.athena_data_catalog_name}"
  description = "Federated DynamoDB Athena data catalog"
  type        = "LAMBDA"
  parameters = {
    function = data.aws_lambda_function.connector.arn
  }

  depends_on = [
    aws_serverlessapplicationrepository_cloudformation_stack.athena_connector
  ]
}


############################################
# ATHENA WORKGROUP
# Groups Athena queries for cost control, access management, and result configuration
# WHY: Workgroups enforce consistent query settings across all users — prevents unencrypted results and uncontrolled query costs
############################################
resource "aws_athena_workgroup" "main" {
  name          = "${var.athena_workgroup_name}"
  force_destroy = true

  configuration {
    enforce_workgroup_configuration = true

    result_configuration {
      output_location = "s3://${var.athena_workgroup_results_bucket}/${var.athena_workgroup_results_prefix}/"

      
      #   encryption_configuration {
      #   encryption_option = "SSE_S3"
      # }

      encryption_configuration {
        encryption_option = "SSE_KMS"
        kms_key_arn       = var.athena_kms_key_arn   # ← correct attribute name
      }

    }
  }

  tags = var.tags
}
