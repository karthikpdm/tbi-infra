# locals {
# iam_roles = {
#   handle_external_user_rk = {
#     role_name = "handleExternalUser"
#     managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]

#     inline_policies = {
  
#   ExternalUserPolicy = {
#     statements = [
#       {
#         sid       = "CloudWatchCreateLogGroup"
#         actions   = ["logs:CreateLogGroup"]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#       },

#       {
#         sid       = "CloudWatchWriteLogs"
#         actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_handleExternalUser_${var.environment}:*"]
#       },

#       {
#         sid    = "DynamoDBOtpSessionAndShareAccess"
#         actions = [
#           "dynamodb:PutItem",
#           "dynamodb:GetItem",
#           "dynamodb:UpdateItem",
#           "dynamodb:Scan"
#         ]

#         resources = [
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserOtp_${var.environment}",
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}"
#         ]
#       },
#       {
#         sid    = "AllowSendOtpEmailViaSes"
#         actions = [
#           "ses:SendEmail",
#           "ses:SendRawEmail"
#         ]
#         resources = ["arn:aws:ses:${var.region}:${var.account_id}:identity/${var.ses_email}"]
#       }
#     ]
#   }
# }

# managed_policy_arns = []
 
# }

#   get_quick_sight_embed_url_rk = {
#     role_name = "getQuickSightEmbedUrl"
#     managed_policy_arns = [
#       "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
#       "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#     ]

#     inline_policies = {
#   quicksightLambdaPolicy = {
#     statements = [
#       {
#         sid    = "CloudWatchLogs"
#         actions = [
#           "logs:CreateLogGroup",
#           "logs:CreateLogStream",
#           "logs:PutLogEvents"
#         ]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#       },

#       {
#         sid    = "AllowQuickSightEmbedUrl"
#         actions = [
#           "quicksight:GenerateEmbedUrlForRegisteredUser",
#           "quicksight:DescribeUser"
#         ]
#         resources = ["${var.quick_sight_embeded_user_arn}"]
#       }
#     ]
#   }
# }

# managed_policy_arns = []

# }

#   manage_cases_in_ddb_rk = {
#     role_name = "manageCaseInDynamoDB"
#     managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#    inline_policies = {
#   manageCaseInDynamoDBPolicy = {
#     statements = [
#       {
#         sid    = "CloudWatchLogs"
#         actions = [
#           "logs:CreateLogGroup",
#           "logs:CreateLogStream",
#           "logs:PutLogEvents"
#         ]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_manageCaseInDynamoDB_${var.environment}:*"]
#       },

