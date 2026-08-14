

locals {
  routes_with_arns = [
    for _, r in var.routes : merge(r, {
      lambda_invoke_arn = module.lambda[r.lambda_key].invoke_arn

      lambda_function_arn = module.lambda[r.lambda_key].arn
    })
  ]
}



module "api" {
  source                 = "./modules/apigateway"
  api_name               = "${var.company}_${var.project}_${var.api_name}_${var.environment}"
  cors                   = var.cors
  authorizer             = var.authorizer #name + identity_source only
  cognito_user_pool_name = var.cognito_user_pool_name
  routes                 = local.routes_with_arns
  stage                  = var.stage
  stages                 = var.stages
  tags                   = var.tags
  enable_apigw_access_logs = var.enable_apigw_access_logs
  apigw_log_retention_days = var.apigw_log_retention_days
  environment = var.environment
  cloudwatch_kms_key_arn = module.kms_key.cloudwatch_kms_key_arn
  throttling_burst_limit = var.throttling_burst_limit 
  throttling_rate_limit = var.throttling_rate_limit

}


############################################
# vpc
############################################

  module "vpc" {
  source = "./modules/vpc"

  company             = var.company
  project             = var.project
  environment         = var.environment
  region              = var.region
  vpc_cidr            = var.vpc_cidr
  public_subnet_az1_cidr  = var.public_subnet_az1_cidr
  public_subnet_az2_cidr = var.public_subnet_az2_cidr
  private_subnet_az1_cidr = var.private_subnet_az1_cidr
  private_subnet_az2_cidr = var.private_subnet_az2_cidr
  # availability_zone   = var.availability_zone
  tags                = var.tags
  cloudwatch_logs_kms_key_arn = module.kms_key.cloudwatch_kms_key_arn
  # Naming — all passed from tfvars
  vpc_name              = var.vpc_name
  internet_gateway      = var.internet_gateway
  public_subnet         = var.public_subnet
  private_subnet        = var.private_subnet
  nat_gateway           = var.nat_gateway
  public_route_table    = var.public_route_table
  private_route_table   = var.private_route_table
  security_group_lb     = var.security_group_lb
  vpc_endpoint_s3       = var.vpc_endpoint_s3
  vpc_endpoint_dynamodb = var.vpc_endpoint_dynamodb

  # NEW COMPLIANCE VARIABLE: Gathers all generated Table ARNs dynamically
  allowed_dynamodb_table_arns = flatten([
    for table in module.ddb_tables : [
      table.arn,
      "${table.arn}/*" # Crucial: Permits access to GSI indexes
    ]
  ])
}


locals {
  lambdas   = var.lambdas
}

# Create one execution role per entry
module "iam_roles" {
  source              = "./modules/iam"
  for_each            = local.iam_roles
  role_name           = "${var.company}_${var.project}_${each.value.role_name}_${var.environment}--role"
  
  assume_services = coalesce(
    lookup(each.value, "assume_services", null),
    ["lambda.amazonaws.com"]
  )
  # managed_policy_arns = each.value.managed_policy_arns
  managed_policy_arns = lookup(each.value, "managed_policy_arns", [])
  inline_policies     = each.value.inline_policies
  lambda_dlq_arn = aws_sqs_queue.shared_lambda_dlq.arn
  environment           = var.environment
  tags                = var.tags
}

module "s3_buckets" {
  source      = "./modules/s3"
  for_each    = var.s3_buckets
  # versioning  = each.value.versioning
  bucket_name = "${var.company}-${var.project}-${each.value.bucket_name}-${var.environment}"
  s3_kms_key_arn = module.kms_key.s3_kms_key_arn
  access_log_bucket = aws_s3_bucket.access_logs.id
  tags        = var.tags
  depends_on = [
  aws_s3_bucket_policy.access_logs
  ]
}

