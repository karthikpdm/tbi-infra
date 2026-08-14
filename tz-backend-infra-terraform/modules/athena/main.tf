resource "aws_serverlessapplicationrepository_cloudformation_stack" "athena_connector" {
  name = "${var.company}-${var.project}-athena-connector-${var.environment}"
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

data "aws_lambda_function" "connector" {
  function_name = "${var.company}-${var.project}-athena-connector-${var.environment}"
  depends_on    = [aws_serverlessapplicationrepository_cloudformation_stack.athena_connector]
}

resource "aws_athena_data_catalog" "federated" {
  name = "${var.company}_${var.project}_${var.athena_data_catalog_name}_${var.environment}"
  description = "Federated DynamoDB Athena data catalog"
  type = "LAMBDA"

  parameters = {
    function = data.aws_lambda_function.connector.arn
  }

   depends_on = [
    aws_serverlessapplicationrepository_cloudformation_stack.athena_connector
  ]
}


resource "aws_athena_workgroup" "main" {
  name          = "${var.company}_${var.project}_${var.athena_workgroup_name}_${var.environment}"
  force_destroy = true

  configuration {
    enforce_workgroup_configuration = true

    result_configuration {
      output_location = "s3://${var.athena_workgroup_results_bucket}/${var.athena_workgroup_results_prefix}/"

      
        encryption_configuration {
        # encryption_option = "SSE_S3"
        encryption_option = "SSE_KMS"
        kms_key_arn = var.s3_kms_key_arn
      }

    expected_bucket_owner = var.account_id
    # state = "ENABLED"

    }
  }

  tags = var.tags
}
