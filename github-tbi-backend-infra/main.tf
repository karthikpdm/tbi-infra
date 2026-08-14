

############################################
# Existing Amplify Backend Data Sources
############################################

data "aws_cognito_user_pools" "amplify_user_pool" {
  name = var.cognito_user_pool_name
}

data "aws_cognito_user_pool_clients" "amplify_user_pool_clients" {
  user_pool_id = data.aws_cognito_user_pools.amplify_user_pool.ids[0]
}

############################################
# Common Cognito Values
############################################

locals {
  cognito_user_pool_name = var.cognito_user_pool_name
  cognito_user_pool_id   = data.aws_cognito_user_pools.amplify_user_pool.ids[0]
  cognito_client_id      = data.aws_cognito_user_pool_clients.amplify_user_pool_clients.client_ids[0]
}






############################################
# api
############################################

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
  api_name               = var.api_name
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
  cloudwatch_logs_kms_key_arn = module.kms_key.cloudwatch_kms_key_arn
  amplify_app_name        = var.amplify_app_name
  custom_domain          = var.custom_domain
  amplify_branch_name    = var.amplify_branch_name

  depends_on = [module.kms_key]

}




############################################
# iam
############################################
module "iam_roles" {
  source              = "./modules/iam"
  for_each            = local.iam_roles
  role_name           = "${var.company}_${var.project}_${each.value.role_name}_${var.environment}--role"
  
  assume_services = coalesce(
    lookup(each.value, "assume_services", null),
    ["lambda.amazonaws.com"]
  )
  managed_policy_arns = each.value.managed_policy_arns
  inline_policies     = each.value.inline_policies
  tags                = var.tags
}

############################################
# s3
############################################
module "s3_buckets" {
  source      = "./modules/s3"
  for_each    = var.s3_buckets
  bucket_name = "${each.value.bucket_name}"
  s3_kms_key_arn = module.kms_key.s3_kms_key_arn
  access_log_bucket = var.access_log_bucket
  # cors_allowed_origins = var.cors_allowed_origins
  tags        = var.tags
}

############################################
# lambda
############################################

############################################
# Inject Cognito Values into Lambda Env Vars
############################################

locals {
  lambdas = {
    for lambda_key, lambda_cfg in var.lambdas :
    lambda_key => merge(lambda_cfg, {
      env_vars = merge(
        lambda_cfg.env_vars,

        contains(keys(lambda_cfg.env_vars), "COGNITO_CLIENT_ID") ? {
          COGNITO_CLIENT_ID = local.cognito_client_id
        } : {},

        contains(keys(lambda_cfg.env_vars), "USER_POOL_ID") ? {
          USER_POOL_ID = local.cognito_user_pool_id
        } : {},

        contains(keys(lambda_cfg.env_vars), "COGNITO_USER_POOL_NAME") ? {
          COGNITO_USER_POOL_NAME = local.cognito_user_pool_name
        } : {},
        # ADDED: Auto-inject S3 KMS key ARN from KMS module
        # WHY: KMS key ARN changes between accounts/environments
        # hardcoding causes AccessDenied on CreateMultipartUpload
        contains(keys(lambda_cfg.env_vars), "KMS_KEY_ARN") ? {
          KMS_KEY_ARN = module.kms_key.s3_kms_key_arn
        } : {}
      )
    })
  }
}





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
  tags               = var.tags

  depends_on = [module.kms_key,module.vpc]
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
}

############################################
# ddb
############################################
module "ddb_tables" {
  source   = "./modules/dynamodb"
  for_each = var.dynamodb_tables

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


############################################
#ssm_parameters
############################################

module "ssm_parameters" {
  source      = "./modules/ssm-parameters"

  for_each = var.ssm_parameters

