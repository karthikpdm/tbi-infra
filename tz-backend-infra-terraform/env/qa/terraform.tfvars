# Region
region = "ap-south-1" 

#Account
account_id = "770410989764"


# Tags
tags = {
  app   = "tbi-dems"
  env   = "qa"
  owner = "infra"
}

company     = "tbi"
project     = "dems"
environment = "qa"

enable_apigw_access_logs  = true
apigw_log_retention_days  = 14

amplify_bucket_name = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
amplify_bucket_name_arn = "arn:aws:s3:::amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
transcribe_output_bucket_name = "tbi-dems-s3-transcribe-output1"
user_pool_id = "ap-south-1_yopYJAMkd"
quick_sight_embeded_user_arn = "arn:aws:quicksight:ap-south-1:770410989764:user/default/AWSReservedSSO_AWSAdministratorAccess_a34efc9c118c25be/TBI_TomB"
ses_email = "tbi.trianz.com"
# ses_email = "no-reply@tbi.trianz.com"



# --- Routes  ---
routes = [
  { method = "POST", path = "/auth/send-otp", lambda_key = "handle_external_user_lk", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/auth/verify-otp", lambda_key = "handle_external_user_lk", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "PUT", path = "/cases", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "DELETE", path = "/cases", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/uploads/{proxy+}", lambda_key = "multi_part_upload_to_s3_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/signedUrl", lambda_key = "generate_pre_signed_url_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/cases/{caseNumber}/evidence", lambda_key = "get_case_evidence_lambda_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases/{caseNumber}/evidence", lambda_key = "get_case_evidence_lambda_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "DELETE", path = "/cases/{caseNumber}/evidence", lambda_key = "get_case_evidence_lambda_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/objects/generate-link", lambda_key = "create_case_link_trigger_lk", auth = false, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/share-case-to", lambda_key = "put_received_case_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/get-received-case", lambda_key = "get_received_case_by_user_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cognito-users", lambda_key = "get_cognito_users_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/share-external", lambda_key = "share_external_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases/resolve-access", lambda_key = "resolve_access_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/create-folder", lambda_key = "create_folder_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/external-share-info", lambda_key = "external_info_lk", auth = false, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "GET", path = "/external-list-objects", lambda_key = "external_list_objs_lk", auth = false, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "GET", path = "/evidence", lambda_key = "evidence_lk", auth = true, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "PATCH", path = "/evidence", lambda_key = "evidence_lk", auth = true, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "PATCH", path = "/evidence/soft-delete", lambda_key = "soft_delete_lk", auth = true, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "GET", path = "/evidence/recycle-bin", lambda_key = "recycle_bin_lk", auth = true, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "PATCH", path = "/evidence/restore", lambda_key = "restore_lk", auth = true, timeout_ms = 3000, payload_format_version = "2.0" },
  { method = "POST", path = "/cases/{caseNumber}/evidence/transcribe", lambda_key = "start_evidence_transcribe_lk", auth = true, timeout_ms = 29000, payload_format_version = "2.0" },
  { method = "POST", path = "/cases/{caseNumber}/evidence/translate", lambda_key = "start_evidence_translate_lk", auth = true, timeout_ms = 29000, payload_format_version = "2.0" },
  { method = "GET", path = "/admin/embed-url", lambda_key = "get_quick_sight_embed_url_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases/metrics/org", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases/config", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "POST", path = "/move-evidence", lambda_key = "move_evidence_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "PATCH", path = "/cases/soft-delete", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "GET", path = "/cases/recycle-bin", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "PATCH", path = "/cases/restore", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" },
  { method = "PATCH", path = "/cases/metadata", lambda_key = "manage_cases_in_ddb_lk", auth = true, timeout_ms = 30000, payload_format_version = "2.0" }
]

# --- HTTP API name ---
api_name = "apig"

# --- CORS (exactly as your screenshot) ---
cors = {
  allow_origins     = ["*"]
  allow_headers     = ["authorization", "content-type"]
  allow_methods     = ["GET", "POST", "OPTIONS", "PUT", "DELETE", "PATCH"]
  expose_headers    = []
  allow_credentials = false
  max_age           = 0
}

# --- Authorizer (JWT) ---
cognito_user_pool_name = "amplifyAuthUserPool4BA7F805-FukEhzaUeXCi"
authorizer = {
  name            = "qa-cognito-authorizer"
  identity_source = "$request.header.Authorization"
}

# --- Stages ---
stage = "qa"

stages = {
  create_default      = true
  default_auto_deploy = true
  create_env          = true
  env_auto_deploy     = true
}



lambdas = {
  handle_external_user_lk = {
    role_key         = "handle_external_user_rk" # uses iam_roles.handle_external_user_rk 
    function_name    = "handleExternalUser"
    description      = "Handles /auth/send-otp and /auth/verify-otp"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/handleExternalUser/lambda_function.py"
    env_vars = {
      EXTERNAL_SHARE_TABLE = "tbi_dems_ExternalShares_qa"
      OTP_TABLE_NAME       = "tbi_dems_ExternalUserOtp_qa"
      SESSION_TABLE_NAME   = "tbi_dems_ExternalUserSessions_qa"
      SENDER_EMAIL         = "no-reply@tbi.trianz.com"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  manage_cases_in_ddb_lk = {
    role_key         = "manage_cases_in_ddb_rk" # uses iam_roles.manage_cases_in_ddb_rk
    function_name    = "manageCaseInDynamoDB"
    description      = "Handles /cases (GET/PUT/DELETE)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/manageCaseInDynamoDB/lambda_function.py"
    env_vars = {
      CASE_REGISTRY_TABLE = "tbi_dems_CaseNumberRegistry_qa"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_qa"
      EVIDENCE_TABLE      = "tbi_dems_EvidenceIndex_qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
      ADMIN_ROLE_NAME     = "DEM-Administrator"
      AGENT_ROLE_NAME     = "DEM-Agent"
      BUCKET              = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      SSM_PREFIX          = "/dems"
      UNAUTHORIZED_ROLE_NAME = "UNAUTHORIZED"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  multi_part_upload_to_s3_lk = {
    role_key         = "multi_part_upload_to_s3_rk" # uses iam_roles.multipartUploadToS3_rk
    function_name    = "multiPartUploadToS3"
    description      = "Handles POST to s3 (multi-files)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 600
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/multipartUploadToS3/"
    env_vars = {
      ADMIN_ROLE_NAME     = "DEM-Administrator"
      AGENT_ROLE_NAME     = "DEM-Agent"
      BUCKET              = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_qa"
      EVIDENCE_TABLE      = "tbi_dems_EvidenceIndex_qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
      UNAUTHORIZED_ROLE_NAME = "UNAUTHORIZED"
      # AWS_REGION             = "us-west-2"
      # Added: KMS key ARN for server-side encryption during multipart upload
      # Previously AES256 was used which bypasses the customer managed KMS key
      # KMS_KEY_ARN            = "PLACEHOLDER"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  generate_pre_signed_url_lk = {
    role_key         = "generate_pre_signed_url_rk" # uses iam_roles.generate_pre_signed_url_rk
    function_name    = "generatePreSignedUrl"
    description      = "generates PreSigned URLs for a some time to view/download"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 10000
    timeout          = 603
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/generatePreSignedUrl/lambda_function.py"
    env_vars = {
      ADMIN_ROLE_NAME           = "DEM-Administrator"
      BUCKET                    = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE                = "tbi_dems_TbiCaseRepositories_qa"
      EVIDENCE_TABLE            = "tbi_dems_EvidenceIndex_qa"
      EXTERNAL_SHARE_TABLE_NAME = "tbi_dems_ExternalShares_qa"
      LOG_TABLE                 = "tbi_dems_CaseEventLog_qa"
      RECEIVED_CASE_TABLE       = "tbi_dems_ReceivedCases_qa"
      SESSION_TABLE_NAME        = "tbi_dems_ExternalUserSessions_qa"
      TRANSCRIBE_BUCKET         = "tbi-dems-s3-transcribe-output1-qa"
      ZIP_JOBS_TABLE            = "tbi_dems_job_table_qa"
      ZIP_WORKER_FN             = "tbi_dems_zipFolder_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  get_case_evidence_lambda_lk = {
    role_key         = "get_case_evidence_lambda_rk" # uses iam_roles.get_case_evidence_lambda_rk
    function_name    = "getCaseEvidenceLambda"
    description      = "Handles /evidences (GET/POST/DELETE)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/getCaseEvidenceLambda/"
    env_vars = {
      ADMIN_ROLE_NAME        = "DEM-Administrator"
      AGENT_ROLE_NAME        = "DEM-Agent"
      BUCKET                 = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE             = "tbi_dems_TbiCaseRepositories_qa"
      EVIDENCE_TABLE         = "tbi_dems_EvidenceIndex_qa"
      RECEIVED_CASE_TABLE    = "tbi_dems_ReceivedCases_qa"
      UNAUTHORIZED_ROLE_NAME = "UNAUTHORIZED"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  create_case_link_trigger_lk = {
    role_key         = "create_case_link_trigger_rk"
    function_name    = "createCaseLinkTrigger"
    description      = "auth the caller via external token + verifies external users are allowed + generates a pre-signed or put zip in s3 (External Sharing)"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 10240
    timeout          = 900
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/createCaseLinkTrigger/lambda_function.py"
    env_vars = {
      BUCKET                      = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      COGNITO_CLIENT_ID           = "352pgbf0v62i5acvurk2e2t6ai"
      EVIDENCE_TABLE              = "tbi_dems_EvidenceIndex_qa"
      EXTERNAL_SHARE_TABLE_NAME   = "tbi_dems_ExternalShares_qa"
      LOG_TABLE                   = "tbi_dems_CaseEventLog_qa"
      SESSION_TABLE_NAME          = "tbi_dems_ExternalUserSessions_qa"
      TBI_CASE_REPOSITORIES_TABLE = "tbi_dems_TbiCaseRepositories_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  put_received_case_lk = {
    role_key         = "put_received_case_rk"
    function_name    = "putReceivedCase"
    description      = "Puts internally shared cases info in DDB"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/putReceivedCase/lambda_function.py"
    env_vars = {
      AGENT_ROLE_NAME     = "DEM-Agent"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  get_received_case_by_user_lk = {
    role_key         = "get_received_case_by_user_rk"
    function_name    = "getReceivedCaseByUser"
    description      = "gets internally shared cases info from DDB"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/getReceivedCaseByUser/lambda_function.py"
    env_vars = {
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
      CASE_TABLE = "tbi_dems_TbiCaseRepositories_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  get_cognito_users_lk = {
    role_key         = "get_cognito_users_rk"
    function_name    = "getCognitoUsers"
    description      = "Lambda to fetch and return all users in cognito pool for internal sharing drop-down list"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/getCognitoUsers/lambda_function.py"
    env_vars = {
      ADMIN_ROLE_NAME = "DEM-Administrator"
      AGENT_ROLE_NAME = "DEM-Agent"
      USER_POOL_ID    = "ap-south-1_yopYJAMkd"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  share_external_lk = {
    role_key         = "share_external_rk"
    function_name    = "shareCaseEmail"
    description      = "Lambda to share cases with external people"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/shareCaseEmail/lambda_function.py"
    env_vars = {
      EXTERNAL_SHARE_TABLE = "tbi_dems_ExternalShares_qa"
      SENDER_EMAIL         = "no-reply@tbi.trianz.com"
      SHARE_EXPIRY_MINUTES = 20
    }
    log_retention_days = 30
    enable_xray        = false
  }


  resolve_access_lk = {
    role_key         = "resolve_access_rk"
    function_name    = "resolveLinkAccess"
    description      = "resolves access to link generated by generate link for KASEWARE system"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/resolveLinkAccess/lambda_function.py"
    env_vars = {
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  create_folder_lk = {
    role_key         = "create_folder_rk"
    function_name    = "createFolder"
    description      = "Checks if user is allowed to Upload or create folder in shared tab"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/createFolder/"
    env_vars = {
      ADMIN_ROLE_NAME     = "DEM-Administrator"
      AGENT_ROLE_NAME     = "DEM-Agent"
      BUCKET              = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_qa"
      EVIDENCE_TABLE      = "tbi_dems_EvidenceIndex_qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
      UNAUTHORIZED_ROLE_NAME = "UNAUTHORIZED"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  external_info_lk = {
    role_key         = "external_info_rk"
    function_name    = "getExternalInfo"
    description      = "Return case metadata for a given file prefix. Auth → Permissions → Extract case → Return case info"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/getExternalInfo/lambda_function.py"
    env_vars = {
      CASES_TABLE           = "tbi_dems_TbiCaseRepositories_qa"
      EXTERNAL_SHARES_TABLE = "tbi_dems_ExternalShares_qa"
      SESSION_TABLE_NAME    = "tbi_dems_ExternalUserSessions_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  external_list_objs_lk = {
    role_key         = "external_list_objs_rk"
    function_name    = "externalListObjects"
    description      = "List S3 files for a shared case. Auth → Permissions → Extract case → List S3 objects"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/externalListObjects/lambda_function.py"
    env_vars = {
      BUCKET_NAME               = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      EVIDENCE_TABLE            = "tbi_dems_EvidenceIndex_qa"
      EXTERNAL_SHARE_TABLE_NAME = "tbi_dems_ExternalShares_qa"
      SESSION_TABLE_NAME        = "tbi_dems_ExternalUserSessions_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  update_case_size_dynamodb_lk = {
    role_key         = "update_case_size_dynamodb_rk"
    function_name    = "updateCaseSizeDynamoDB"
    description      = "Handles case size updates and metadata"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 180
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/updateCaseSizeDynamoDB/lambda_function.py"
    env_vars = {
      BUCKET_NAME         = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_qa",
      EVIDENCE_TABLE      = "tbi_dems_EvidenceIndex_qa"
      OBJECT_INDEX_TABLE  = "tbi_dems_CaseObjectIndex_qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  #After POC
  evidence_lk = {
    role_key         = "evidence_rk"
    function_name    = "evidence"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/evidence/lambda_function.py"
    env_vars = {
      ADMIN_ROLE_NAME	= "DEM-Administrator"
      AGENT_ROLE_NAME	= "DEM-Agent"
      CASE_TABLE	    = "tbi_dems_TbiCaseRepositories_qa"
      EVIDENCE_TABLE	= "tbi_dems_EvidenceIndex_qa"
      RECEIVED_CASE_TABLE	= "tbi_dems_ReceivedCases_qa"
      UNAUTHORIZED_ROLE_NAME	= "UNAUTHORIZED"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  soft_delete_lk = {
    role_key         = "soft_delete_rk"
    function_name    = "softDelete"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/softDelete/"
    env_vars = {
      EVIDENCE_TABLE = "tbi_dems_EvidenceIndex_qa"
      ADMIN_ROLE_NAME = "DEM-Administrator"
      AGENT_ROLE_NAME = "DEM-Agent"
      CASE_TABLE      = "tbi_dems_TbiCaseRepositories_qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
      UNAUTHORIZED_ROLE_NAME = "UNAUTHORIZED"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  recycle_bin_lk = {
    role_key         = "recycle_bin_rk"
    function_name    = "recycleBin"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/recycleBin/lambda_function.py"
    env_vars = {
      EVIDENCE_TABLE = "tbi_dems_EvidenceIndex_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  restore_lk = {
    role_key         = "restore_rk"
    function_name    = "restoration"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/restoration/"
    env_vars = {
      EVIDENCE_TABLE   =    "tbi_dems_EvidenceIndex_qa"
      ADMIN_ROLE_NAME  =    "DEM-Administrator"
      AGENT_ROLE_NAME  =    "DEM-Agent"
      CASE_TABLE       =    "tbi_dems_TbiCaseRepositories_qa"
      RECEIVED_CASE_TABLE  = "tbi_dems_ReceivedCases_qa"
      UNAUTHORIZED_ROLE_NAME = "UNAUTHORIZED"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  start_evidence_transcribe_lk = {
    role_key         = "start_evidence_transcribe_rk"
    function_name    = "startEvidenceTranscribe"
    description      = "starts the evidence transcribe process"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 512
    timeout          = 480 # 8 minutes
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = ["tbi-ffmpeg-layer","tbi-ffprobe-layer"]
    package_filename = "./modules/lambdas/functions/startEvidenceTranscribe/lambda_function.py"
    env_vars = {
      BUCKET                      = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE                  = "tbi_dems_TbiCaseRepositories_qa"
      # ENHANCED_SAMPLE_RATE        = "16000"
      EVIDENCE_TABLE              = "tbi_dems_EvidenceIndex_qa"
      # FFMPEG_PATH                 = "/opt/bin/ffmpeg"
      FFMPEG_PATH                 = "/opt/bin/ffmpeg"
      FFPROBE_PATH                = "/opt/bin/ffprobe"
      RECEIVED_CASE_TABLE         = "tbi_dems_ReceivedCases_qa"
      TRANSCRIBE_DATA_ROLE_ARN    = "arn:aws:iam::770410989764:role/service-role/tbi_dems_transcribe_data_access_qa--role"
      TRANSCRIBE_LANGUAGE_OPTIONS = "en-US,es-US,fr-FR,ar-SA,hi-IN"
      TRANSCRIBE_OUTPUT_BUCKET    = "tbi-dems-s3-transcribe-output1-qa"
      TRANSCRIBE_QUEUE_URL        = "https://sqs.us-west-2.amazonaws.com/770410989764/tbi_dems_sqs_transcribe_worker_queue_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  start_evidence_translate_lk = {
    role_key         = "start_evidence_translate_rk"
    function_name    = "startEvidenceTranslate"
    description      = "starts the evidence translation process"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 1024
    timeout          = 540 # 9 minutes
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = ["reportlab-pillow-py312", "tbi-pdf-fonts-layer"]
    package_filename = "./modules/lambdas/functions/startEvidenceTranslate/lambda_function.py"
    env_vars = {
      EVIDENCE_TABLE      = "tbi_dems_EvidenceIndex_qa"
      BUCKET              = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE          = "tbi_dems_TbiCaseRepositories_qa"
      OUTPUT_BUCKET       = "tbi-dems-s3-transcribe-output1-qa"
      RECEIVED_CASE_TABLE = "tbi_dems_ReceivedCases_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }


  process_evidence_transcript_lk = {
    role_key         = "process_evidence_transcript_rk"
    function_name    = "processEvidenceTranscript"
    description      = "Processes the evidence transcript"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 1024
    timeout          = 300 # 5 minutes timeout
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = ["reportlab-pillow-py312", "tbi-pdf-fonts-layer"]
    package_filename = "./modules/lambdas/functions/processEvidenceTranscript/lambda_function.py"
    env_vars = {
      EVIDENCE_TABLE = "tbi_dems_EvidenceIndex_qa"
      BUCKET         = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      OUTPUT_BUCKET  = "tbi-dems-s3-transcribe-output1-qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  pre_sign_up_lk = {
    role_key         = "pre_sign_up_rk"
    function_name    = "preSignUp"
    description      = "used in cognito for sso related auth"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/preSignUp/lambda_function.py"
    env_vars = {
      ALLOWED_EMAIL_DOMAINS = "tbidempoc.onmicrosoft.com"
      AZURE_AD_PROVIDER     = "PROVIDER-AZUREAD"
      USER_POOL_ID          = "ap-south-1_yopYJAMkd"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  post_sign_up_lk = {
    role_key         = "post_sign_up_rk"
    function_name    = "postSignUp"
    description      = "used in cognito for sso related task"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = "pri-buck-1"
    layers           = []
    package_filename = "./modules/lambdas/functions/postSignUp/lambda_function.py"
    env_vars = {
      DEFAULT_SELF_SIGNUP_GROUP = "Dem-Agent"
      USER_POOL_ID              = "ap-south-1_yopYJAMkd"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  get_quick_sight_embed_url_lk = {
    role_key           = "get_quick_sight_embed_url_rk"
    function_name      = "getQuickSightEmbedurl"
    description        = "for quick sight purpose"
    runtime            = "python3.12"
    handler            = "lambda_function.lambda_handler"
    memory_size        = 128
    timeout            = 30
    architectures      = ["x86_64"]
    bucket_key         = ""
    layers             = []
    package_filename   = "./modules/lambdas/functions/getQuickSightEmbedUrl/lambda_function.py"
    env_vars           = {
      AWS_ACCOUNT_ID   = "770410989764"
      QUICKSIGHT_DASHBOARD_ID = "tbi_dems_dashboard_live_qa"
      # QUICKSIGHT_USER_ARN     = "arn:aws:quicksight:us-west-2:770410989764:user/default/AWSReservedSSO_AdministratorAccess_d11414d4265974fc/karthik.bm@trianz.com"
      QUICKSIGHT_USER_ARN     =  "arn:aws:quicksight:us-east-1:770410989764:user/default/Karthik"
      # QUICKSIGHT_USER_ARN     = "arn:aws:quicksight:us-west-2:770410989764:user/default/srivatsavav"
      SESSION_LIFETIME_MINUTES = "60"
      QUICKSIGHT_REGION        = "us-west-2"
      ADMIN_ROLE_NAME          = "DEM-Administrator"
    }
    log_retention_days = 30
    enable_xray        = false

  }

  move_evidence_lk = {
    role_key         = "move_evidence_rk"
    function_name    = "moveEvidence"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 600
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/moveEvidence/lambda_function.py"
    env_vars = {
      ADMIN_ROLE_NAME             = "DEM-Administrator"         
      AGENT_ROLE_NAME             = "DEM-Agent"
      BUCKET_NAME                 = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      EVIDENCE_TABLE              = "tbi_dems_EvidenceIndex_qa"
      LOG_TABLE                   = "tbi_dems_CaseEventLog_qa"
      MOVE_JOBS_TABLE             = "tbi_dems_job_table_qa"
      RECEIVED_CASE_TABLE         = "tbi_dems_ReceivedCases_qa"
      TBI_CASE_REPOSITORIES_TABLE = "tbi_dems_TbiCaseRepositories_qa"
      UNAUTHORIZED_ROLE_NAME      = "UNAUTHORIZED"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  db_trigger_function_lk = {
    role_key         = "db_trigger_function_rk"
    function_name    = "dbTriggerFunction"
    description      = "all db triggers this lambda for metrics purpose"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    # memory_size      = 128
    memory_size      = 1000
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/dbTriggerFunction/lambda_function.py"
    env_vars = {
      CASE_EVIDENCE_INDEX_TABLE   = "tbi_dems_EvidenceIndex_qa"
      CASE_NUMBER_REGISTRY_TABLE  = "tbi_dems_CaseNumberRegistry_qa"
      CASE_OBJECT_INDEX_TABLE     = "tbi_dems_CaseObjectIndex_qa"
      EXTERNAL_SHARES_TABLE       = "tbi_dems_ExternalShares_qa"
      LOG_TABLE                   = "tbi_dems_CaseEventLog_qa"
      METRICS_TABLE               = "tbi_dems_AdminMetrics_qa"
      RECEIVED_CASES_TABLE        = "tbi_dems_ReceivedCases_qa"
      TBI_CASE_REPOSITORIES_TABLE = "tbi_dems_TbiCaseRepositories_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }
   
  transcribe_worker_lk = {
    role_key         = "transcribe_worker_rk"
    function_name    = "transcribeWorker"
    description      = "tiggered by a SQS queue to do re-transcribtion job for noise reduction"
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 2048
    timeout          = 600
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = ["tbi-ffmpeg-layer"]
    package_filename = "./modules/lambdas/functions/transcribeWorker/lambda_function.py"
    env_vars = {
      BUCKET = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      CASE_TABLE = "tbi_dems_TbiCaseRepositories_qa"
      ENHANCED_SAMPLE_RATE = "16000"
      EVIDENCE_TABLE       = "tbi_dems_EvidenceIndex_qa"
      FFMPEG_PATH          = "/opt/bin/ffmpeg"
      ASR_FFMPEG_FILTER    = "highpass=f=120,lowpass=f=3800,afftdn,loudnorm=I=-19:LRA=11:TP=-1.5"
      RECEIVED_CASE_TABLE  = "tbi_dems_ReceivedCases_qa"
      TRANSCRIBE_DATA_ROLE_ARN = "arn:aws:iam::770410989764:role/service-role/tbi_dems_transcribe_data_access_qa--role"
      TRANSCRIBE_LANGUAGE_OPTIONS = "en-US,es-US,fr-FR,ar-SA,hi-IN"
      TRANSCRIBE_OUTPUT_BUCKET    = "tbi-dems-s3-transcribe-output1-qa"
      TRANSCRIBE_QUEUE_URL        = "https://sqs.us-west-2.amazonaws.com/770410989764/tbi_dems_sqs_transcribe_worker_queue_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  clean_up_lk = {
    role_key         = "clean_up_rk"
    function_name    = "cleanUp"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 3
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/cleanUp/lambda_function.py"
    env_vars = {
      BUCKET = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  zip_folder_lk = {
    role_key         = "zip_folder_rk"
    function_name    = "zipFolder"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 1028
    timeout          = 900
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = ["zipstream-ng-layer"]
    package_filename = "./modules/lambdas/functions/zipFolder/lambda_function.py"
    env_vars = {
      BUCKET         = "amplify-d36c3k99sjwrpv-qa--mystoragebucket472d5355-vcbxaogzsptk"
      EVIDENCE_TABLE = "tbi_dems_EvidenceIndex_qa"
      ZIP_JOBS_TABLE = "tbi_dems_job_table_qa"
    }
    log_retention_days = 30
    enable_xray        = false
  }

  calculate_check_sum_lk = {
    role_key         = "calculate_check_sum_rk"
    function_name    = "zipFolder"
    description      = ""
    runtime          = "python3.12"
    handler          = "lambda_function.lambda_handler"
    memory_size      = 128
    timeout          = 900
    architectures    = ["x86_64"]
    bucket_key       = ""
    layers           = []
    package_filename = "./modules/lambdas/functions/calculateCheckSum/lambda_function.py"
    env_vars = {
     EVIDENCE_TABLE  = "tbi_dems_EvidenceIndex_qa"
    }
    log_retention_days = 30
    enable_xray        = false
    lambda_concurrency_limit = 20
  }


}

#after poc
# Both layers added to (processEvidenceTranscript and startEvidenceTranslate lambdas)

layers = {
  reportlab-pillow-py312 = {
    zip_path = "./modules/lambdas/layers/layerZips/reportlab-pillow-py312-v7.zip"
    runtimes = ["python3.12"]
  }


  tbi-pdf-fonts-layer = {
    zip_path = "./modules/lambdas/layers/layerZips/tbi-pdf-fonts-layer-507c8bcf-10a2-4c25-8888-34d2deb1f9c8.zip"
    runtimes = ["python3.12"]
  }

  tbi-ffmpeg-layer = {
    zip_path = "./modules/lambdas/layers/layerZips/ffmpeg-layer-e88933d6-9a58-4049-a65f-566096f6b5c5.zip"
    runtimes = ["python3.12"]
  }

  tbi-ffprobe-layer = {
    zip_path = "./modules/lambdas/layers/layerZips/ffprobe-only-84c8391e-fbea-47bb-b1a6-8703a74541ea.zip"
    runtimes = ["python3.10", "python3.11", "python3.12"]
  }

  zipstream-ng-layer = {
    zip_path = "./modules/lambdas/layers/layerZips/zipstream-layer.zip"
    runtimes = ["python3.12"]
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
    stream_enabled           = true
    stream_view_type         = "NEW_AND_OLD_IMAGES"
    # stream_view_type omitted (not needed when disabled)
  }


  tbi_case_repositories = {
  name         = "TbiCaseRepositories"
  billing_mode = "PAY_PER_REQUEST"

  hash_key  = { name = "user_name",   type = "S" }
  range_key = { name = "case_number", type = "S" }

  global_secondary_indexes = [
    {
      name            = "AccessByEmailIndex"
      hash_key        = { name = "access_email", type = "S" }
      range_key       = { name = "case_number",  type = "S" }
      projection_type = "ALL"
    },
    {
      name            = "AccessByCasenumber"
      hash_key        = { name = "case_number", type = "S" }
      projection_type = "ALL"
    }
  ]

  pitr_enabled        = false
  ttl = {
      attribute_name = "expiry_time"
      enabled        = true
    }
  stream_enabled     = true
  stream_view_type   = "NEW_AND_OLD_IMAGES"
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
    stream_enabled           = true
    stream_view_type         = "NEW_AND_OLD_IMAGES"
  }

  case_object_index = {
    name         = "CaseObjectIndex"
    billing_mode = "PAY_PER_REQUEST"
    hash_key     = { name = "object_id", type = "S" }
    # No sort key
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl                      = { enabled = false }
    stream_enabled           = true
    stream_view_type         = "NEW_AND_OLD_IMAGES"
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

    stream_enabled           = true
    stream_view_type         = "NEW_AND_OLD_IMAGES"
    # stream_view_type omitted (not needed when disabled)
  }

  external_user_sessions = {
    name         = "ExternalUserSessions"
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
    name         = "ExternalUserOtp"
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

  

  evidence_index = {
    name                     = "EvidenceIndex"
    billing_mode             = "PAY_PER_REQUEST"
    hash_key                 = { name = "case_number", type = "S" }
    range_key                = { name = "file_name_path", type = "S" }
    global_secondary_indexes = []
    global_secondary_indexes = [
      {
        name            = "gsi"
        hash_key        = { name = "user_id", type = "S" } #no Sort key
        projection_type = "ALL"
        # non_key_attributes only if projection_type = "INCLUDE"
      },

      {
        name            = "AccessByOwnerId"
        hash_key        = { name = "owner_user", type = "S" }
        projection_type = "ALL"
      }
    ]

    pitr_enabled             = false
    ttl = {
      enabled = false
    }
    stream_enabled           = true
    stream_view_type         = "NEW_AND_OLD_IMAGES"
  }

  case_event_log = {
    name                     = "CaseEventLog"
    billing_mode             = "PAY_PER_REQUEST"
    hash_key                 = { name = "case_number_pk", type = "S" }
    range_key                = { name = "event_timestamp_sk", type = "S" }
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl                      = { enabled = false }
    stream_enabled           = false
  }

  admin_metrics = {
    name                     = "AdminMetrics"
    billing_mode             = "PAY_PER_REQUEST"
    hash_key                 = { name = "pk", type = "S" }
    range_key                = { name = "sk", type = "S" }
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl                      = { enabled = false }
    stream_enabled           = false
  }

  job_table = {
    name                    = "job_table"
    billing_mode            = "PAY_PER_REQUEST"
    hash_key                = { name = "job_id", type = "S"}
    global_secondary_indexes = []
    pitr_enabled             = false
    ttl = {
      attribute_name = "expiry_time"
      enabled        = true
    }
    stream_enabled           = false
  }
}


ssm_parameters = {
  "/dems/org/divisions" = {
    description = "division dropdown"
    type        = "String"
    value       = [
      "Administrative Services Division",
      "Aviation Division",
      "Criminal Investigation Division",
      "Drug Investigation Division",
      "Forensic Services Division",
      "Medicaid Fraud Control Division",
      "Training Division",
      "Technology and Innovation Division"
    ]
  }

  "/dems/org/division/administrativeservicesdivision/units" = {
    description = "administrative service units"
    type        = "String"
    value       = ["Fiscal Services", "Protective Services"]
  }

  "/dems/org/division/aviationdivision/units" = {
    description = "aviation division units"
    type        = "String"
    value       = []
  }

  "/dems/org/division/criminalinvestigationdivision/units" = {
    description = "criminal investigation units"
    type        = "String"
    value       = [
      "West CID",
      "Middle CID",
      "East CID",
      "Upper East CID",
      "Human Trafficking",
      "Fire Investigations",
      "Victim Services",
      "Polygraph"
    ]
  }

  "/dems/org/division/druginvestigationdivision/units" = {
    description = "drug investigation units"
    type        = "String"
    value       = ["West DID", "Middle DID", "East DID", "Upper East DID"]
  }

  "/dems/org/division/forensicservicesdivision/units" = {
    description = "forensic services units"
    type        = "String"
    value       = []
  }

  "/dems/org/division/medicaidfraudcontroldivision/units" = {
    description = "medicaid fraud control units"
    type        = "String"
    value       = [
      "West MFCD",
      "Middle MFCD",
      "East MFCD",
      "MFCD Admin Support",
      "MFCD Legal"
    ]
  }

  "/dems/org/division/trainingdivision/units" = {
    description = "training division units"
    type        = "String"
    value       = []
  }

  "/dems/org/division/technologyandinnovationdivision/units" = {
    description = "technology and innovation units"
    type        = "String"
    value       = ["CIU", "CDEU", "Information Systems"]
  }

  "/dems/org/unit/fireinvestigations/squads" = {
    description = "fire investigation squads"
    type        = "String"
    value       = [
      "West Fire Investigations",
      "Middle Fire Investigations",
      "East Fire Investigations",
      "Upper East Fire Investigations"
    ]
  }

  "/dems/org/unit/westmfcd/squads" = {
    description = "west mfcd squads"
    type        = "String"
    value       = ["Memphis MFCD", "Jackson MFCD"]
  }

  "/dems/org/unit/middlemfcd/squads" = {
    description = "middle mfcd squads"
    type        = "String"
    value       = ["Nashville MFCD", "Columbia MFCD", "Cookeville MFCD"]
  }

  "/dems/org/unit/eastmfcd/squads" = {
    description = "east mfcd squads"
    type        = "String"
    value       = [
      "Knoxville MFCD",
      "Chattanooga MFCD",
      "Johnson City MFCD",
      "Morristown MFCD"
    ]
  }

  "/dems/org/unit/ciu/squads" = {
    description = "ciu squads"
    type        = "String"
    value       = [
      "Missing Persons",
      "JTTF Task Force",
      "Marshall's Task Force"
    ]
  }

  "/dems/org/unit/cdeu/squads" = {
    description = "cdeu squads"
    type        = "String"
    value       = [
      "Cybercrime Investigations Squad",
      "West and Middle Digital Forensics Squad",
      "East and Upper East Digital Forensics Squad",
      "Internet Crimes Against Children Squad",
      "Operational Technologies Squad"
    ]
  }

  "/dems/org/jurisdictions" = {
    description = "jurisdictions"
    type        = "String"
    value       = [
       
    "1st Judicial District",
    "2nd Judicial District",
    "3rd Judicial District",
    "4th Judicial District",
    "5th Judicial District",
    "6th Judicial District",
    "7th Judicial District",
    "8th Judicial District",
    "9th Judicial District",
    "10th Judicial District",
    "11th Judicial District",
    "12th Judicial District",
    "13th Judicial District",
    "14th Judicial District",
    "15th Judicial District",
    "16th Judicial District",
    "17th Judicial District",
    "18th Judicial District",
    "19th Judicial District",
    "20th Judicial District",
    "21st Judicial District",
    "22nd Judicial District",
    "23rd Judicial District",
    "24th Judicial District",
    "25th Judicial District",
    "26th Judicial District",
    "27th Judicial District",
    "28th Judicial District",
    "29th Judicial District",
    "30th Judicial District",
    "31st Judicial District",
    "32nd Judicial District"
    ]
  }
}

s3_buckets = {
  "tbi-transcribe-output1" = {
    bucket_name = "s3-transcribe-output1"
    versioning  = false
  }

  "tbi-athena-results" = {
    bucket_name = "s3-athena1"
    versioning = false
  }
}


glue_crawler_role_name = "glue_crawler_role"
glue_connection_name   = "glue_connection"
glue_crawler_name      = "glue_crawler"
glue_catalog_database_name     = "glue_catalog"


quicksight_dynamodb_table_name = "tbi_dems_CaseEventLog_qa"


athena_spill_bucket = "tbi-dems-s3-athena1-qa"
athena_spill_prefix = "tbi_dems_athena_spill"
 
athena_workgroup_name = "athena_workgroup"
athena_data_catalog_name = "athena_catalog"
athena_workgroup_results_bucket = "tbi-dems-s3-athena1-qa"
athena_workgroup_results_prefix = "tbi_dems_athena_results"


qs_dashboard_id  = "tbi_dems_dashboard_live_qa"
qs_analysis_id   = "tbi_dems_analysis_qa"
qs_dataset_caseevent_id = "tbi_caseevent_dataset_qa"
qs_dataset_caseeventlogtemp_id = "tbi_caseeventlogtemp_dataset_qa"
qs_datasource_caseeventlogtemp_id =  "tbi_caseevent_datasource_qa"
qs_datasource_caseevent_id = "tbi_caseeventlogtemp_datasource_qa"
qs_admin_group_name    = "TBI_DBMS_Group_admin_qa"
qs_readonly_group_name = "TBI_DBMS_Group_redonly_qa"
quicksight_bundle_zip      = "tbi-dems-export-27-04-26(ap-south-1-qa-9764).zip"