#       {
#         sid    = "DynamoDBStandardOps"
#         actions = [
#           "dynamodb:GetItem",
#           "dynamodb:Query",
#           "dynamodb:PutItem",
#           "dynamodb:DeleteItem",
#           "dynamodb:Scan",
#           "dynamodb:BatchWriteItem",
#           "dynamodb:UpdateItem",
#           "dynamodb:TransactWriteItems"
#         ]
#         resources = [
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#           # locals.ddb_arns.case_repositories,
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}",
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseNumberRegistry_${var.environment}",
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}/index/*",
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber",
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"
#         ]
#       },

#       {
#         sid       = "S3CreateCaseFolder"
#         actions   = ["s3:PutObject"]
#         resources = ["${var.amplify_bucket_name_arn}/*"]
#       },

#       {
#         sid    = "ReadConfigFromSSM"
#         actions = [
#           "ssm:GetParameter",
#           "ssm:GetParametersByPath",
#           "ssm:PutParameter"
#         ]
#         resources = ["arn:aws:ssm:${var.region}:${var.account_id}:parameter/dems/*"]
#       }
#     ]
#   }
# }

#  managed_policy_arns = []
 
# }

#   multi_part_upload_to_s3_rk = {
#     role_name = "multipartUploadToS3"
#     managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#     inline_policies = {
#   multiPartUploadToS3Policy = {
#     statements = [
#       {
#         sid    = "Statement1"
#         actions = [
#           "s3:GetObject",
#           "s3:PutObject",
#           "s3:CreateMultipartUpload",
#           "s3:CompleteMultipartUpload",
#           "s3:AbortMultipartUpload",
#           "s3:ListParts",
#           "s3:ListMultipartUploadParts",
#           "s3:ListBucketMultipartUploads",
#           "s3:UploadPart"
#         ]
#         resources = [
#           "${var.amplify_bucket_name_arn}",
#           "${var.amplify_bucket_name_arn}/private/*"
#         ]
#       },

#       {
#         sid       = "CaseAuthorizationChecks"
#         actions   = ["dynamodb:GetItem"]
#         resources = [
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
#         ]
#       },

#       {
#         sid       = "EvidenceLookup"
#         actions   = ["dynamodb:Query"]
#         resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#       },

#       {
#         sid       = "AllowCloudWatchLogsCreateGroup"
#         actions   = ["logs:CreateLogGroup"]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#       },

#       {
#         sid    = "AllowCloudWatchLogsWrite"
#         actions = [
#           "logs:CreateLogStream",
#           "logs:PutLogEvents"
#         ]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_multiPartUploadToS3_${var.environment}:*"]
#       }
#     ]
#   }
# }
#  managed_policy_arns = []
# }

# #   generate_pre_signed_url_rk = {
# #     role_name = "generatePreSignedUrl"
# #     inline_policies = {
# #   generatePreSignedUrlPolicy = {
# #     statements = [
# #       {
# #         sid       = "CloudWatchLogsAccess"
# #         actions   = ["logs:CreateLogGroup"]
# #         resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
# #       },

# #       {
# #         sid    = "CloudWatchLogsWrite"
# #         actions = [
# #           "logs:CreateLogStream",
# #           "logs:PutLogEvents"
# #         ]
# #         resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_generatePreSignedUrl_${var.environment}:*"]
# #       },

# #       {
# #         sid       = "ResolveEvidenceIndex"
# #         actions   = ["dynamodb:GetItem","dynamodb:Query"]
# #         resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
# #       },

# #       {
# #         sid    = "CasePermissionCheck"
# #         actions = ["dynamodb:GetItem"]
# #         resources = [
# #           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
# #           "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
# #         ]
# #       },

# #       {
# #         sid       = "ReadCaseMetadataForAuditLogs"
# #         actions   = ["dynamodb:GetItem"]
# #         resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
# #       },

# #       {
# #         sid       = "WriteAuditLogs"
# #         actions   = ["dynamodb:PutItem"]
# #         resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"]
# #       },

# #       {
# #         sid    = "AllowPresignedUrlObjectAccess"
# #         actions = ["s3:GetObject"]
# #         resources = [
# #           "${var.amplify_bucket_name_arn}/private/*",
# #           "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"
# #         ]
# #       }
# #     ]
# #   }
# # }

# # managed_policy_arns = [] 
# # }


#     generate_pre_signed_url_rk = {
#       role_name = "generatePreSignedUrl"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         WaiterCombinedPolicy = {
#           statements = [
#             {
#             sid = "InvokeZipWorker"
#             actions = [
#               "lambda:InvokeFunction"
#             ]

#             resources = [
#               "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_zipFolder_${var.environment}"
#             ]
#             },

#         {
#           sid = "WaiterJobsTable"
#           actions = [
#             "dynamodb:PutItem",
#             "dynamodb:GetItem",
#             "dynamodb:UpdateItem"
#           ]
#           resources = [
#             "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
#           ]
#         },
#         {
#           sid = "WaiterKMSDecrypt"
#           actions = [
#             "kms:Decrypt"
#           ]
#           resources = [
#             "arn:aws:kms:${var.region}:${var.account_id}:key/aebb6e38-723a-4580-ad50-9fdb088d400a"
#           ]
#         },
#         {
#           sid = "WaiterReadZips"
#           actions = [
#             "s3:GetObject"
#           ]
#           resources = [
#             "arn:aws:s3:::${var.amplify_bucket_name}/zips/*"
#           ]
#         }]
#         }

#         generatePreSignedUrlPolicy = {
#           statements = [
#             {
#               sid       = "CloudWatchLogsAccess"
#               actions   = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid    = "CloudWatchLogsWrite"
#               actions = [
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_generatePreSignedUrl_${var.environment}:*"]
#             },
#             {
#               sid       = "ResolveEvidenceIndex"
#               actions   = ["dynamodb:GetItem", "dynamodb:Query"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             },
#             {
#               sid    = "CasePermissionCheck"
#               actions = ["dynamodb:GetItem"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
#               ]
#             },
#             {
#               sid       = "ReadCaseMetadataForAuditLogs"
#               actions   = ["dynamodb:GetItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
#             },
#             {
#               sid       = "WriteAuditLogs"
#               actions   = ["dynamodb:PutItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"]
#             },
#             {
#               sid    = "AllowPresignedUrlObjectAccess"
#               actions = ["s3:GetObject"]
#               resources = [
#                 "${var.amplify_bucket_name_arn}/private/*",
#                 "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"
#               ]
#             }
#           ]
#         }
#       }
#     }

#   get_case_evidence_lambda_rk = {
#     role_name = "getCaseEvidenceLambda"
#     managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#     inline_policies = {
#   getCaseEvidenceLambdaPolicy = {
#     statements = [
#       {
#         sid       = "CloudWatchLogsAccess"
#         actions   = ["logs:CreateLogGroup"]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#       },

#       {
#         sid    = "CloudWatchLogsWrite"
#         actions = [
#           "logs:CreateLogStream",
#           "logs:PutLogEvents"
#         ]
#         resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getCaseEvidenceLambda_${var.environment}:*"]
#       },

#       {
#         sid    = "CaseEvidenceTableReadWrite"
#         actions = [
#           "dynamodb:Query",
#           "dynamodb:PutItem",
#           "dynamodb:UpdateItem",
#           "dynamodb:DeleteItem",
#           "dynamodb:BatchWriteItem"
#         ]
#         resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"]
#       },

#       {
#         sid = "CaseRepositoryUpdateAndGet"
#         actions = [
#           "dynamodb:UpdateItem",
#           "dynamodb:GetItem"
#         ]
#         resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
#       },

#       {
#         sid    = "AllowEvidenceDeletionFromS3"
#         actions = [
#           "s3:DeleteObject",
#           "s3:DeleteObjectVersion"
#         ]
#         resources = ["${var.amplify_bucket_name_arn}/*"]
#       }
#     ]
#   }
# }
# # managed_policy_arns = []

# }


#    create_case_link_trigger_rk = {
#       role_name = "createCaseLinkTrigger"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         downloadEvidencePolicy = {
#           statements = [
#             {
#               sid       = "AllowListBucketForSpecificFolders"
#               actions   = ["s3:ListBucket"]
#               resources = ["${var.amplify_bucket_name_arn}"]
#               condition = {
#                 StringLike = {
#                   "s3:prefix" = ["private/*", "temp-zips/*"]
#                 }
#               }
#             },
#             {
#               sid       = "AllowReadUserPrivateObjects"
#               actions   = ["s3:GetObject"]
#               resources = ["${var.amplify_bucket_name_arn}/private/*"]
#             },
#             {
#               sid       = "AllowWriteZipObjects"
#               actions   = ["s3:GetObject", "s3:PutObject"]
#               resources = ["${var.amplify_bucket_name_arn}/temp-zips/*"]
#             },
#             {
#               sid     = "AllowDynamoDBReadsForLambda"
#               actions = ["dynamodb:GetItem", "dynamodb:Query"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"
#               ]
#             },
#             {
#               sid       = "AllowDynamoDBLogWrites"
#               actions   = ["dynamodb:PutItem", "dynamodb:GetItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/*"]
#             },
#             {
#               sid     = "AllowLambdaCloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["*"]
#             }
#           ]
#         }
#       }
#     }



#     put_received_case_rk = {
#       role_name = "putReceivedCase"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         receiveCasesProcessorPolicy = {
#           statements = [
#             {
#               sid    = "CloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid       = "ReceivedCasesTableAccess"
#               actions   = ["dynamodb:BatchWriteItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
#             },
#             {
#               sid    = "CaseRepoTableAccess"
#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:UpdateItem"
#               ]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
#             }
#           ]
#         }
#       }
#     }

#     get_received_case_by_user_rk = {
#       role_name = "getReceivedCaseByUser"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         getReceivedCaseByUserPolicy = {
#           statements = [
#             {
#               sid       = "AllowCloudWatchLogGroup"
#               actions   = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid    = "AllowCloudWatchLogWrite"
#               actions = [
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getReceivedCaseByUser_${var.environment}:*"]
#             },
#             {
#               sid    = "AllowReadReceivedCases"
#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:Query"
#               ]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
#             },
#             {
#               sid    = "AllowReadCaseRepository"
#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:Query",
#                 "dynamodb:BatchGetItem"
#               ]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
#             }
#           ]
#         }
#       }
#     }

#     get_cognito_users_rk = {
#       role_name = "getCognitoUsers"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         getCognitoUsersPolicy = {
#           statements = [
#             {
#               sid    = "CognitoUserReadAccess"
#               actions = [
#                 "cognito-idp:ListUsers",
#                 "cognito-idp:AdminListGroupsForUser"
#               ]
#               resources = ["arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${var.user_pool_id}"]
#             },
#             {
#               sid    = "LambdaCloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getCognitoUsers_${var.environment}:*"]
#             }
#           ]
#         }
#       }
#     }

#     share_external_rk = {
#       role_name = "shareCaseEmail"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         shareEvidencePolicy = {
#           statements = [
#             {
#               sid    = "CloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid       = "StoreExternalShareRecord"
#               actions   = ["dynamodb:PutItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}"]
#             },
#             {
#               sid    = "SendShareEmailViaSES"
#               actions = [
#                 "ses:SendEmail",
#                 "ses:SendRawEmail"
#               ]
#               resources = ["arn:aws:ses:${var.region}:${var.account_id}:identity/${var.ses_email}"]
#             }
#           ]
#         }
#       }
#     }

#     resolve_access_rk = {
#       role_name = "resolveLinkAccess"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         caseOwnershipCheckPolicy = {
#           statements = [
#             {
#               sid    = "AllowCaseOwnershipCheck"
#               actions = ["dynamodb:GetItem"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
#               ]
#             },
#             {
#               sid    = "AllowLambdaLogging"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             }
#           ]
#         }
#       }
#     }


#     create_folder_rk = {
#       role_name = "createFolder"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         createFolderPolicy = {
#           statements = [
#             {
#               sid       = "AllowCreateFolderInS3"
#               actions   = ["s3:PutObject"]
#               resources = ["${var.amplify_bucket_name_arn}/*"]
#             },
#             {
#               sid    = "AllowDynamoDBCaseTablesAccess"
#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:PutItem",
#                 "dynamodb:Query"
#               ]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
#               ]
#             },
#             {
#               sid       = "CreateCloudWatchLogGroup"
#               actions   = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid    = "WriteLambdaLogs"
#               actions = [
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_createFolder_${var.environment}:*"]
#             }
#           ]
#         }
#       }
#     }

#     external_info_rk = {
#       role_name = "getExternalInfo"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         getExternalInfoPolicy = {
#           statements = [
#             {
#               sid       = "CloudWatchCreateLogGroup"
#               actions   = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid    = "CloudWatchWriteLogs"
#               actions = [
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getExternalInfo_${var.environment}:*"]
#             },
#             {
#               sid    = "ReadExternalSessionAndCaseData"
#               actions = ["dynamodb:GetItem"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/Tbi_dems_CaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"
#               ]
#             }
#           ]
#         }
#       }
#     }

#     external_list_objs_rk = {
#       role_name = "externalListOjects"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         externalListObjectsPolicy = {
#           statements = [
#             {
#               sid     = "AllowReadAccessToSessionAndShareTables"
#               actions = ["dynamodb:GetItem"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}"
#               ]
#             },
#             {
#               sid     = "AllowQueryEvidenceTable"
#               actions = ["dynamodb:Query"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             },
#             {
#               sid     = "CreateCloudWatchLogGroup"
#               actions = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid = "WriteLambdaLogs"
#               actions = [
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_externalListObjects_${var.environment}:*"]
#             }
#           ]
#         }
#       }
#     }


#     update_case_size_dynamodb_rk = {
#       role_name = "updateCaseSizeDynamoDB"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         externalObjectWritePolicy = {
#           statements = [
#             {
#               sid     = "AllowReadS3ObjectMetadata"
#               actions = ["s3:GetObject"]
#               resources = ["${var.amplify_bucket_name_arn}/*"]
#             },
#             {
#               sid = "AllowEvidenceTableReadWrite"
#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:PutItem",
#                 "dynamodb:UpdateItem"
#               ]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             },
#             {
#               sid     = "AllowCaseTableUpdates"
#               actions = ["dynamodb:UpdateItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
#             },
#             {
#               sid = "AllowObjectIndexReadWrite"
#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:PutItem",
#                 "dynamodb:UpdateItem"
#               ]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseObjectIndex_${var.environment}"]
#             },
#             {
#               sid     = "AllowResolveOwnerFromReceivedCases"
#               actions = ["dynamodb:GetItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
#             },
#             {
#               sid = "AllowCloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             }
#           ]
#         }
#       }
#     }

  

#     evidence_rk = {
#       role_name = "evidence"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         evidenceQueryPolicy = {
#           statements = [
#             {
#               sid     = "CloudWatchCreateLogGroup"
#               actions = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid = "CloudWatchWriteLogs"
#               actions = [
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_evidence_${var.environment}:*"]
#             },
#             {
#               sid     = "QueryEvidenceTableAndGSI"
#               actions = ["dynamodb:Query"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/*"
#               ]
#             },
#             {
#               sid     = "ValidateCaseOwnershipAndReceiverAccess"
#               actions = ["dynamodb:GetItem"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
#               ]
#             }
#           ]
#         }
#       }
#     }

#     soft_delete_rk = {
#       role_name = "softDelete"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         evidenceSoftDeletePolicy = {
#           statements = [
#             {
#               sid = "CloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid = "SoftDeleteEvidenceItems"
#               actions = [
#                 "dynamodb:UpdateItem",
#                 "dynamodb:Query",
#                 "dynamodb:GetItem"
#               ]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/gsi"
#               ]
#             }
#           ]
#         }
#       }
#     }

#     recycle_bin_rk = {
#       role_name = "recyleBin"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         evidenceRecycleBinQueryPolicy = {
#           statements = [
#             {
#               sid = "CloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid     = "QueryEvidenceRecycleBin"
#               actions = ["dynamodb:Query"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/gsi",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/AccessByOwnerId"
#               ]
#             }
#           ]
#         }
#       }
#     }

#     restore_rk = {
#       role_name = "restoration"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         evidenceRestorePolicy = {
#           statements = [
#             {
#               sid     = "AllowEvidenceRestorationUpdates"
#               actions = ["dynamodb:UpdateItem", "dynamodb:GetItem"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
#               ]
#             },
#             {
#               sid     = "DdbScanAndQueryOperation"
#               actions = ["dynamodb:Scan", "dynamodb:Query"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/gsi",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
#               ]
#             },
#             {
#               sid = "AllowLambdaCloudWatchLogs"
#               actions = [
#                 "logs:CreateLogGroup",
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             }
#           ]
#         }
#       }
#     }

#     start_evidence_translate_rk = {
#       role_name = "startEvidenceTranslate"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         cloudwatch_log_for_translate = {
#           statements = [
#             {
#               sid       = "CreateLogGroup"
#               actions   = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
#             {
#               sid = "CreateLogStreamAndPutEvents"
#               actions = [
#                 "logs:CreateLogStream",
#                 "logs:PutLogEvents"
#               ]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_startEvidenceTranslate_${var.environment}:*"]
#             }
#           ]
#         }
#         startEvidenceTranslate_inline_policy = {
#           statements = [
#             {
#               sid = "EvidenceIndexAccess"
#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:Query",
#                 "dynamodb:UpdateItem",
#                 "dynamodb:PutItem"
#               ]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             },
#             {
#               sid     = "CasePermissionCheck"
#               actions = ["dynamodb:GetItem"]
#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
#               ]
#             },
#             {
#               sid       = "ReadFromAmplifyBucket"
#               actions   = ["s3:GetObject"]
#               resources = ["${var.amplify_bucket_name_arn}/private/*"]
#             },
#             {
#               sid = "ReadWriteOutputBucket"
#               actions = [
#                 "s3:GetObject",
#                 "s3:PutObject"
#               ]
#               resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
#             },
#             {
#               sid       = "TranslateText"
#               actions   = ["translate:TranslateText"]
#               resources = ["*"]
#             },
#             {
#               sid     = "TextractOCR"
#               actions = ["textract:DetectDocumentText", "textract:StartDocumentTextDetection", "textract:GetDocumentTextDetection"]
#               resources = ["*"]
#             },
#             {
#               sid     = "AllowComprehendLanguageDetectForTranslateAuto"
#               actions = ["comprehend:DetectDominantLanguage"]
#               resources = ["*"]
#             },
#             {
#               sid       = "WriteTranslationPdfToAmplifyBucket"
#               actions   = ["s3:PutObject"]
#               resources = ["${var.amplify_bucket_name_arn}/private/*"]
#             }
#           ]
#         }
#         # s3_policy = {
#         #   statements = [
#         #     {
#         #       sid       = "satement1"
#         #       actions   = ["s3:*"]
#         #       resources = ["*"]
#         #     }
#         #   ]
#         # }

#         # WITH this scoped policy:
# s3_policy = {
#   statements = [
#     {
#       sid = "AllowTranslateS3Access"
#       actions = [
#         "s3:GetObject",
#         "s3:PutObject"
#       ]
#       # Scoped to only the buckets this Lambda actually needs
#       resources = [
#         "${var.amplify_bucket_name_arn}/private/*",
#         "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"
#       ]
#     }
#   ]
# }


#       }
#     }

#     transcribe_worker_rk = {
#       role_name = "transcribeWorker"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         transcribeWorker-rolePolicy = {
#           statements = [
#             {
#               sid     = "ReadAmplifyPrivateEvidenceObjects"
#               actions = ["s3:GetObject", "s3:PutObject"]
#               resources = ["${var.amplify_bucket_name_arn}/private/*"]
#             },
#             {
#               sid     = "ListAmplifyPrivatePrefixOptional"
#               actions = ["s3:ListBucket", "s3:PutObject"]
#               resources = ["${var.amplify_bucket_name_arn}"]
#               condition = {
#                 StringLike = {
#                   "s3:prefix" = ["private/*"]
#                 }
#               }
#             },
#             {
#               sid     = "WriteCleanedAudioToOutputBucketDerivedPrefix"
#               actions = ["s3:PutObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts", "s3:ListBucketMultipartUploads"]
#               resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
#             },
#             {
#               sid     = "ListOutputBucketDerivedPrefixOptional"
#               actions = ["s3:ListBucket"]
#               resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}"]
#               condition = {
#                 StringLike = {
#                   "s3:prefix" = ["derived/*"]
#                 }
#               }
#             },
#             {
#               sid     = "StartTranscribeJobs"
#               actions = ["transcribe:StartTranscriptionJob", "transcribe:GetTranscriptionJob"]
#               resources = ["*"]
#             },
#             {
#               sid     = "DynamoDbEvidenceReadWrite"
#               actions = ["dynamodb:GetItem", "dynamodb:UpdateItem", "dynamodb:Query"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             },
#             {
#               sid     = "AllowLambdaPollFromSqs"
#               actions = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ChangeMessageVisibility"]
#               resources = ["arn:aws:sqs:${var.region}:${var.account_id}:tbi_dems_sqs_transcribe_worker_queue_${var.environment}"]
#             },
#             {
#               sid     = "AllowPassDataAccessRoleToTranscribe"
#               actions = ["iam:PassRole"]
#               resources = [
#                 "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_startEvidenceTranscribe_${var.environment}--role",
#                 "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribe_data_access_${var.environment}--role"
#               ]
#               condition = {
#                 StringEquals = {
#                   "iam:PassedToService" = ["transcribe.amazonaws.com"]
#                 }
#               }
#             }
#           ]
#         }
#       }
#     }


#     start_evidence_transcribe_rk = {
#       role_name = "startEvidenceTranscribe"
 
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
#         # "arn:aws:iam::aws:policy/CloudWatchEventsFullAccess",
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
 
#       inline_policies = {
#         AllowPassRoleToTranscribe = {
#           statements = [
#             {
#               sid       = "AllowPassRoleToTranscribeOnly"
#               actions   = ["iam:PassRole"]
#               resources = ["arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribe_data_access_role_${var.environment}--role"]
#               condition = {
#                 StringEquals = {
#                   "iam:PassedToService" = ["transcribe.amazonaws.com"]
#                 }
#               }
#             }
#           ]
#         }
#         cloudwatch_logs_policy_for_lambda = {
#           statements = [
#             {
#               sid       = "statement1"
#               actions   = ["logs:CreateLogGroup"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
#             },
 
#             {
#               sid       = "statement2"
#               actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
#               resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_startEvidenceTranscribe_${var.environment}:*"]
#             }
#           ]
#         }
 
#         startEvidenceTranscribe_inline_policy = {
#           statements = [
#             {
#               sid       = "EvidenceIndexReadWrite"
#               actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             },
 
#             {
#               sid     = "CasePermissionCheck"
#               actions = ["dynamodb:GetItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#               "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
#             },
 
#             {
#               sid = "StartTranscribeJob"
#               actions = ["transcribe:StartTranscriptionJob",
#               "transcribe:GetTranscriptionJob"]
#               resources = ["*"]
#             },
 
#             # {
#             #   sid       = "AllowPassTranscribeRole"
#             #   actions   = ["iam:PassRole"]
#             #   resources = ["arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribe_data_access_role_${var.environment}--role"]
#             # },
 
#             {
#               sid       = "AllowReadAmplifyPrivateObjects"
#               actions   = ["s3:GetObject"]
#               resources = ["${var.amplify_bucket_name_arn}/private/*"]
#             },
 
#             {
#               sid       = "AllowListAmplifyBucketForDebug"
#               actions   = ["s3:ListBucket"]
#               resources = ["${var.amplify_bucket_name_arn}"]
#               condition = {
#                 StringLike = {
#                   "s3:prefix" = ["private/*"]
#                 }
#               }
#             },
 
#             {
#               sid = "AllowWriteCleanedAudioToOutputBucket"
#               actions = ["s3:PutObject",
#                 "s3:AbortMultipartUpload",
#                 "s3:ListBucketMultipartUploads",
#               "s3:ListMultipartUploadParts"]
#               resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
#             },
 
#             {
#               sid       = "AllowListOutputBucketForMultipart"
#               actions   = ["s3:ListBucket"]
#               resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}"]
#               condition = {
#                 StringLike = {
#                   "s3:prefix" = ["derived/*"]
#                 }
#               }
#             },
 
#             {
#               sid       = "SqsSendMessageToTranscribeQueue"
#               actions   = ["sqs:SendMessage"]
#               resources = ["arn:aws:sqs:${var.region}:${var.account_id}:tbi_dems_sqs_transcribe_worker_queue_${var.environment}"]
#             },
 
#             {
#               sid       = "DynamoDbEvidenceUpdate"
#               actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             },
 
#             {
#               sid       = "DynamoDbEvidenceQueryCasePartitionIfNeeded"
#               actions   = ["dynamodb:Query"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#             }

#             # {
#             #  sid     = "KMSDecryptForTranscribe"
#             #  actions = [
#             #             "kms:Decrypt",
#             #             "kms:Encrypt",
#             #             "kms:GenerateDataKey",
#             #             "kms:DescribeKey"
#             #            ]
#             # resources = [*]
#             # # resources = [var.s3_kms_key_arn]
#             # condition = null
#             # }
#           ]
#         }
#       }
#     }
#   process_evidence_transcript_rk = {
#     role_name           = "processEvidenceTranscript"
#     managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"]
#     inline_policies = {
#       processEvidenceTranscript_inline_policy = {
#         statements = [
#           {
#             sid       = "ReadTranscribeJson"
#             actions   = ["s3:GetObject"]
#             resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
#           },

#           {
#             sid       = "WriteTxtToOutputBucket"
#             actions   = ["s3:PutObject"]
#             resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
#           },

#           {
#             sid       = "WritePdfToAmplifyBucket"
#             actions   = ["s3:PutObject"]
#             resources = ["${var.amplify_bucket_name_arn}/private/*"]
#           },

#           {
#             sid       = "EvidenceIndexQueryUpdate"
#             actions   = ["dynamodb:Query", "dynamodb:UpdateItem", "dynamodb:PutItem"]
#             resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
#           }
#         ]
#       }
#     }
#   }

#   transcribe_data_access_rk = {
#     role_name           = "transcribe_data_access"
#     assume_services     = ["transcribe.amazonaws.com"]  # fixed
#     managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]

#     inline_policies = {
#       transcribe_put_get_s3 = {
#         statements = [
#           {
#             sid       = "ReadInputMediaFromAmplifyBucket"
#             actions   = ["s3:GetObject"]
#             resources = ["${var.amplify_bucket_name_arn}/private/*"]
#           },

#           {
#             sid = "WriteAndReadOutputsInTbiTranscribeOutputBucket"
#             actions = [
#               "s3:PutObject",
#               "s3:PutObjectAcl",
#               "s3:GetObject"
#             ]
#             resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
#           },

#           {
#             sid     = "BucketLocationChecks"
#             actions = ["s3:GetBucketLocation"]
#             resources = [
#               "${var.amplify_bucket_name_arn}",
#               "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}"
#             ]
#           }
#         ]
#       }
#     }
#   }

#   pre_sign_up_rk = {
#     role_name = "preSignUp"
#     managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
    
# inline_policies = {
#     cognitoPreSignupPolicy = {
#       statements = [

#         {
#           sid = "CloudWatchLogs"
#           actions = [
#             "logs:CreateLogGroup",
#             "logs:CreateLogStream",
#             "logs:PutLogEvents"
#           ]
#           resources = [
#             "arn:aws:logs:${var.region}:${var.account_id}:*"
#           ]
#         },

#         {
#           sid = "PreSignupCognitoAccess"
#           actions = [
#             "cognito-idp:ListUsers",
#             "cognito-idp:AdminLinkProviderForUser"
#           ]
#           resources = [
#             "arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${var.user_pool_id}"
#           ]
#         }
#       ]
#     }
#   }

#   managed_policy_arns = []
#   }

#   post_sign_up_rk = {
#     role_name = "postSignUp"
#     managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
# inline_policies = {
#     cognitoPostSignupPolicy = {
#       statements = [

#         {
#           sid = "CloudWatchLogs"
#           actions = [
#             "logs:CreateLogGroup",
#             "logs:CreateLogStream",
#             "logs:PutLogEvents"
#           ]
#           resources = [
#             "arn:aws:logs:${var.region}:${var.account_id}:*"
#           ]
#         },

#         {
#           sid     = "AllowPostSignupGroupAssignment"
#           actions = ["cognito-idp:AdminAddUserToGroup"]
#           resources = [
#             "arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${var.user_pool_id}"
#           ]
#         }
#       ]
#     }
#   }

#   managed_policy_arns = []
#   }

#     move_evidence_rk = {
#       role_name = "moveEvidence"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#       move_job_policy = {
#       statements = [
#         {
#           sid = "MoveJobsTableAccess"

#           actions = [
#             "dynamodb:GetItem",
#             "dynamodb:PutItem",
#             "dynamodb:UpdateItem",
#             "dynamodb:DeleteItem",
#             "dynamodb:Query",
#             "dynamodb:Scan"
#           ]

#           resources = [
#             "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
#           ]
#         },
#         {
#           sid = "LambdaSelfInvoke"

#           actions = [
#             "lambda:InvokeFunction"
#           ]

#           resources = [
#             "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_moveEvidence_${var.environment}"
#           ]
#         },
#         {
#           sid = "DynamoDBCaseRepositoryQuery"

#           actions = [
#             "dynamodb:Query"
#           ]

#           resources = [
#             "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/*"
#           ]
#         }
#       ]
# }

# moveEvidencePolicy = {
#   statements = [
#     {
#       sid = "AllowEvidenceIndexQuery"

#       actions = [
#         "dynamodb:Query"
#       ]

#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/*"
#       ]
#     },

#     {
#       sid = "AllowCaseRepositoryQuery"

#       actions = [
#         "dynamodb:Query"
#       ]

#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
#       ]
#     },

#     {
#       sid = "CloudWatchLogsAccess"

#       actions = [
#         "logs:CreateLogGroup",
#         "logs:CreateLogStream",
#         "logs:PutLogEvents"
#       ]

#       resources = [
#         "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_moveEvidence_${var.environment}:*"
#       ]
#     },

#     {
#       sid = "S3MoveEvidenceObjects"

#       actions = [
#         "s3:GetObject",
#         "s3:PutObject",
#         "s3:DeleteObject"
#       ]

#       resources = [
#         "${var.amplify_bucket_name_arn}/*"
#       ]
#     },

#     {
#       sid = "DynamoDBEvidenceRecords"

#       actions = [
#         "dynamodb:GetItem",
#         "dynamodb:PutItem",
#         "dynamodb:DeleteItem"
#       ]

#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"
#       ]
#     },

#     {
#       sid = "DynamoDBReadCaseDetails"

#       actions = [
#         "dynamodb:GetItem"
#       ]

#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"
#       ]
#     },

#     {
#       sid = "DynamoDBWriteAuditLogs"

#       actions = [
#         "dynamodb:PutItem"
#       ]

#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"
#       ]
#     }
#   ]
# }
# }
# }
  

#     db_trigger_function_rk = {
#       role_name = "dbTriggerFunction"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
 
# #       inline_policies = {
# #         db_policy = {
# #   statements = [
# #     {
# #       sid = "LogTableWrite"
 
# #       actions = [
# #         "dynamodb:PutItem"
# #       ]
 
# #       resources = [
# #         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"
# #       ]
# #     },
 
# #     {
# #       sid = "CaseRepositoryRead"
 
# #       actions = [
# #         "dynamodb:GetItem",
# #         "dynamodb:Query"
# #       ]
 
# #       resources = [
# #         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
# #         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
# #       ]
# #     },
 
# #     {
# #       sid = "DynamoDBStreamsRead"
 
# #       actions = [
# #         "dynamodb:DescribeStream",
# #         "dynamodb:GetRecords",
# #         "dynamodb:GetShardIterator",
# #         "dynamodb:ListStreams"
# #       ]

# #       resources = ["*"]
 
# #       # resources = [
# #       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/stream/*",
# #       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/stream/*",
# #       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}/stream/*",
# #       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}/stream/*"
# #       # ]
# #     }
# #   ]
# # }
# #       }
# #     }

#    inline_policies = {
#       db_policy = {
#   statements = [
#     {
#       sid = "LogTableWrite"
 
#       actions = [
#         "dynamodb:PutItem"
#       ]
 
#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"
#       ]
#     },
 
#     {
#       sid = "CaseRepositoryRead"
 
#       actions = [
#         "dynamodb:GetItem",
#         "dynamodb:Query"
#       ]
 
#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
#       ]
#     },
 
#     {
#       sid = "DynamoDBStreamsRead"
 
#       actions = [
#         "dynamodb:DescribeStream",
#         "dynamodb:GetRecords",
#         "dynamodb:GetShardIterator",
#         "dynamodb:ListStreams"
#       ]
 
#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/stream/*",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/stream/*",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}/stream/*",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}/stream/*",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseNumberRegistry_${var.environment}/stream/*",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseObjectIndex_${var.environment}/stream/*"
#       ]
#     }
#   ]
# }
#     }
#   }

#     clean_up_rk = {
#       role_name = "cleanUp"
#       managed_policy_arns = [
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
#         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]
#       inline_policies = {
#         cleanup = {
#           statements = [
#             {
#               sid       = "statement1"
#               actions   = ["s3:DeleteObject"]
#               resources = ["${var.amplify_bucket_name_arn}/*"]
#             },
#             {
#               sid     = "statement2"
#               actions = ["dynamodb:GetRecords", "dynamodb:GetShardIterator", "dynamodb:DescribeStream", "dynamodb:ListStreams"]
#               resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/stream/*"]
#             }
#           ]
#         }
#       }
#     }

#     zip_folder_rk = {
#       role_name = "zipFolder"
#       managed_policy_arns = [
#          "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
#          "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
#       ]

#       inline_policies = {
#         ZipFolderCombinedPolicy = {
#           statements = [
#             {
#               sid = "ZipFolderS3Access"

#               actions = [
#                 "s3:GetObject",
#                 "s3:PutObject",
#                 "s3:ListBucket",
#                 "s3:AbortMultipartUpload",
#                 "s3:ListMultipartUploadParts"
#               ]

#               resources = [
#                 "arn:aws:s3:::${var.amplify_bucket_name}",
#                 "arn:aws:s3:::${var.amplify_bucket_name}/*"
#               ]
#             },
            
#             {
#               sid = "ZipFolderKMS"

#               actions = [
#                 "kms:Decrypt",
#                 "kms:GenerateDataKey"
#               ]

#               resources = [
#                 "arn:aws:kms:${var.region}:${var.account_id}:key/aebb6e38-723a-4580-ad50-9fdb088d400a"
#               ]
#             },

#             {
#               sid = "ZipFolderJobsTable"

#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:PutItem",
#                 "dynamodb:UpdateItem"
#               ]

#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
#               ]
#             },
            
#             {
#               sid = "ZipFolderEvidenceRead"

#               actions = [
#                 "dynamodb:GetItem",
#                 "dynamodb:Query"
#               ]

#               resources = [
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
#                 "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/*"
#               ]
#             }
#         ]
#       }

#       MoveJobPolicy = {
#   statements = [
#     {
#       sid = "MoveJobsTableAccess"

#       actions = [
#         "dynamodb:GetItem",
#         "dynamodb:PutItem",
#         "dynamodb:UpdateItem"
#       ]

#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
#       ]
#     },

#     {
#       sid = "LambdaSelfInvoke"

#       actions = [
#         "lambda:InvokeFunction"
#       ]

#       resources = [
#         "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_moveEvidence_${var.environment}"
#       ]
#     },

#     {
#       sid = "DynamoDBCaseRepositoryQuery"

#       actions = [
#         "dynamodb:Query"
#       ]

#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/*"
#       ]
#     }
#   ]
# }
#     }
#     }
#   }
# }



locals {
  iam_roles = {
    handle_external_user_rk = {
      role_name = "handleExternalUser"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        ExternalUserPolicy = {
          statements = [
            {
              sid       = "CloudWatchCreateLogGroup"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid       = "CloudWatchWriteLogs"
              actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_handleExternalUser_${var.environment}:*"]
            },
            {
              sid    = "DynamoDBOtpSessionAndShareAccess"
              actions = [
                "dynamodb:PutItem",
                "dynamodb:GetItem",
                "dynamodb:UpdateItem",
                "dynamodb:Scan"
              ]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserOtp_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}"
              ]
            },
            {
              sid       = "AllowSendOtpEmailViaSes"
              actions   = ["ses:SendEmail", "ses:SendRawEmail"]
              resources = ["arn:aws:ses:${var.region}:${var.account_id}:identity/${var.ses_email}"]
            }
          ]
        }
      }
    }

    get_quick_sight_embed_url_rk = {
      role_name = "getQuickSightEmbedUrl"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        quicksightLambdaPolicy = {
          statements = [
            {
              sid    = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid    = "AllowQuickSightEmbedUrl"
              actions = [
                "quicksight:GenerateEmbedUrlForRegisteredUser",
                "quicksight:DescribeUser"
              ]
              resources = ["${var.quick_sight_embeded_user_arn}"]
            }
          ]
        }
      }
    }

    manage_cases_in_ddb_rk = {
      role_name = "manageCaseInDynamoDB"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        manageCaseInDynamoDBPolicy = {
          statements = [
            {
              sid    = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_manageCaseInDynamoDB_${var.environment}:*"]
            },
            {
              sid    = "DynamoDBStandardOps"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:Query",
                "dynamodb:PutItem",
                "dynamodb:DeleteItem",
                "dynamodb:Scan",
                "dynamodb:BatchWriteItem",
                "dynamodb:UpdateItem",
                "dynamodb:TransactWriteItems"
              ]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseNumberRegistry_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}/index/*",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"
              ]
            },
            {
              sid       = "S3CreateCaseFolder"
              actions   = ["s3:PutObject"]
              resources = ["${var.amplify_bucket_name_arn}/*"]
            },
            {
              sid    = "ReadConfigFromSSM"
              actions = [
                "ssm:GetParameter",
                "ssm:GetParametersByPath",
                "ssm:PutParameter"
              ]
              resources = ["arn:aws:ssm:${var.region}:${var.account_id}:parameter/dems/*"]
            }
          ]
        }
      }
    }

    multi_part_upload_to_s3_rk = {
      role_name = "multipartUploadToS3"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        multiPartUploadToS3Policy = {
          statements = [
            {
              sid    = "Statement1"
              actions = [
                "s3:GetObject",
                "s3:PutObject",
                "s3:CreateMultipartUpload",
                "s3:CompleteMultipartUpload",
                "s3:AbortMultipartUpload",
                "s3:ListParts",
                "s3:ListMultipartUploadParts",
                "s3:ListBucketMultipartUploads",
                "s3:UploadPart"
              ]
              resources = [
                "${var.amplify_bucket_name_arn}",
                "${var.amplify_bucket_name_arn}/private/*"
              ]
            },
            {
              sid       = "CaseAuthorizationChecks"
              actions   = ["dynamodb:GetItem"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
              ]
            },
            {
              sid       = "EvidenceLookup"
              actions   = ["dynamodb:Query"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
            {
              sid       = "AllowCloudWatchLogsCreateGroup"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid    = "AllowCloudWatchLogsWrite"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_multiPartUploadToS3_${var.environment}:*"]
            }
          ]
        }
      }
    }

    generate_pre_signed_url_rk = {
  role_name = "generatePreSignedUrl"
  
  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
  ]
  
  inline_policies = {
    WaiterCombinedPolicy = {
      statements = [
        {
          sid = "InvokeZipWorker"
          actions = [
            "lambda:InvokeFunction"
          ]
          resources = [
            "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_zipFolder_${var.environment}"
          ]
        },
        {
          sid = "WaiterJobsTable"
          actions = [
            "dynamodb:PutItem",
            "dynamodb:GetItem",
            "dynamodb:UpdateItem"
          ]
          resources = [
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
          ]
        },
        {
          sid = "WaiterKMSDecrypt"
          actions = [
            "kms:Decrypt"
          ]
          resources = [
            "arn:aws:kms:${var.region}:${var.account_id}:key/aebb6e38-723a-4580-ad50-9fdb088d400a"
          ]
        },
        {
          sid = "WaiterReadZips"
          actions = [
            "s3:GetObject"
          ]
          resources = [
            "arn:aws:s3:::${var.amplify_bucket_name}/zips/*"
          ]
        }
      ]
    }
    
    generatePreSignedUrlPolicy = {
      statements = [
        {
          sid       = "CloudWatchLogsAccess"
          actions   = ["logs:CreateLogGroup"]
          resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
        },
        {
          sid = "CloudWatchLogsWrite"
          actions = [
            "logs:CreateLogStream",
            "logs:PutLogEvents"
          ]
          resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_generatePreSignedUrl_${var.environment}:*"]
        },
        {
          sid     = "ResolveEvidenceIndex"
          actions = ["dynamodb:GetItem", "dynamodb:Query"]
          resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
        },
        {
          sid     = "CasePermissionCheck"
          actions = ["dynamodb:GetItem"]
          resources = [
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
          ]
        },
        {
          sid     = "ReadCaseMetadataForAuditLogs"
          actions = ["dynamodb:GetItem"]
          resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
        },
        {
          sid     = "WriteAuditLogs"
          actions = ["dynamodb:PutItem"]
          resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"]
        },
        {
          sid     = "AllowPresignedUrlObjectAccess"
          actions = ["s3:GetObject"]
          resources = [
            "${var.amplify_bucket_name_arn}/private/*",
            "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"
          ]
        }
      ]
    }
    
    # ========================================================================
    # ✨ NEW POLICIES FOR BATCH & GSI QUERY
    # ========================================================================
    
    SubmitBatchJobsPolicy = {
      statements = [
        # Submit jobs to Batch
        {
          sid = "SubmitAndDescribeBatchJobs"
          actions = [
            "batch:SubmitJob",
            "batch:DescribeJobs"
          ]
          # These are added dynamically by the batch module
          # Hardcoding alternative:
          resources = [
            "arn:aws:batch:${var.region}:${var.account_id}:job-queue/tbi_dems_zip_worker_queue_${var.environment}",
            "arn:aws:batch:${var.region}:${var.account_id}:job-definition/tbi_dems_zip_worker_jobdef_${var.environment}:*"
          ]
        },
        # Pass the Batch job role to the Transcribe service
        {
          sid = "PassBatchJobRole"
          actions = [
            "iam:PassRole"
          ]
          resources = [
            "arn:aws:iam::${var.account_id}:role/${var.environment}-batch-job-*"
          ]
          condition = {
            StringEquals = {
              "iam:PassedToService" = [
                  "batch.amazonaws.com"
              ]
            }
          }
        }
      ]
    }
    
    DynamoDBJobsTableWithGSIPolicy = {
      statements = [
        {
          sid = "QueryJobsTableByRequestedUser"
          actions = [
            "dynamodb:Query",    # ← For GSI query (list-downloads mode)
            "dynamodb:GetItem",  # ← Existing (check job status)
            "dynamodb:UpdateItem", # ← Existing (update job)
            "dynamodb:PutItem"   # ← Existing (create job)
          ]
          resources = [
            # Main table
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}",
            # ✨ CRITICAL: GSI access required for query!
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}/index/*"
          ]
        },
        # ✨ NEW: Delete downloads (delete-download mode)
        {
          sid = "DeleteDownloadsWithOwnershipCheck"
          actions = [
            "dynamodb:DeleteItem"
          ]
          resources = [
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
          ]
        }
      ]
    }
  }
}
    get_case_evidence_lambda_rk = {
      role_name = "getCaseEvidenceLambda"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        getCaseEvidenceLambdaPolicy = {
          statements = [
            {
              sid       = "CloudWatchLogsAccess"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid    = "CloudWatchLogsWrite"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getCaseEvidenceLambda_${var.environment}:*"]
            },
            {
              sid    = "CaseEvidenceTableReadWrite"
              actions = [
                "dynamodb:Query",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem",
                "dynamodb:DeleteItem",
                "dynamodb:BatchWriteItem"
              ]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
              ]
            },
            {
              sid    = "CaseRepositoryUpdateAndGet"
              actions = [
                "dynamodb:UpdateItem",
                "dynamodb:GetItem"
              ]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
              ]
            },
            {
              sid    = "AllowEvidenceDeletionFromS3"
              actions = [
                "s3:DeleteObject",
                "s3:DeleteObjectVersion"
              ]
              resources = ["${var.amplify_bucket_name_arn}/*"]
            }
          ]
        }
      }
    }

    create_case_link_trigger_rk = {
      role_name = "createCaseLinkTrigger"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        downloadEvidencePolicy = {
          statements = [
            {
              sid       = "AllowListBucketForSpecificFolders"
              actions   = ["s3:ListBucket"]
              resources = ["${var.amplify_bucket_name_arn}"]
              condition = {
                StringLike = {
                  "s3:prefix" = ["private/*", "temp-zips/*"]
                }
              }
            },
            {
              sid       = "AllowReadUserPrivateObjects"
              actions   = ["s3:GetObject"]
              resources = ["${var.amplify_bucket_name_arn}/private/*"]
            },
            {
              sid       = "AllowWriteZipObjects"
              actions   = ["s3:GetObject", "s3:PutObject"]
              resources = ["${var.amplify_bucket_name_arn}/temp-zips/*"]
            },
            {
              sid     = "AllowDynamoDBReadsForLambda"
              actions = ["dynamodb:GetItem", "dynamodb:Query"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"
              ]
            },
            {
              sid       = "AllowDynamoDBLogWrites"
              actions   = ["dynamodb:PutItem", "dynamodb:GetItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/*"]
            },
            {
              sid     = "AllowLambdaCloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["*"]
            }
          ]
        }
      }
    }

    put_received_case_rk = {
      role_name = "putReceivedCase"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        receiveCasesProcessorPolicy = {
          statements = [
            {
              sid    = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid       = "ReceivedCasesTableAccess"
              actions   = ["dynamodb:BatchWriteItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
            },
            {
              sid    = "CaseRepoTableAccess"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:UpdateItem"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
            }
          ]
        }
      }
    }

    get_received_case_by_user_rk = {
      role_name = "getReceivedCaseByUser"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        getReceivedCaseByUserPolicy = {
          statements = [
            {
              sid       = "AllowCloudWatchLogGroup"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid    = "AllowCloudWatchLogWrite"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getReceivedCaseByUser_${var.environment}:*"]
            },
            {
              sid    = "AllowReadReceivedCases"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:Query"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
            },
            {
              sid    = "AllowReadCaseRepository"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:Query",
                "dynamodb:BatchGetItem"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
            }
          ]
        }
      }
    }

    get_cognito_users_rk = {
      role_name = "getCognitoUsers"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        getCognitoUsersPolicy = {
          statements = [
            {
              sid    = "CognitoUserReadAccess"
              actions = [
                "cognito-idp:ListUsers",
                "cognito-idp:AdminListGroupsForUser"
              ]
              resources = ["arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${var.user_pool_id}"]
              # resources = ["arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${local.cognito_user_pool_id}"]
            },
            {
              sid    = "LambdaCloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getCognitoUsers_${var.environment}:*"]
            }
          ]
        }
      }
    }

    share_external_rk = {
      role_name = "shareCaseEmail"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        shareEvidencePolicy = {
          statements = [
            {
              sid    = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid       = "StoreExternalShareRecord"
              actions   = ["dynamodb:PutItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}"]
            },
            {
              sid    = "SendShareEmailViaSES"
              actions = [
                "ses:SendEmail",
                "ses:SendRawEmail"
              ]
              resources = ["arn:aws:ses:${var.region}:${var.account_id}:identity/${var.ses_email}"]
            }
          ]
        }
      }
    }

    resolve_access_rk = {
      role_name = "resolveLinkAccess"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        caseOwnershipCheckPolicy = {
          statements = [
            {
              sid    = "AllowCaseOwnershipCheck"
              actions = ["dynamodb:GetItem"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
              ]
            },
            {
              sid    = "AllowLambdaLogging"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            }
          ]
        }
      }
    }

    create_folder_rk = {
      role_name = "createFolder"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        createFolderPolicy = {
          statements = [
            {
              sid       = "AllowCreateFolderInS3"
              actions   = ["s3:PutObject"]
              resources = ["${var.amplify_bucket_name_arn}/*"]
            },
            {
              sid    = "AllowDynamoDBCaseTablesAccess"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:Query"
              ]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
              ]
            },
            {
              sid       = "CreateCloudWatchLogGroup"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid    = "WriteLambdaLogs"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_createFolder_${var.environment}:*"]
            }
          ]
        }
      }
    }

    external_info_rk = {
      role_name = "getExternalInfo"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        getExternalInfoPolicy = {
          statements = [
            {
              sid       = "CloudWatchCreateLogGroup"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid    = "CloudWatchWriteLogs"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_getExternalInfo_${var.environment}:*"]
            },
            {
              sid    = "ReadExternalSessionAndCaseData"
              actions = ["dynamodb:GetItem"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/Tbi_dems_CaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"
              ]
            }
          ]
        }
      }
    }

    external_list_objs_rk = {
      role_name = "externalListOjects"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        externalListObjectsPolicy = {
          statements = [
            {
              sid     = "AllowReadAccessToSessionAndShareTables"
              actions = ["dynamodb:GetItem"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalUserSessions_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}"
              ]
            },
            {
              sid     = "AllowQueryEvidenceTable"
              actions = ["dynamodb:Query"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
            {
              sid     = "CreateCloudWatchLogGroup"
              actions = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid = "WriteLambdaLogs"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_externalListObjects_${var.environment}:*"]
            }
          ]
        }
      }
    }

    update_case_size_dynamodb_rk = {
      role_name = "updateCaseSizeDynamoDB"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        externalObjectWritePolicy = {
          statements = [
            {
              sid     = "AllowReadS3ObjectMetadata"
              actions = ["s3:GetObject"]
              resources = ["${var.amplify_bucket_name_arn}/*"]
            },
            {
              sid = "AllowEvidenceTableReadWrite"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
            {
              sid     = "AllowCaseTableUpdates"
              actions = ["dynamodb:UpdateItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
            },
            {
              sid = "AllowObjectIndexReadWrite"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseObjectIndex_${var.environment}"]
            },
            {
              sid     = "AllowResolveOwnerFromReceivedCases"
              actions = ["dynamodb:GetItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
            },
            {
              sid = "AllowCloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },

            {
              sid     = "AllowInvokeChecksumLambda"
              actions = ["lambda:InvokeFunction"]
              resources = [
                "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_calculateCheckSum_${var.environment}"
              ]
            }
          ]
        }
      }
    }

    evidence_rk = {
      role_name = "evidence"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        evidenceQueryPolicy = {
          statements = [
            {
              sid     = "CloudWatchCreateLogGroup"
              actions = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid = "CloudWatchWriteLogs"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_evidence_${var.environment}:*"]
            },
            {
              sid     = "QueryEvidenceTableAndGSI"
              actions = ["dynamodb:Query"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/*"
              ]
            },
            {
              sid     = "ValidateCaseOwnershipAndReceiverAccess"
              actions = ["dynamodb:GetItem"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
              ]
            }
          ]
        }
      }
    }

    soft_delete_rk = {
      role_name = "softDelete"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        evidenceSoftDeletePolicy = {
          statements = [
            {
              sid = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid = "SoftDeleteEvidenceItems"
              actions = [
                "dynamodb:UpdateItem",
                "dynamodb:Query",
                "dynamodb:GetItem"
              ]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/gsi"
              ]
            }
          ]
        }
      }
    }

    recycle_bin_rk = {
      role_name = "recyleBin"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        evidenceRecycleBinQueryPolicy = {
          statements = [
            {
              sid = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid     = "QueryEvidenceRecycleBin"
              actions = ["dynamodb:Query"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/gsi",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/AccessByOwnerId"
              ]
            }
          ]
        }
      }
    }

    restore_rk = {
      role_name = "restoration"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        evidenceRestorePolicy = {
          statements = [
            {
              sid     = "AllowEvidenceRestorationUpdates"
              actions = ["dynamodb:UpdateItem", "dynamodb:GetItem"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
              ]
            },
            {
              sid     = "DdbScanAndQueryOperation"
              actions = ["dynamodb:Scan", "dynamodb:Query"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/gsi",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
              ]
            },
            {
              sid = "AllowLambdaCloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            }
          ]
        }
      }
    }

    start_evidence_translate_rk = {
      role_name = "startEvidenceTranslate"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        cloudwatch_log_for_translate = {
          statements = [
            {
              sid       = "CreateLogGroup"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid = "CreateLogStreamAndPutEvents"
              actions = [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_startEvidenceTranslate_${var.environment}:*"]
            }
          ]
        }
        startEvidenceTranslate_inline_policy = {
          statements = [
            {
              sid = "EvidenceIndexAccess"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:Query",
                "dynamodb:UpdateItem",
                "dynamodb:PutItem"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
            {
              sid     = "CasePermissionCheck"
              actions = ["dynamodb:GetItem"]
              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"
              ]
            },
            {
              sid       = "ReadFromAmplifyBucket"
              actions   = ["s3:GetObject"]
              resources = ["${var.amplify_bucket_name_arn}/private/*"]
            },
            {
              sid = "ReadWriteOutputBucket"
              actions = [
                "s3:GetObject",
                "s3:PutObject"
              ]
              resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
            },
            {
              sid       = "TranslateText"
              actions   = ["translate:TranslateText"]
              resources = ["*"]
            },
            {
              sid     = "TextractOCR"
              actions = ["textract:DetectDocumentText", "textract:StartDocumentTextDetection", "textract:GetDocumentTextDetection"]
              resources = ["*"]
            },
            {
              sid     = "AllowComprehendLanguageDetectForTranslateAuto"
              actions = ["comprehend:DetectDominantLanguage"]
              resources = ["*"]
            },
            {
              sid       = "WriteTranslationPdfToAmplifyBucket"
              actions   = ["s3:PutObject"]
              resources = ["${var.amplify_bucket_name_arn}/private/*"]
            }
          ]
        }
        # s3_policy = {
        #   statements = [
        #     {
        #       sid       = "satement1"
        #       actions   = ["s3:*"]
        #       resources = ["*"]
        #     }
        #   ]
        # }

        # WITH this scoped policy:
s3_policy = {
  statements = [
    {
      sid = "AllowTranslateS3Access"
      actions = [
        "s3:GetObject",
        "s3:PutObject"
      ]
      # Scoped to only the buckets this Lambda actually needs
      resources = [
        "${var.amplify_bucket_name_arn}/private/*",
        "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"
      ]
    }
  ]
}


      }
    }

    transcribe_worker_rk = {
      role_name = "transcribeWorker"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        transcribeWorker-rolePolicy = {
          statements = [
            {
              sid     = "ReadAmplifyPrivateEvidenceObjects"
              actions = ["s3:GetObject", "s3:PutObject"]
              resources = ["${var.amplify_bucket_name_arn}/private/*"]
            },
            {
              sid     = "ListAmplifyPrivatePrefixOptional"
              actions = ["s3:ListBucket", "s3:PutObject"]
              resources = ["${var.amplify_bucket_name_arn}"]
              condition = {
                StringLike = {
                  "s3:prefix" = ["private/*"]
                }
              }
            },
            {
              sid     = "WriteCleanedAudioToOutputBucketDerivedPrefix"
              actions = ["s3:PutObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts", "s3:ListBucketMultipartUploads"]
              resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
            },
            {
              sid     = "ListOutputBucketDerivedPrefixOptional"
              actions = ["s3:ListBucket"]
              resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}"]
              condition = {
                StringLike = {
                  "s3:prefix" = ["derived/*"]
                }
              }
            },
            {
              sid     = "StartTranscribeJobs"
              actions = ["transcribe:StartTranscriptionJob", "transcribe:GetTranscriptionJob"]
              resources = ["*"]
            },
            {
              sid     = "DynamoDbEvidenceReadWrite"
              actions = ["dynamodb:GetItem", "dynamodb:UpdateItem", "dynamodb:Query"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
            {
              sid     = "AllowLambdaPollFromSqs"
              actions = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ChangeMessageVisibility"]
              resources = ["arn:aws:sqs:${var.region}:${var.account_id}:tbi_dems_sqs_transcribe_worker_queue_${var.environment}"]
            },
            {
              sid     = "AllowPassDataAccessRoleToTranscribe"
              actions = ["iam:PassRole"]
              resources = [
                "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_startEvidenceTranscribe_${var.environment}--role",
                "arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribe_data_access_${var.environment}--role"
              ]
              condition = {
                StringEquals = {
                  "iam:PassedToService" = ["transcribe.amazonaws.com"]
                }
              }
            }
          ]
        }
      }
    }


    #################################

    start_evidence_transcribe_rk = {
      role_name = "startEvidenceTranscribe"
 
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        # "arn:aws:iam::aws:policy/CloudWatchEventsFullAccess",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
 
      inline_policies = {
        AllowPassRoleToTranscribe = {
          statements = [
            {
              sid       = "AllowPassRoleToTranscribeOnly"
              actions   = ["iam:PassRole"]
              resources = ["arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribe_data_access_role_${var.environment}--role"]
              condition = {
                StringEquals = {
                  "iam:PassedToService" = ["transcribe.amazonaws.com"]
                }
              }
            }
          ]
        }
        cloudwatch_logs_policy_for_lambda = {
          statements = [
            {
              sid       = "statement1"
              actions   = ["logs:CreateLogGroup"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
 
            {
              sid       = "statement2"
              actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_startEvidenceTranscribe_${var.environment}:*"]
            }
          ]
        }
 
        startEvidenceTranscribe_inline_policy = {
          statements = [
            {
              sid       = "EvidenceIndexReadWrite"
              actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
 
            {
              sid     = "CasePermissionCheck"
              actions = ["dynamodb:GetItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
              "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
            },
 
            {
              sid = "StartTranscribeJob"
              actions = ["transcribe:StartTranscriptionJob",
              "transcribe:GetTranscriptionJob"]
              resources = ["*"]
            },
 
            # {
            #   sid       = "AllowPassTranscribeRole"
            #   actions   = ["iam:PassRole"]
            #   resources = ["arn:aws:iam::${var.account_id}:role/service-role/tbi_dems_transcribe_data_access_role_${var.environment}--role"]
            # },
 
            {
              sid       = "AllowReadAmplifyPrivateObjects"
              actions   = ["s3:GetObject"]
              resources = ["${var.amplify_bucket_name_arn}/private/*"]
            },
 
            {
              sid       = "AllowListAmplifyBucketForDebug"
              actions   = ["s3:ListBucket"]
              resources = ["${var.amplify_bucket_name_arn}"]
              condition = {
                StringLike = {
                  "s3:prefix" = ["private/*"]
                }
              }
            },
 
            {
              sid = "AllowWriteCleanedAudioToOutputBucket"
              actions = ["s3:PutObject",
                "s3:AbortMultipartUpload",
                "s3:ListBucketMultipartUploads",
              "s3:ListMultipartUploadParts"]
              resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
            },
 
            {
              sid       = "AllowListOutputBucketForMultipart"
              actions   = ["s3:ListBucket"]
              resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}"]
              condition = {
                StringLike = {
                  "s3:prefix" = ["derived/*"]
                }
              }
            },
 
            {
              sid       = "SqsSendMessageToTranscribeQueue"
              actions   = ["sqs:SendMessage"]
              resources = ["arn:aws:sqs:${var.region}:${var.account_id}:tbi_dems_sqs_transcribe_worker_queue_${var.environment}"]
            },
 
            {
              sid       = "DynamoDbEvidenceUpdate"
              actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
 
            {
              sid       = "DynamoDbEvidenceQueryCasePartitionIfNeeded"
              actions   = ["dynamodb:Query"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            }

            # {
            #  sid     = "KMSDecryptForTranscribe"
            #  actions = [
            #             "kms:Decrypt",
            #             "kms:Encrypt",
            #             "kms:GenerateDataKey",
            #             "kms:DescribeKey"
            #            ]
            # resources = [*]
            # # resources = [var.s3_kms_key_arn]
            # condition = null
            # }
          ]
        }
      }
    }

    process_evidence_transcript_rk = {
      role_name           = "processEvidenceTranscript"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        processEvidenceTranscript_inline_policy = {
          statements = [
            {
              sid       = "ReadTranscribeJson"
              actions   = ["s3:GetObject"]
              resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
            },
            {
              sid       = "WriteTxtToOutputBucket"
              actions   = ["s3:PutObject"]
              resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
            },
            {
              sid       = "WritePdfToAmplifyBucket"
              actions   = ["s3:PutObject"]
              resources = ["${var.amplify_bucket_name_arn}/private/*"]
            },
            {
              sid       = "EvidenceIndexQueryUpdate"
              actions   = ["dynamodb:Query", "dynamodb:UpdateItem", "dynamodb:PutItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            }
          ]
        }
      }
    }

  transcribe_data_access_rk = {
    role_name           = "transcribe_data_access"
    assume_services     = ["transcribe.amazonaws.com"]  # fixed
    managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]

    inline_policies = {
      transcribe_put_get_s3 = {
        statements = [
          {
            sid       = "ReadInputMediaFromAmplifyBucket"
            actions   = ["s3:GetObject"]
            resources = ["${var.amplify_bucket_name_arn}/private/*"]
          },

          {
            sid = "WriteAndReadOutputsInTbiTranscribeOutputBucket"
            actions = [
              "s3:PutObject",
              "s3:PutObjectAcl",
              "s3:GetObject"
            ]
            resources = ["arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}/derived/*"]
          },

          {
            sid     = "BucketLocationChecks"
            actions = ["s3:GetBucketLocation"]
            resources = [
              "${var.amplify_bucket_name_arn}",
              "arn:aws:s3:::${var.transcribe_output_bucket_name}-${var.environment}"
            ]
          }
        ]
      }
    }
  }

    pre_sign_up_rk = {
      role_name = "preSignUp"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        cognitoPreSignupPolicy = {
          statements = [
            {
              sid = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid = "PreSignupCognitoAccess"
              actions = [
                "cognito-idp:ListUsers",
                "cognito-idp:AdminLinkProviderForUser"
              ]
              resources = ["arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${var.user_pool_id}"]
              # resources = ["arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${local.cognito_user_pool_id}"]            
            }
          ]
        }
      }
    }

    post_sign_up_rk = {
      role_name = "postSignUp"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        cognitoPostSignupPolicy = {
          statements = [
            {
              sid = "CloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },
            {
              sid     = "AllowPostSignupGroupAssignment"
              actions = ["cognito-idp:AdminAddUserToGroup"]
              resources = ["arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${var.user_pool_id}"]
              # resources = ["arn:aws:cognito-idp:${var.region}:${var.account_id}:userpool/${local.cognito_user_pool_id}"]
            }
          ]
        }
      }
    }

    move_evidence_rk = {
      role_name = "moveEvidence"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
      move_job_policy = {
      statements = [
        {
          sid = "MoveJobsTableAccess"

          actions = [
            "dynamodb:GetItem",
            "dynamodb:PutItem",
            "dynamodb:UpdateItem",
            "dynamodb:DeleteItem",
            "dynamodb:Query",
            "dynamodb:Scan"
          ]

          resources = [
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
          ]
        },
        {
          sid = "LambdaSelfInvoke"

          actions = [
            "lambda:InvokeFunction"
          ]

          resources = [
            "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_moveEvidence_${var.environment}"
          ]
        },
        {
          sid = "DynamoDBCaseRepositoryQuery"

          actions = [
            "dynamodb:Query"
          ]

          resources = [
            "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/*"
          ]
        }
      ]
}

moveEvidencePolicy = {
  statements = [
    {
      sid = "AllowEvidenceIndexQuery"

      actions = [
        "dynamodb:Query"
      ]

      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/*"
      ]
    },

    {
      sid = "AllowCaseRepositoryQuery"

      actions = [
        "dynamodb:Query"
      ]

      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
      ]
    },

    {
      sid = "CloudWatchLogsAccess"

      actions = [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ]

      resources = [
        "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/tbi_dems_moveEvidence_${var.environment}:*"
      ]
    },

    {
      sid = "S3MoveEvidenceObjects"

      actions = [
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject"
      ]

      resources = [
        "${var.amplify_bucket_name_arn}/*"
      ]
    },

    {
      sid = "DynamoDBEvidenceRecords"

      actions = [
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:DeleteItem"
      ]

      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"
      ]
    },

    {
      sid = "DynamoDBReadCaseDetails"

      actions = [
        "dynamodb:GetItem"
      ]

      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"
      ]
    },

    {
      sid = "DynamoDBWriteAuditLogs"

      actions = [
        "dynamodb:PutItem"
      ]

      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"
      ]
    }
  ]
}
}
}

    db_trigger_function_rk = {
      role_name = "dbTriggerFunction"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
 
#       inline_policies = {
#         db_policy = {
#   statements = [
#     {
#       sid = "LogTableWrite"
 
#       actions = [
#         "dynamodb:PutItem"
#       ]
 
#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"
#       ]
#     },
 
#     {
#       sid = "CaseRepositoryRead"
 
#       actions = [
#         "dynamodb:GetItem",
#         "dynamodb:Query"
#       ]
 
#       resources = [
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
#         "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
#       ]
#     },
 
#     {
#       sid = "DynamoDBStreamsRead"
 
#       actions = [
#         "dynamodb:DescribeStream",
#         "dynamodb:GetRecords",
#         "dynamodb:GetShardIterator",
#         "dynamodb:ListStreams"
#       ]

#       resources = ["*"]
 
#       # resources = [
#       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/stream/*",
#       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/stream/*",
#       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}/stream/*",
#       #   "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}/stream/*"
#       # ]
#     }
#   ]
# }
#       }
#     }

   inline_policies = {
      db_policy = {
  statements = [
    {
      sid = "LogTableWrite"
 
      actions = [
        "dynamodb:PutItem"
      ]
 
      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseEventLog_${var.environment}"
      ]
    },
 
    {
      sid = "CaseRepositoryRead"
 
      actions = [
        "dynamodb:GetItem",
        "dynamodb:Query"
      ]
 
      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}",
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/AccessByCasenumber"
      ]
    },
 
    {
      sid = "DynamoDBStreamsRead"
 
      actions = [
        "dynamodb:DescribeStream",
        "dynamodb:GetRecords",
        "dynamodb:GetShardIterator",
        "dynamodb:ListStreams"
      ]
 
      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/stream/*",
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/stream/*",
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}/stream/*",
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ExternalShares_${var.environment}/stream/*",
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseNumberRegistry_${var.environment}/stream/*",
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseObjectIndex_${var.environment}/stream/*"
      ]
    }
  ]
}
    }
  }

    clean_up_rk = {
      role_name = "cleanUp"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        cleanup = {
          statements = [
            {
              sid       = "statement1"
              actions   = ["s3:DeleteObject"]
              resources = ["${var.amplify_bucket_name_arn}/*"]
            },
            {
              sid     = "statement2"
              actions = ["dynamodb:GetRecords", "dynamodb:GetShardIterator", "dynamodb:DescribeStream", "dynamodb:ListStreams"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/stream/*"]
            }
          ]
        }
      }
    }

    zip_folder_rk = {
      role_name = "zipFolder"
      managed_policy_arns = [
         "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
         "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]

      inline_policies = {
        ZipFolderCombinedPolicy = {
          statements = [
            {
              sid = "ZipFolderS3Access"

              actions = [
                "s3:GetObject",
                "s3:PutObject",
                "s3:ListBucket",
                "s3:AbortMultipartUpload",
                "s3:ListMultipartUploadParts"
              ]

              resources = [
                "arn:aws:s3:::${var.amplify_bucket_name}",
                "arn:aws:s3:::${var.amplify_bucket_name}/*"
              ]
            },
            
            {
              sid = "ZipFolderKMS"

              actions = [
                "kms:Decrypt",
                "kms:GenerateDataKey"
              ]

              resources = [
                "arn:aws:kms:${var.region}:${var.account_id}:key/aebb6e38-723a-4580-ad50-9fdb088d400a"
              ]
            },

            {
              sid = "ZipFolderJobsTable"

              actions = [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem"
              ]

              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
              ]
            },
            
            {
              sid = "ZipFolderEvidenceRead"

              actions = [
                "dynamodb:GetItem",
                "dynamodb:Query"
              ]

              resources = [
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}",
                "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}/index/*"
              ]
            }
        ]
      }

      MoveJobPolicy = {
  statements = [
    {
      sid = "MoveJobsTableAccess"

      actions = [
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem"
      ]

      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_job_table_${var.environment}"
      ]
    },

    {
      sid = "LambdaSelfInvoke"

      actions = [
        "lambda:InvokeFunction"
      ]

      resources = [
        "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_moveEvidence_${var.environment}"
      ]
    },

    {
      sid = "DynamoDBCaseRepositoryQuery"

      actions = [
        "dynamodb:Query"
      ]

      resources = [
        "arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}/index/*"
      ]
    }
  ]
}
    }
    }

    calculate_check_sum_rk = {
      role_name = "calculateCheckSum"
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
      ]
      inline_policies = {
        externalObjectWritePolicy = {
          statements = [
            {
              sid     = "AllowReadS3ObjectMetadata"
              actions = ["s3:GetObject"]
              resources = ["${var.amplify_bucket_name_arn}/*"]
            },
            {
              sid = "AllowEvidenceTableReadWrite"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_EvidenceIndex_${var.environment}"]
            },
            {
              sid     = "AllowCaseTableUpdates"
              actions = ["dynamodb:UpdateItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_TbiCaseRepositories_${var.environment}"]
            },
            {
              sid = "AllowObjectIndexReadWrite"
              actions = [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem"
              ]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_CaseObjectIndex_${var.environment}"]
            },
            {
              sid     = "AllowResolveOwnerFromReceivedCases"
              actions = ["dynamodb:GetItem"]
              resources = ["arn:aws:dynamodb:${var.region}:${var.account_id}:table/tbi_dems_ReceivedCases_${var.environment}"]
            },
            {
              sid = "AllowCloudWatchLogs"
              actions = [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
              ]
              resources = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
            },

             {
              sid     = "AllowInvokeChecksumLambda"
              actions = ["lambda:InvokeFunction"]
              resources = [
                "arn:aws:lambda:${var.region}:${var.account_id}:function:tbi_dems_calculateCheckSum_${var.environment}"
              ]
            }
          ]
        }
      }
    }

  }
}