# Dedicated logging bucket
resource "aws_s3_bucket" "access_logs" {
  bucket = "${var.company}-${var.project}-access-logs-${var.environment}"

  tags = var.tags
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowS3ServerAccessLogs"
        Effect = "Allow"

        Principal = {
          Service = "logging.s3.amazonaws.com"
        }

        Action = "s3:PutObject"

        Resource = "${aws_s3_bucket.access_logs.arn}/*"
      }
    ]
  })
}

resource "aws_s3_bucket_server_side_encryption_configuration" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}



resource "aws_sqs_queue" "shared_lambda_dlq" {
  name = "tbi-dems-lambda-dlq-${var.environment}"

  kms_master_key_id                 = module.kms_key.sqs_kms_key_arn
  kms_data_key_reuse_period_seconds = 300

  visibility_timeout_seconds = 30
  message_retention_seconds  = 1209600 # 14 days
  max_message_size           = 262144

  tags = var.tags
  depends_on = [
    module.kms_key
  ]
}



resource "aws_sqs_queue_policy" "shared_lambda_dlq" {
  queue_url = aws_sqs_queue.shared_lambda_dlq.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowLambdaDLQ"
        Effect = "Allow"

        Principal = {
          AWS = "arn:aws:iam::${var.account_id}:root"
        }

        Action = [
          "sqs:SendMessage"
        ]

        Resource = aws_sqs_queue.shared_lambda_dlq.arn
      }
    ]
  })
}

# Create one Lambda per entry, using the corresponding role_arn
module "lambda" {
  source   = "./modules/lambdas"
  for_each = local.lambdas

  role_arn         = module.iam_roles[each.value.role_key].role_arn
  function_name    = "${var.company}_${var.project}_${each.value.function_name}_${var.environment}"
  description      = each.value.description
  runtime          = each.value.runtime
  handler          = each.value.handler
  memory_size      = each.value.memory_size
  timeout          = each.value.timeout
  architectures    = each.value.architectures
  package_filename = each.value.package_filename
  env_vars           = each.value.env_vars
  layer_arns = [
    for layer_name in lookup(each.value, "layers", []) :
    module.lambda_layers[layer_name].layer_arn
  ]

  log_retention_days = each.value.log_retention_days
  enable_xray        = each.value.enable_xray
  cloudwatch_kms_key_arn = module.kms_key.cloudwatch_kms_key_arn
  private_subnet_ids =  module.vpc.private_subnet_ids    
  lambda_sg_ids      = [module.vpc.lambda_security_group_id]
  lambda_concurrency_limit = each.value.lambda_concurrency_limit
  # lambda_concurrency_limit = lookup(each.value, "lambda_concurrency_limit", 20)
  dlq_arn = aws_sqs_queue.shared_lambda_dlq.arn
  tags               = var.tags

  depends_on = [
   module.vpc,
   module.iam_roles,
   aws_sqs_queue.shared_lambda_dlq,
   aws_sqs_queue_policy.shared_lambda_dlq
 ]
}


# Create the three DynamoDB tables from the map
module "ddb_tables" {
  source   = "./modules/dynamodb"
  for_each = var.dynamodb_tables
  environment           = var.environment

  name         = "${var.company}_${var.project}_${each.value.name}_${var.environment}"
  billing_mode = each.value.billing_mode
  hash_key     = each.value.hash_key
  range_key    = try(each.value.range_key, {})

  global_secondary_indexes = try(each.value.global_secondary_indexes, [])
  pitr_enabled             = each.value.pitr_enabled
  ttl                      = try(each.value.ttl, { enabled = false })
  stream_enabled           = each.value.stream_enabled
  stream_view_type         = try(each.value.stream_view_type, null)
  dynamodb_kms_key_arn     = module.kms_key.dynamodb_kms_key_arn
  tags = var.tags
}

locals {
  ddb_table_arns = [
    for table in module.ddb_tables : table.arn
 ]
}

module "ddb_backup" {
  source = "./modules/aws-ddb-backup"

