# Region
region = "us-west-2"

# Tags
tags = {
  app   = "tbi_dems"
  env   = "prod"
  owner = "infra"
}

company     = "tbi"
project     = "dems"
environment = "prod"



# --- Routes (all non-OPTIONS shown in your screenshots) ---
# Integration timeout and PFV are set per your screenshots (30s & 2.0)
routes = [
  { method = "POST", path = "/auth/send-otp", lambda_key = "external", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/auth/verify-otp", lambda_key = "external", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases", lambda_key = "cases", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "PUT", path = "/cases", lambda_key = "cases", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "DELETE", path = "/cases", lambda_key = "cases", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/uploads/{proxy+}", lambda_key = "uploads", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/signedUrl", lambda_key = "urls", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/cases/{caseNumber}/evidence", lambda_key = "evidence", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases/{caseNumber}/evidence", lambda_key = "evidence", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "DELETE", path = "/cases/{caseNumber}/evidence", lambda_key = "evidence", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/objects/generate-link", lambda_key = "createCaseLinkTrigger", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/share-case-to", lambda_key = "putReceivedCase", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/get-received-case", lambda_key = "getReceivedCaseByUser", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cognito-users", lambda_key = "getCognitoUsers", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/share-external", lambda_key = "shareExternal", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/list-s3-objects", lambda_key = "listS3Objs", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases/resolve-access", lambda_key = "resolveAccess", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/create-folder", lambda_key = "createFolder", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/external-share-info", lambda_key = "externalInfo", auth = false, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "GET", path = "/external-list-objects", lambda_key = "externalListObjs", auth = false, timeout_ms = 3000, payload_format_version = "2.0" }
]

# --- HTTP API name ---
api_name = "tbi_dems_apig_prod"

# --- CORS (exactly as your screenshot) ---
cors = {
  allow_origins     = ["https://main.d1hrggpw9096ii.amplifyapp.com"]
  allow_headers     = ["authorization", "content-type"]
  allow_methods     = ["GET", "POST", "OPTIONS", "PUT", "DELETE"]
  expose_headers    = []
  allow_credentials = false
  max_age           = 0
}

# --- Authorizer (JWT) ---
cognito_user_pool_name = "amplifyAuthUserPool4BA7F805-4NAJ0brOyfQw"
authorizer = {
  name            = "dev-cognito-authorizer"
  identity_source = "$request.header.Authorization"
  # Supply your *new* us-west-2 pool details (or whatever issuer/appClient you plan to use for this stack):
  # issuer   = "https://cognito-idp.us-west-2.amazonaws.com/us-west-2_gN5rACu1A"
  # audience = ["4it562oiaikqohgr31nd0aa6n0"]
}

# --- Stages ---
stage = "prod"

stages = {
  create_default      = true
  default_auto_deploy = true
  create_env          = true
  env_auto_deploy     = true
}



# -----------------------
# IAM roles (one per Lambda)
# -----------------------
# We replicate your current broad permissions exactly.
# - handleExternalUser: DDB Full, DDB Full v2, SES Full, Lambda Basic Execution
# - manageCaseInDynamoDB: DDB Full, Lambda Basic Execution
#
# IMPORTANT: Confirm/replace ARNs below as needed.

iam_roles = {
  external = {
    role_name = "handleExternalUser"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      # If your account really uses the v2 managed policy, add its exact ARN here:
      # e.g., "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess_v2"
      # Otherwise, you can remove the line below.
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess", # placeholder for v2 if you don't have the ARN
      "arn:aws:iam::aws:policy/AmazonSESFullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  cases = {
    role_name = "manageCaseInDynamoDB"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  evidence = {
    role_name = "getCaseEvidenceLambda"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  uploads = {
    role_name = "multipartUploadToS3"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  urls = {
    role_name = "generatePreSignedUrl"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  updateCaseSizeDynamoDB = {
    role_name = "updateCaseSizeDynamoDB"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  #Roles for put and get cases for internal sharing
  putReceivedCase = {
    role_name = "putReceivedCase"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  getReceivedCaseByUser = {
    role_name = "getReceivedCaseByUser"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  getCognitoUsers = {
    role_name = "getCognitoUsers"
    managed_policy_arns = ["arn:aws:iam::aws:policy/AmazonCognitoPowerUser",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  # not known yet :
  createCaseLinkTrigger = {
    role_name = "createCaseLinkTrigger"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  shareExternal = {
    role_name = "shareCaseEmail"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonSESFullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]

    inline_policies = {
      mailing_policy = {
        statements = [
          {
            sid       = "Statement1",
            actions   = ["s3:*"],
            resources = ["*"]
          },
          {
            sid       = "Statement2",
            actions   = ["ses:*"],
            resources = ["*", "*"]
          }
        ]
    } }
  }

  listS3Objs = {
    role_name = "listS3Objects"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  resolveAccess = {
    role_name = "resolveLinkAccess"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]
    inline_policies = {}
  }

  createFolder = {
    role_name = "createFolder"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]

    inline_policies = {}
  }

  externalInfo = {
    role_name = "getExternalInfo"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]

    inline_policies = {
      db = {
        statements = [{
          sid       = "Statement1"
          actions   = ["dynamodb:*"]
          resources = ["*"]
        }]
      }
    }
  }

  externalListObjs = {
    role_name = "externalListOjects"
    managed_policy_arns = [
      "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess",
      "arn:aws:iam::aws:policy/AmazonS3FullAccess",
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    ]

    inline_policies = {}
  }
}

# -----------------------
# Lambdas (local ZIP packaging)
# -----------------------
# We mirror the runtime/handler/memory/timeout/arch and env vars exactly as shown.
# Timeout remains 3s for both (as you requested).
# X-Ray disabled for both.

lambdas = {
  external = {
    role_key         = "external" # uses iam_roles.external
    function_name    = "handleExternalUser"
    description      = "Handles /auth/send-otp and /auth/verify-otp"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/handleExternalUser/lambda_function.py"
    env_vars = {
      OTP_TABLE_NAME     = "tbi_dems_externalUserOtp_dev"
      SESSION_TABLE_NAME = "tbi_dems_externalUserSessions_dev"
      SENDER_EMAIL       = "pranjalpd33@gmail.com"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  cases = {
    role_key         = "cases" # uses iam_roles.cases
    function_name    = "manageCaseInDynamoDB"
    description      = "Handles /cases (GET/PUT/DELETE)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/manageCaseInDynamoDB/lambda_function.py"
    env_vars = {
      CASE_REGISTRY_TABLE = "tbi_dems_CaseNumberRegistry_dev"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  evidence = {
    role_key         = "evidence" # uses iam_roles.evidence
    function_name    = "getCaseEvidenceLambda"
    description      = "Handles /evidences (GET/POST/DELETE)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    package_filename = "../../modules/lambdas/functions/getCaseEvidenceLambda/lambda_function.py"
    env_vars = {
      BUCKET         = "amplify-d1hrggpw9096ii-mai-mystoragebucket472d5355-tgloq90tais4"
      EVIDENCE_TABLE = "tbi_dems_CaseEvidenceIndex_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  uploads = {
    role_key         = "uploads" # uses iam_roles.uploads
    function_name    = "multiPartUploadToS3"
    description      = "Handles POST to s3 (multi-files)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    package_filename = "../../modules/lambdas/functions/multipartUploadToS3/lambda_function.py"
    env_vars = {
      BUCKET              = "amplify-d1hrggpw9096ii-mai-mystoragebucket472d5355-tgloq90tais4"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  urls = {
    role_key         = "urls" # uses iam_roles.urls
    function_name    = "generatetePreSignedUrls"
    description      = "generates PreSigned URLs for a some time to view/download"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    package_filename = "../../modules/lambdas/functions/generatePreSignedUrl/lambda_function.py"
    env_vars = {
      BUCKET              = "amplify-d1hrggpw9096ii-mai-mystoragebucket472d5355-tgloq90tais4"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  updateCaseSizeDynamoDB = {
    role_key         = "updateCaseSizeDynamoDB"
    function_name    = "updateCaseSizeDynamoDB"
    description      = "Handles case size updates and metadata"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/updateCaseSizeDynamoDB/lambda_function.py"
    env_vars = {
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev",
      EVIDENCE_TABLE      = "tbi_dems_CaseEvidenceIndex_dev"
      OBJECT_INDEX_TABLE  = "tbi_dems_CaseObjectIndex_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  putReceivedCase = {
    role_key         = "putReceivedCase"
    function_name    = "putReceivedCase"
    description      = "Puts internally shared cases info in DDB"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/putReceivedCase/lambda_function.py"
    env_vars = {
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  getReceivedCaseByUser = {
    role_key         = "getReceivedCaseByUser"
    function_name    = "getReceivedCaseByUser"
    description      = "gets internally shared cases info from DDB"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/getReceivedCaseByUser/lambda_function.py"
    env_vars = {
      RECEIVED_CASES_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  getCognitoUsers = {
    role_key         = "getCognitoUsers"
    function_name    = "getCognitoUsers"
    description      = "Lambda to fetch and return all users in cognito pool for internal sharing drop-down list"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/getCognitoUsers/lambda_function.py"
    env_vars = {
      "USER_POOL_ID" = "us-west-2_eGiZ4E7hj"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  shareExternal = {
    role_key         = "shareExternal"
    function_name    = "shareCaseEmail"
    description      = "Lambda to share cases with external people"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/shareCaseEmail/lambda_function.py"
    env_vars = {
      "EXTERNAL_SHARE_TABLE" = "tbi_dems_ExternalShares_dev"
      "SENDER_EMAIL"         = "pranjalpd33@gmail.com"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  listS3Objs = {
    role_key         = "listS3Objs"
    function_name    = "listS3Objects"
    description      = "Lists evidence in received tab (fetched from s3 bucket)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    package_filename = "../../modules/lambdas/functions/listS3Objects/lambda_function.py"
    env_vars = {
      BUCKET              = "amplify-d1hrggpw9096ii-mai-mystoragebucket472d5355-tgloq90tais4"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  resolveAccess = {
    role_key         = "resolveAccess"
    function_name    = "resolveLinkAccess"
    description      = "resolves access to link generated by generate link for KASEWARE system"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/resolveLinkAccess/lambda_function.py"
    env_vars = {
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  createCaseLinkTrigger = {
    role_key         = "createCaseLinkTrigger"
    function_name    = "createCaseLinkTrigger"
    description      = "auth the caller via external token + verifies external users are allowed + generates a pre-signed or put zip in s3 (External Sharing)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    package_filename = "../../modules/lambdas/functions/createCaseLinkTrigger/lambda_function.py"
    env_vars = {
      BUCKET                    = "amplify-d1hrggpw9096ii-mai-mystoragebucket472d5355-tgloq90tais4"
      COGNITO_CLIENT_ID         = "2nq4si3opl431l0uc1178a3p36"
      EXTERNAL_SHARE_TABLE_NAME = "tbi_dems_ExternalShares_dev"
      SESSION_TABLE_NAME        = "tbi_dems_externalUserSessions_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  createFolder = {
    role_key         = "createFolder"
    function_name    = "createFolder"
    description      = "Checks if user is allowed to Upload or create folder in shared tab"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    package_filename = "../../modules/lambdas/functions/createFolder/lambda_function.py"
    env_vars = {
      BUCKET              = "amplify-d1hrggpw9096ii-mai-mystoragebucket472d5355-tgloq90tais4"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_dev"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  externalInfo = {
    role_key         = "externalInfo"
    function_name    = "getExternalInfo"
    description      = "Return case metadata for a given file prefix. Auth → Permissions → Extract case → Return case info"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    package_filename = "../../modules/lambdas/functions/getExternalInfo/lambda_function.py"
    env_vars = {
      CASES_TABLE           = "tbi_dems_TbiCaseRepositories_dev"
      EXTERNAL_SHARES_TABLE = "tbi_dems_ExternalShares_dev"
      SESSION_TABLE_NAME    = "tbi_dems_externalUserSessions_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  externalListObjs = {
    role_key         = "externalListObjs"
    function_name    = "externalListObjects"
    description      = "List S3 files for a shared case. Auth → Permissions → Extract case → List S3 objects"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    package_filename = "../../modules/lambdas/functions/externalListObjects/lambda_function.py"
    env_vars = {
      BUCKET_NAME               = "amplify-d1hrggpw9096ii-mai-mystoragebucket472d5355-tgloq90tais4"
      EXTERNAL_SHARE_TABLE_NAME = "tbi_dems_ExternalShares_dev"
      SESSION_TABLE_NAME        = "tbi_dems_externalUserSessions_dev"
    }
    log_retention_days = 30
    enable_xray        = false
  }


}


# ─────────────────────────────────────────────────────────────
# DYNAMODB TABLES
# PITR = Off, Streams = Off for all three
# ─────────────────────────────────────────────────────────────
dynamodb_tables = {
  case_registry = {
    name         = "CaseNumberRegistry"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "case_number", type = "S" }
    # No sort key
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl                      = { enabled = false }
    stream_enabled           = false
    # stream_view_type omitted (not needed when disabled)
  }

  tbi_case_repositories = {
    name         = "TbiCaseRepositories"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "user_name", type = "S" }
    range_key    = { name = "case_number", type = "S" }

    global_secondary_indexes = [
      {
        name            = "AccessByEmailIndex"
        hash_key        = { name = "access_email", type = "S" }
        range_key       = { name = "case_number", type = "S" }
        projection_type = "ALL"
        # non_key_attributes only if projection_type = "INCLUDE"
      }
    ]

    pitr_enabled   = false
    ttl            = { enabled = false }
    stream_enabled = false
  }

  received_cases = {
    name         = "ReceivedCases"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "receiver_user_id", type = "S" }
    range_key    = { name = "case_number", type = "S" }

    global_secondary_indexes = [
      {
        name            = "gsi1"
        hash_key        = { name = "gsi1pk", type = "S" }
        range_key       = { name = "gsi1sk", type = "S" }
        projection_type = "ALL"
      }
    ]

    pitr_enabled   = false
    ttl            = { enabled = false }
    stream_enabled = false
  }

  case_evidence_index = {
    name         = "CaseEvidenceIndex"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "PK", type = "S" }
    range_key    = { name = "SK", type = "S" }

    global_secondary_indexes = [
      # {
      #   name            = "gsi2"
      #   hash_key        = { name = "gsi2pk", type = "S" }
      #   range_key       = { name = "gsi2sk", type = "S" }
      #   projection_type = "ALL"
      # }
    ]

    pitr_enabled   = false
    ttl            = { enabled = false }
    stream_enabled = false
  }

  case_object_index = {
    name         = "CaseObjectIndex"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "object_id", type = "S" }
    # No sort key
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl                      = { enabled = false }
    stream_enabled           = false
    # stream_view_type omitted (not needed when disabled)
  }

  external_shares = {
    name                     = "ExternalShares"
    billing_mode             = "PAY_PER_REQUEST"
    hash_key                 = { name = "pk", type = "S" }
    range_key                = { name = "sk", type = "S" }
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl = {
      attribute_name = "expiresAt"
      enabled        = true
    }

    stream_enabled = false
    # stream_view_type omitted (not needed when disabled)
  }

  external_user_sessions = {
    name         = "externalUserSessions"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "accessToken", type = "S" }
    # No sort key
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl                      = { enabled = false }
    stream_enabled           = false
    # stream_view_type omitted (not needed when disabled)
  }

  external_user_otp = {
    name         = "externalUserOtp"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "sessionId", type = "S" }
    # No sort key
    global_secondary_indexes = []
    pitr_enabled             = false
    # ttl                      = { enabled = false }
    ttl = {
      attribute_name = "expiresAt"
      enabled        = true
    }
    stream_enabled = false
    # stream_view_type omitted (not needed when disabled)
  }


}

# s3_buckets = {
#   "pri-buck-1" = {
#     bucket_name = "primary-bucket"
#     versioning = false
#   }
# }