  name        = each.key
  description = each.value.description
  type        = each.value.type
  value       = each.value.value
  tags        = var.tags
}

############################################
#ssm_parameters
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
        # SECURITY: Block all HTTP access
        Sid       = "DenyNonHTTPS"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          "arn:aws:s3:::${var.transcribe_output_bucket_name}",
          "arn:aws:s3:::${var.transcribe_output_bucket_name}/*"
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      },
      # REMOVED CODE START
      # {
      #   # SECURITY: Block unencrypted uploads
      #   Sid       = "DenyWrongEncryptionType"
      #   Effect    = "Deny"
      #   Principal = "*"
      #   Action    = "s3:PutObject"
      #   Resource  = "arn:aws:s3:::${var.transcribe_output_bucket_name}/*"
      #   Condition = {
      #     StringNotEqualsIfExists = {
      #       "s3:x-amz-server-side-encryption" = "aws:kms"
      #     }
      #   }
      # },
      # REMOVED CODE END
      {
        Sid    = "AllowTranscribeWriteOutputs"
        Effect = "Allow"

        Principal = {
          Service = "transcribe.amazonaws.com"
        }

        Action = "s3:PutObject"

        Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}/derived/*"
      },
      {
        Sid    = "AllowTranscribeGetBucketLocation"
        Effect = "Allow"

        Principal = {
          Service = "transcribe.amazonaws.com"
        }

        Action   = "s3:GetBucketLocation"
        Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}"
      },
      {
        Sid    = "AllowLambdaRoleWriteDerived"
        Effect = "Allow"

        Principal = {
          AWS = [
            "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_startEvidenceTranscribe_${var.environment}--role",
            # ADDED CODE START
            "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribeWorker_${var.environment}--role",
            "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribe_data_access_${var.environment}--role"
            # ADDED CODE END
          ]
        }

        Action = [
          "s3:PutObject",
          "s3:AbortMultipartUpload",
          "s3:ListBucketMultipartUploads",
          "s3:ListMultipartUploadParts",
          "s3:ListBucket",
          # ADDED CODE START
          "s3:GetObject"
          # ADDED CODE END
        ]

        Resource = [
          "arn:aws:s3:::${var.transcribe_output_bucket_name}",
          "arn:aws:s3:::${var.transcribe_output_bucket_name}/derived/*",
          # ADDED CODE START
          "arn:aws:s3:::${var.transcribe_output_bucket_name}/*"
          # ADDED CODE END
        ]
      },

      {
            Sid = "S3PolicyStmt-DO-NOT-MODIFY-1775564556602",
            Effect = "Allow",
            Principal = {
                Service = "transcribe.amazonaws.com"
            },
            Action = "s3:PutObject",
            Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}/*",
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
            Resource = "arn:aws:s3:::${var.transcribe_output_bucket_name}/*",
            Condition = {
                StringEquals = {
                    "aws:SourceAccount": var.account_id
                }
            }
        }
    ]
  })
}





resource "aws_s3_bucket_policy" "athena_bucket_policy" {
   bucket = module.s3_buckets["tbi-athena-results"].bucket_id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        # SECURITY: Block all HTTP access
        Sid       = "DenyNonHTTPS"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          "arn:aws:s3:::${var.athena_spill_bucket}",
          "arn:aws:s3:::${var.athena_spill_bucket}/*"
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      },
      {
        # SECURITY: Block unencrypted uploads
        Sid       = "DenyWrongEncryptionType"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "arn:aws:s3:::${var.athena_spill_bucket}/*"
        Condition = {
          StringNotEqualsIfExists = {
            "s3:x-amz-server-side-encryption" = "aws:kms"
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
  athena_kms_key_arn = module.kms_key.s3_kms_key_arn

  tags = var.tags

  depends_on = [
    module.glue,
    module.s3_buckets
  ]
}




############################################
# QuickSight module
############################################
# data "external" "amplify_app" {
#   program = ["PowerShell", "-Command", <<-EOT
#     $result = aws amplify list-apps `
#       --region ${var.region} `
#       --query "apps[?name=='${var.amplify_app_name}'].{app_id:appId}" `
#       --output json | ConvertFrom-Json
#     $result[0] | ConvertTo-Json -Compress
#   EOT
#   ]
# }

# locals {
#   # Format: https://{branch}.{appId}.amplifyapp.com
#   # branch = environment (feature-github-actions, dev, test etc)
#   amplify_app_url = "https://${var.amplify_branch_name}.${data.external.amplify_app.result["app_id"]}.amplifyapp.com/"
# }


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


  # bundle_zip_path = "${path.module}/modules/quicksight/assets/tbi-dems-export-27-04-26(us-east-1-test-1065).zip"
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


  # amplify_app_url = local.amplify_app_url


  depends_on = [
    module.athena
  ]
}




############################################
# Allow Cognito to invoke pre and post signup lambdas
############################################
resource "aws_lambda_permission" "cognito_pre_sign_up" {
  statement_id  = "AllowCognitoInvokePreSignUp"
  action        = "lambda:InvokeFunction"
  function_name = module.lambda["pre_sign_up_lk"].arn
  principal     = "cognito-idp.amazonaws.com"
  source_arn    = "arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${local.cognito_user_pool_id}"

  depends_on = [module.lambda]
}

resource "aws_lambda_permission" "cognito_post_sign_up" {
  statement_id  = "AllowCognitoInvokePostSignUp"
  action        = "lambda:InvokeFunction"
  function_name = module.lambda["post_sign_up_lk"].arn
  principal     = "cognito-idp.amazonaws.com"
  source_arn    = "arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${local.cognito_user_pool_id}"

  depends_on = [module.lambda]
}

############################################
# Attach Lambda triggers to existing Cognito pool
# Using CLI via null_resource to avoid
# accidentally modifying other pool settings
############################################
resource "null_resource" "cognito_lambda_triggers" {
  triggers = {
    pre_sign_up_arn  = module.lambda["pre_sign_up_lk"].arn
    post_sign_up_arn = module.lambda["post_sign_up_lk"].arn
    user_pool_id     = local.cognito_user_pool_id
  }

#   provisioner "local-exec" {
#     interpreter = ["PowerShell", "-Command"]
#     command     = <<-EOT
#       Write-Host "Attaching Lambda triggers to Cognito user pool..."

#       aws cognito-idp update-user-pool `
#         --user-pool-id "${local.cognito_user_pool_id}" `
#         --region "${var.region}" `
#         --lambda-config "PreSignUp=${module.lambda["pre_sign_up_lk"].arn},PostConfirmation=${module.lambda["post_sign_up_lk"].arn}"

#       Write-Host "Lambda triggers attached successfully!"
#     EOT
#   }

#   depends_on = [
#     module.lambda,
#     aws_lambda_permission.cognito_pre_sign_up,
#     aws_lambda_permission.cognito_post_sign_up
#   ]
# }


  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      echo "Attaching Lambda triggers to Cognito user pool..."

      aws cognito-idp update-user-pool \
        --user-pool-id "${local.cognito_user_pool_id}" \
        --region "${var.region}" \
        --lambda-config \
          PreSignUp="${module.lambda["pre_sign_up_lk"].arn}",PostConfirmation="${module.lambda["post_sign_up_lk"].arn}"

      echo "Lambda triggers attached successfully!"
    EOT
  }

  depends_on = [
    module.lambda,
    aws_lambda_permission.cognito_pre_sign_up,
    aws_lambda_permission.cognito_post_sign_up
  ]
}