  environment           = var.environment
  ddb_backup_vault_name = var.ddb_backup_vault_name
  ddb_backup_plan       = var.ddb_backup_plan

  ddb_backup_kms_key_arn = module.kms_key.ddb_backup_kms_key_arn

  backup_schedule = var.backup_schedule
  retention_days  = var.retention_days

  # ddb_table_arns = [
  #   for table in module.ddb_tables : table.arn
  # ]

  ddb_table_arns = local.ddb_table_arns
  tags = var.tags

}




module "ssm_parameters" {
  source      = "./modules/ssm-parameters"

  for_each = var.ssm_parameters

  name        = each.key
  description = each.value.description
  type        = each.value.type
  value       = each.value.value
  tags        = var.tags
}


module "waf" {

  providers = {
    aws     = aws
    aws.WAF = aws.WAF
  }

  source = "./modules/waf"
  # waf_amplify = "aws-waf-logs-${var.company}-${var.project}-amplify-waf-${var.environment}"
  apigw_waf_name = "${var.company}-${var.project}-apigq-waf-${var.environment}-waf"
  cognito_waf_name  = var.cognito_waf_name
  amplify_app_id = var.amplify_app_id
  # amplify_waf_name =var.amplify_waf_name
  cloudwatch_kms_key_arn = module.kms_key.cloudwatch_kms_key_arn
  target_apigw_stage_arn   = module.api.dev_stage_arn
  environment = var.environment
  log_retention_days = var.log_retention_days
  user_pool_id  = var.user_pool_id
  allowed_country_codes = var.allowed_country_codes
  tags                   = var.tags
}


############################################
#kms_key
############################################
module "kms_key" {
  source      = "./modules/kms"
  company     = var.company
  project     = var.project
  environment = var.environment
  account_id  = var.account_id
  region      = var.region 

  tags        = var.tags
}




locals {
  layer_arns = [
    for l in module.lambda_layers : l.layer_arn
  ]
}


module "lambda_layers" {
  source         = "./modules/lambdas/layers"
  for_each       = var.layers

  layer_name     = each.key
  layer_zip_path = each.value.zip_path
  runtimes       = each.value.runtimes
}


resource "aws_lambda_permission" "allow_output_bucket" {
  statement_id  = "event_permissions_from_tbi-transcribe-output1_for_processEvidenceTranscript"
  action        = "lambda:InvokeFunction"
  function_name = module.lambda["process_evidence_transcript_lk"].name
  principal     = "s3.amazonaws.com"

  source_arn     = module.s3_buckets["tbi-transcribe-output1"].bucket_arn
  source_account = var.account_id
}

resource "aws_s3_bucket_notification" "output_bucket_trigger" {
  bucket = module.s3_buckets["tbi-transcribe-output1"].bucket_id

  lambda_function {
    id                  = "on-transcribe-json-created"
    lambda_function_arn = module.lambda["process_evidence_transcript_lk"].arn
    events              = ["s3:ObjectCreated:*"]

    filter_prefix = "derived/"
    filter_suffix = ".json"
  }

  depends_on = [
    aws_lambda_permission.allow_output_bucket
  ]
}

data "aws_s3_bucket" "amplify_bucket" {
  bucket = var.amplify_bucket_name
}

resource "aws_lambda_permission" "allow_s3_invoke" {
  statement_id  = "AllowExecutionFromS3"
  action        = "lambda:InvokeFunction"
  function_name = module.lambda["update_case_size_dynamodb_lk"].name
  principal     = "s3.amazonaws.com"

  source_arn = data.aws_s3_bucket.amplify_bucket.arn
}



resource "aws_s3_bucket_notification" "amplify_to_lambda" {
  bucket = data.aws_s3_bucket.amplify_bucket.id

  lambda_function {
    lambda_function_arn = module.lambda["update_case_size_dynamodb_lk"].arn 
    events = [
          "s3:ObjectCreated:*",
          "s3:ObjectRemoved:Delete",
          "s3:ObjectRemoved:DeleteMarkerCreated"
        ]
    
  }

  depends_on = [
    aws_lambda_permission.allow_s3_invoke
  ]
}

resource "aws_s3_bucket_policy" "transcribe_output_policy" {
   bucket = module.s3_buckets["tbi-transcribe-output1"].bucket_id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowTranscribeWriteOutputs"
        Effect = "Allow"

        Principal = {
          Service = "transcribe.amazonaws.com"
        }

        Action = "s3:PutObject"

        Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"
      },
      {
        Sid    = "AllowTranscribeGetBucketLocation"
        Effect = "Allow"

        Principal = {
          Service = "transcribe.amazonaws.com"
        }

        Action   = "s3:GetBucketLocation"
        Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}"
      },
      {
        Sid    = "AllowLambdaRoleWriteDerived"
        Effect = "Allow"

        Principal = {
          AWS = "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_startEvidenceTranscribe_${var.environment}--role"
        }

        Action = [
          "s3:PutObject",
          "s3:AbortMultipartUpload",
          "s3:ListBucketMultipartUploads",
          "s3:ListMultipartUploadParts",
          "s3:ListBucket"
        ]

        Resource = [
          "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}",
          "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"
        ]
      },

      {
            Sid = "S3PolicyStmt-DO-NOT-MODIFY-1775564556602",
            Effect = "Allow",
            Principal = {
                Service = "logging.s3.amazonaws.com"
            },
            Action = "s3:PutObject",
            Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/*",
            Condition = {
                StringEquals: {
                    "aws:SourceAccount": var.account_id
                }
            }
        },
         {
            Sid = "AllowAmazonTranscribeService",
            Effect = "Allow",
            Principal = {
                Service = "transcribe.amazonaws.com"
            },
            Action = "s3:PutObject",
            Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/*",
            Condition = {
                StringEquals = {
                    "aws:SourceAccount": var.account_id
                }
            }
        }
    ]
  })
}



#for DDB triggers


locals {
  ddb_tables_for_db_trigger_lambda = [
    "tbi_case_repositories",
    "external_shares",
    "received_cases",
    "case_registry",
    "case_object_index",
    "evidence_index"
  ]
}

resource "aws_lambda_event_source_mapping" "ddb_to_db_trigger_lambda" {
  for_each = {
    for key in local.ddb_tables_for_db_trigger_lambda :
    key => module.ddb_tables[key].stream_arn
  }

  event_source_arn  = each.value
  function_name     = module.lambda["db_trigger_function_lk"].name
  starting_position = "LATEST"
}

resource "aws_lambda_event_source_mapping" "evidence_table_to_cleanup_lambda" {
  event_source_arn  = module.ddb_tables["evidence_index"].stream_arn
  function_name     = module.lambda["clean_up_lk"].name
  starting_position = "LATEST"

  # optional tuning
  batch_size        = 100
  enabled           = true
}

module "sqs_transcribe_worker_queue" {
  source = "./modules/sqs"

  queue_name = "${var.company}_${var.project}_sqs_transcribe_worker_queue_${var.environment}"
  sqs_kms_key_arn = module.kms_key.sqs_kms_key_arn
}

resource "aws_lambda_event_source_mapping" "sqs_transcribe_worker_queue_trigger" {
  event_source_arn = module.sqs_transcribe_worker_queue.queue_arn
  function_name    = module.lambda["transcribe_worker_lk"].arn
  batch_size = 5
  enabled    = true
}



############################################
# Data sources
############################################
data "aws_region" "current" {}
data "aws_caller_identity" "current" {}


############################################
# Glue Module
############################################
module "glue" {
  source = "./modules/glue"

  company     = var.company
  project     = var.project
  environment = var.environment
  account_id  = var.account_id
  region      = var.region  

  glue_connection_name          = var.glue_connection_name
  glue_crawler_name             = var.glue_crawler_name
  glue_catalog_database_name    = var.glue_catalog_database_name
  quicksight_dynamodb_table_name = var.quicksight_dynamodb_table_name

  athena_spill_bucket     = var.athena_spill_bucket
  athena_spill_prefix     = var.athena_spill_prefix

  glue_crawler_role_name       = var.glue_crawler_role_name

  tags = var.tags

  depends_on = [
    module.ddb_tables
  ]
}

############################################
# Athena Module
############################################
module "athena" {
  source = "./modules/athena"

  company     = var.company
  project     = var.project
  environment = var.environment

  glue_connection_name = module.glue.glue_connection_name
  athena_spill_bucket  = var.athena_spill_bucket

  athena_workgroup_name          = var.athena_workgroup_name
  athena_data_catalog_name       = var.athena_data_catalog_name
  athena_workgroup_results_bucket = var.athena_workgroup_results_bucket
  athena_workgroup_results_prefix = var.athena_workgroup_results_prefix
  s3_kms_key_arn                  = module.kms_key.s3_kms_key_arn
  account_id  = var.account_id
  tags = var.tags

  depends_on = [
    module.glue,
    module.s3_buckets
  ]
}




############################################
# QuickSight module
############################################
module "quicksight" {
  source = "./modules/quicksight"

  company     = var.company
  project     = var.project
  environment = var.environment
  account_id  = var.account_id
  region      = var.region  

  
# Map the providers into the module
  providers = {
    aws.identity = aws.quicksight_home
    aws          = aws  # This sends your default us-west-2 provider
  }


  bundle_zip_path = "${path.module}/modules/quicksight/assets/${var.quicksight_bundle_zip}"
  athena_workgroup_name = module.athena.athena_workgroup_name
  athena_catalog_name  = module.athena.athena_catalog_name
  glue_database_name   = module.glue.glue_catalog_database_name
  glue_connection_name = module.glue.glue_connection_name
  athena_results_bucket = var.athena_workgroup_results_bucket

  qs_dashboard_id = var.qs_dashboard_id
  qs_analysis_id  = var.qs_analysis_id
  qs_datasource_caseevent_id = var.qs_datasource_caseevent_id
  qs_datasource_caseeventlogtemp_id = var.qs_datasource_caseeventlogtemp_id
  qs_dataset_caseevent_id = var.qs_dataset_caseevent_id
  qs_dataset_caseeventlogtemp_id = var.qs_dataset_caseeventlogtemp_id
  qs_admin_group_name = var.qs_admin_group_name
  qs_readonly_group_name = var.qs_readonly_group_name

  depends_on = [
    module.athena
  ]
}




# ============================================================================
# BATCH INFRASTRUCTURE MODULES
# ============================================================================

# 1. IAM ROLES FOR BATCH
module "iam_batch" {
  source = "./modules/iam-batch"

  environment = var.environment
  account_id  = var.account_id
  aws_region  = var.region

  batch_job_role_name = var.batch_job_role_name
  batch_ec2_instance_role = var.batch_ec2_instance_role

  evidence_bucket_arn      = module.s3_buckets["tbi-evidence"].bucket_arn
  delivery_bucket_arn      = module.s3_buckets["tbi-delivery"].bucket_arn
  dynamodb_jobs_table_arn  = module.ddb_tables["job_table"].arn

  s3_kms_key_arn           = module.kms_key.s3_kms_key_arn
  dynamodb_kms_key_arn     = module.kms_key.dynamodb_kms_key_arn
  ecr_repository_name = var.ecr_repository_name
  amplify_bucket_name  = var.amplify_bucket_name

  tags = var.tags

  depends_on = [
    module.s3_buckets,
    module.ddb_tables,
    module.kms_key
  ]
}

# 2. ECR REPOSITORY WITH AUTOMATED DOCKER BUILD & PUSH
module "batch_ecr" {
  source = "./modules/ecr"

  environment = var.environment

  ecr_repository_name = var.ecr_repository_name
  
  dockerfile_path = var.dockerfile_path  # Path to Dockerfile + entrypoint.sh
  build_context_dir = "/tmp/terraform-docker-build"
  
  aws_region = var.region
  
  kms_key_arn                   = module.kms_key.s3_kms_key_arn
  batch_ec2_instance_role_arn = module.iam_batch.batch_ec2_instance_role_arn

  cloudwatch_kms_key_arn  = module.kms_key.cloudwatch_kms_key_arn
  log_retention_days = var.log_retention_days

  tags = var.tags

  depends_on = [
    module.kms_key,
    module.iam_batch
  ]
}

# 3. BATCH INFRASTRUCTURE (Compute Environment, Queue, Job Definition)
module "batch" {
  source = "./modules/batch"

  environment = var.environment
  account_id  = var.account_id
  aws_region  = var.region

  # Naming
  batch_compute_environment_name = var.batch_compute_environment_name
  batch_job_queue_name = var.batch_job_queue_name
  batch_job_definition_name  = var.batch_job_definition_name

 

  # Network
  vpc_id             = module.vpc.vpc_id
  vpc_cidr           = var.vpc_cidr
  private_subnet_ids = module.vpc.private_subnet_ids

  # Compute Configuration
  # max_vcpus      = var.batch_max_vcpus
  min_vcpus     = var.min_vcpus   # Scale down to 0 when no jobs
  max_vcpus     = var.max_vcpus
  desired_vcpus = var.desired_vcpus  # Start at 0, scale as needed

  sourcePath = var.sourcePath
  containerPath = var.containerPath


  

  instance_types = var.batch_instance_types
  image_type    = var.image_type

  # Container Image (from ECR module - auto-updates on rebuild)
  # container_image_uri = module.batch_ecr.image_uri_latest

  # Job Configuration
  job_vcpu            = var.batch_job_vcpu
  job_memory_mb       = var.batch_job_memory_mb
  job_timeout_seconds = var.batch_job_timeout_seconds
  job_retry_attempts  = var.batch_job_retry_attempts

  job_environment_variables = {
    CHUNK_TARGET_BYTES = var.batch_chunk_target_bytes
    SCRATCH_DIR        = "/mnt/batch-scratch"
  }

  # Encryption & Logging
  cloudwatch_kms_key_arn = module.kms_key.cloudwatch_kms_key_arn
  log_retention_days     = var.batch_log_retention_days

  # IAM Roles (from IAM module)
  # batch_service_role_arn         = module.iam_batch.batch_service_role_arn
  # batch_spot_fleet_role_arn      = module.iam_batch.batch_spot_fleet_role_arn
  batch_ec2_instance_profile_arn = module.iam_batch.batch_ec2_instance_profile_arn
  batch_job_role_arn             = module.iam_batch.batch_job_role_arn

  # DynamoDB
  dynamodb_jobs_table_arn = module.ddb_tables["job_table"].arn
  dynamodb_kms_key_arn    = module.kms_key.dynamodb_kms_key_arn

  # S3 Buckets (Evidence = source, Delivery = output)
  evidence_bucket_arn = var.amplify_bucket_name
  delivery_bucket_arn = module.s3_buckets["tbi-delivery"].bucket_arn

  # S3 KMS Encryption
  s3_kms_key_arn = module.kms_key.s3_kms_key_arn

  # ECR Repository
  ecr_repository_arn = module.batch_ecr.repository_arn
  # container_image_uri = module.batch_ecr.image_uri_latest
  # container_image =  module.batch_ecr.image_uri_latest 

  container_image = module.batch_ecr.image_uri

  tags = var.tags

  depends_on = [
    module.vpc,
    module.iam_batch,
    module.batch_ecr,
    module.kms_key,
    module.s3_buckets,
    module.ddb_tables
  ]
}






