


data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_cognito_user_pools" "selected" {
  name = var.user_pool_id
}

locals {
  amplify_arn = "arn:aws:amplify:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:apps/${var.amplify_app_id}"
  cognito_user_pool_arn = "arn:aws:cognito-idp:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:userpool/${var.user_pool_id}"

}


############################################
# COGNITO WAF — REGIONAL SCOPE
# Protects Cognito User Pool hosted UI and auth endpoints
# scope = REGIONAL — required for Cognito
############################################
resource "aws_wafv2_web_acl" "cognito" {
  name        = var.cognito_waf_name
  description = "WAF for Cognito User Pool - CJIS and FedRAMP compliant architecture"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  ############################################
  # RULE 1: Rate Limiting
  # Prevents brute force and credential stuffing on auth endpoints
  ############################################
  rule {
    name     = "RateLimitRule"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = var.rate_limit_threshold
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.cognito_waf_name}-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 2: Geo Block
  # Restricts incoming traffic based on strict compliance boundaries
  ############################################
  rule {
    name     = "GeoBlockRule"
    priority = 2

    action {
      block {}
    }

    statement {
      not_statement {
        statement {
          geo_match_statement {
            country_codes = var.allowed_country_codes
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.cognito_waf_name}-geo-block"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 3: AWS Core Rule Set (OWASP Top 10)
  # Dynamic override handling to avoid JWT token false positives
  ############################################
  rule {
    name     = "AWSManagedRulesCommonRuleSet"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"

        dynamic "rule_action_override" {
          for_each = var.common_rules_count_overrides
          content {
            name = rule_action_override.value
            action_to_use {
              count {}
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.cognito_waf_name}-common-rules"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 4: Known Bad Inputs
  # Blocks known exploit patterns (Log4j, bad paths, command injections)
  ############################################
  rule {
    name     = "AWSManagedRulesKnownBadInputsRuleSet"
    priority = 4

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.cognito_waf_name}-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 5: Anonymous IP List
  # Blocks VPNs, TOR nodes, and proxy networks used to hide origin
  ############################################
  rule {
    name     = "AWSManagedRulesAnonymousIpList"
    priority = 5

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAnonymousIpList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.cognito_waf_name}-anonymous-ip"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 6: Amazon IP Reputation List
  # Drops traffic from botnets, scanners, and active threat infrastructure
  ############################################
  rule {
    name     = "AWSManagedRulesAmazonIpReputationList"
    priority = 6

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAmazonIpReputationList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.cognito_waf_name}-ip-reputation"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 7: Bot Control
  # Identifies and defends against credential stuffing bots
  ############################################
  rule {
    name     = "AWSManagedRulesBotControlRuleSet"
    priority = 7

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesBotControlRuleSet"
        vendor_name = "AWS"
      }
    }

  

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.cognito_waf_name}-bot-control"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.cognito_waf_name}-waf"
    sampled_requests_enabled   = true
  }

  tags = var.tags
}

############################################
# ATTACH COGNITO WAF
############################################
resource "aws_wafv2_web_acl_association" "cognito" {
  resource_arn = local.cognito_user_pool_arn
  web_acl_arn  = aws_wafv2_web_acl.cognito.arn
}

############################################
# CLOUDWATCH LOG GROUP
############################################
resource "aws_cloudwatch_log_group" "waf_cognito" {
  name              = "aws-waf-logs-${var.cognito_waf_name}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.cloudwatch_kms_key_arn
  tags              = var.tags
}

############################################
# WAF LOGGING CONFIGURATION
############################################
resource "aws_wafv2_web_acl_logging_configuration" "cognito" {
  log_destination_configs = [aws_cloudwatch_log_group.waf_cognito.arn]
  resource_arn            = aws_wafv2_web_acl.cognito.arn
}

























############################################
# AMPLIFY WAF — CLOUDFRONT SCOPE
# Protects the Amplify frontend app
# scope = CLOUDFRONT — required for Amplify

# Rules in priority order:
# 1. RateLimit    — higher limit (500/min) for frontend traffic
# 2. GeoBlock     — allow US + IN only
# 3. CommonRules  — OWASP Top 10
# 4. BadInputs    — known exploit patterns
# 5. IPReputation — known bad IPs
# 6. BotControl   — scrapers and automated attacks
# ############################################
# resource "aws_wafv2_web_acl" "amplify" {
#   provider    = aws.WAF
#   name        = var.amplify_waf_name
#   description = "WAF for Amplify app - protects frontend"
#   scope       = "CLOUDFRONT"

#   default_action {
#     allow {}
#   }

#   ############################################
#   # RULE 1: Rate Limiting
#   # Higher limit than Cognito (500 vs 100)
#   #  Frontend has more legitimate traffic — page loads, asset requests, API calls 60 second window vs 300 for Cognito
#   ############################################
#   rule {
#     name     = "RateLimitRule"
#     priority = 1

#     action {
#       block {}
#     }

#     statement {
#       rate_based_statement {
#         limit                 = 2000
#         aggregate_key_type    = "IP"
#         evaluation_window_sec = 60
#       }
#     }

#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "${var.amplify_waf_name}-rate-limit"
#       sampled_requests_enabled   = true
#     }
#   }

#   ############################################
#   # RULE 2: Geo Block
#   # Same as Cognito WAF — US and IN only
#   ############################################
#   rule {
#     name     = "GeoBlockRule"
#     priority = 2

#     action {
#       block {}
#     }

#     statement {
#       not_statement {
#         statement {
#           geo_match_statement {
#             country_codes = ["US", "IN"]
#           }
#         }
#       }
#     }

#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "${var.amplify_waf_name}-geo-block"
#       sampled_requests_enabled   = true
#     }
#   }

#   ############################################
#   # RULE 3: AWS Core Rule Set
#   ############################################
#   rule {
#     name     = "AWSManagedRulesCommonRuleSet"
#     priority = 3

#     override_action {
#       none {}
#     }

#     statement {
#       managed_rule_group_statement {
#         name        = "AWSManagedRulesCommonRuleSet"
#         vendor_name = "AWS"
#       }
#     }

#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "${var.amplify_waf_name}-common-rules"
#       sampled_requests_enabled   = true
#     }
#   }

#   ############################################
#   # RULE 4: Known Bad Inputs
#   ############################################
#   rule {
#     name     = "AWSManagedRulesKnownBadInputsRuleSet"
#     priority = 4

#     override_action {
#       none {}
#     }

#     statement {
#       managed_rule_group_statement {
#         name        = "AWSManagedRulesKnownBadInputsRuleSet"
#         vendor_name = "AWS"
#       }
#     }

#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "${var.amplify_waf_name}-bad-inputs"
#       sampled_requests_enabled   = true
#     }
#   }

# ############################################
# # RULE 5: SQL Injection Protection
# #############################################
#    rule {
#   name     = "AWSManagedRulesSQLiRuleSet"
#   priority = 5

#   override_action {
#     none {}
#   }

#   statement {
#     managed_rule_group_statement {
#       vendor_name = "AWS"
#       name        = "AWSManagedRulesSQLiRuleSet"
#     }
#   }

#   visibility_config {
#     cloudwatch_metrics_enabled = true
#     metric_name                = "${var.amplify_waf_name}-sqli"
#     sampled_requests_enabled   = true
#   }
# }
#   ############################################
#   # RULE 6: Amazon IP Reputation List
#   ############################################
#   rule {
#     name     = "AWSManagedRulesAmazonIpReputationList"
#     priority = 6

#     override_action {
#       none {}
#     }

#     statement {
#       managed_rule_group_statement {
#         name        = "AWSManagedRulesAmazonIpReputationList"
#         vendor_name = "AWS"
#       }
#     }

#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "${var.amplify_waf_name}-ip-reputation"
#       sampled_requests_enabled   = true
#     }
#   }
  
# ############################################
# # RULE 7: Anonymous IP List
# #############################################
#     rule {
#   name     = "AWSManagedRulesAnonymousIpList"
#   priority = 7

#   override_action {
#     none {}
#   }

#   statement {
#     managed_rule_group_statement {
#       vendor_name = "AWS"
#       name        = "AWSManagedRulesAnonymousIpList"
#     }
#   }

#   visibility_config {
#     cloudwatch_metrics_enabled = true
#     metric_name                = "${var.amplify_waf_name}-anonymous-ip"
#     sampled_requests_enabled   = true
#   }
# }
#   ############################################
#   # RULE 8: Bot Control
#   # Blocks scrapers and automated attacks
#   # on the frontend — protects against
#   # content scraping and DDoS bots
#   ############################################
#   rule {
#     name     = "AWSManagedRulesBotControlRuleSet"
#     priority = 8

#     override_action {
#       none {}
#     }

#     statement {
#       managed_rule_group_statement {
#         name        = "AWSManagedRulesBotControlRuleSet"
#         vendor_name = "AWS"
#       }
#     }

#     visibility_config {
#       cloudwatch_metrics_enabled = true
#       metric_name                = "${var.amplify_waf_name}-bot-control"
#       sampled_requests_enabled   = true
#     }
#   }

#   visibility_config {
#     cloudwatch_metrics_enabled = true
#     metric_name                = "${var.amplify_waf_name}-waf"
#     sampled_requests_enabled   = true
#   }






#   tags = var.tags
# }

# ############################################
# # ATTACH AMPLIFY WAF
# # Associates the CLOUDFRONT WAF with the
# # Amplify app ARN via aws.WAF provider
# ############################################
# resource "aws_wafv2_web_acl_association" "amplify" {
#   provider     = aws.WAF
#   resource_arn = local.amplify_arn
#   web_acl_arn  = aws_wafv2_web_acl.amplify.arn
#   depends_on = [
#     aws_cloudwatch_log_group.waf_amplify
#   ]
# }

# ############################################
# # CLOUDWATCH LOG GROUPS FOR WAF LOGS
# # Name MUST start with "aws-waf-logs-"
# # WHY: AWS hard requirement — any other prefix
# # causes WAFInvalidParameterException on
# # PutLoggingConfiguration
# # retention_in_days = 365 — 1 year retention
# # for security audit and incident investigation


# resource "aws_cloudwatch_log_group" "waf_amplify" {
#   provider          = aws.WAF
#   name              = var.waf_amplify
#   retention_in_days = 365
#   # kms_key_id = var.cloudwatch_kms_key_arn
#   tags              = var.tags
# }



# resource "aws_wafv2_web_acl_logging_configuration" "amplify" {
#   provider                = aws.WAF
#   log_destination_configs = [aws_cloudwatch_log_group.waf_amplify.arn]
#   resource_arn            = aws_wafv2_web_acl.amplify.arn

#   depends_on = [
#   aws_cloudwatch_log_group.waf_amplify
# ]

#   logging_filter {
#     default_behavior = "KEEP"

#     filter {
#       behavior = "DROP"
#       condition {
#         action_condition {
#           action = "COUNT"
#         }
#       }
#       requirement = "MEETS_ANY"
#     }
#   }
# }















############################################
# API GATEWAY WAF — REGIONAL SCOPE
# Protects the regional backend HTTP API Gateway endpoints
# Compliance: FedRAMP SC-5/SC-7, CJIS 5.5
############################################
resource "aws_wafv2_web_acl" "apigw" {
  name        = var.apigw_waf_name
  description = "Regional WAF for API Gateway backend microservices"
  scope       = "REGIONAL" # REQUIRED: Must be REGIONAL for API Gateway

  default_action {
    allow {}
  }

  ############################################
  # RULE 1: API Rate Limiting (Strict Protection)
  # Lower threshold than frontend to handle targeted brute-force/DDoS floods
  ############################################
  rule {
    name     = "ApiRateLimitRule"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit                 = 1000 # Strict baseline for backend endpoints
        aggregate_key_type    = "IP"
        evaluation_window_sec = 60
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.apigw_waf_name}-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 2: Geographic Boundary Enforcement
  # Restricts execution paths to verified operations domains
  ############################################
  rule {
    name     = "GeoBlockRule"
    priority = 2

    action {
      block {}
    }

    statement {
      not_statement {
        statement {
          geo_match_statement {
            country_codes = ["US", "IN"]
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.apigw_waf_name}-geo-block"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 3: AWS Core Rule Set (OWASP Top 10)
  ############################################
  rule {
    name     = "AWSManagedRulesCommonRuleSet"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
        
        # FEDRAMP COMPLIANCE OPTIMIZATION:
        # Rejects huge request bodies that attempt to cause buffer overflows
        rule_action_override {
          name = "SizeRestrictions_BODY"
          action_to_use {
            block {}
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.apigw_waf_name}-common-rules"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 4: SQL Injection (SQLi) Defense
  # Critical for protecting backend databases processing CJI
  ############################################
  rule {
    name     = "AWSManagedRulesSQLiRuleSet"
    priority = 4

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesSQLiRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.apigw_waf_name}-sqli"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 5: Known Bad Inputs
  ############################################
  rule {
    name     = "AWSManagedRulesKnownBadInputsRuleSet"
    priority = 5

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.apigw_waf_name}-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 6: Amazon IP Reputation List
  ############################################
  rule {
    name     = "AWSManagedRulesAmazonIpReputationList"
    priority = 6

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAmazonIpReputationList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.apigw_waf_name}-ip-reputation"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 7: Anonymous IP/VPN Mask Filtering
  # Mandated by CJIS to block unverified proxy networks
  ############################################
  rule {
    name     = "AWSManagedRulesAnonymousIpList"
    priority = 7

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAnonymousIpList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.apigw_waf_name}-anonymous-ip"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.apigw_waf_name}-global-metrics"
    sampled_requests_enabled   = true
  }

  tags = var.tags
}

############################################
# COMPLIANT WAF ENCRYPTION & RETENTION LOGS
# Name MUST match "aws-waf-logs-*" format
# Compliance: FedRAMP AU-2 / SC-28, CJIS 5.4
############################################
resource "aws_cloudwatch_log_group" "waf_apigw" {
  name              = "aws-waf-logs-apigw-${var.environment}"
  retention_in_days = 365 # 1 year explicit regulatory audit retention

  # AUDIT FIX: Encrypts raw network packet metadata at rest via CMK
  kms_key_id = var.cloudwatch_kms_key_arn

  tags = var.tags
}

############################################
# LOGGING CONFIGURATION & INGESTION FILTER
############################################
resource "aws_wafv2_web_acl_logging_configuration" "apigw" {
  log_destination_configs = [aws_cloudwatch_log_group.waf_apigw.arn]
  resource_arn            = aws_wafv2_web_acl.apigw.arn

  # Suppresses spam logs from COUNT actions to control database cost metrics
  logging_filter {
    default_behavior = "KEEP"

    filter {
      behavior = "DROP"
      condition {
        action_condition {
          action = "COUNT"
        }
      }
      requirement = "MEETS_ANY"
    }
  }
}




############################################
# ATTACH API GATEWAY REGIONAL WAF
# Purpose: Activates WAF shielding on the Dev stage
# Compliance: FedRAMP SC-5/SC-7, CJIS 5.5
############################################
# resource "aws_wafv2_web_acl_association" "apigw_stage" {
#   # Only creates the association if a valid stage ARN was successfully provided
#   count        = var.target_apigw_stage_arn != null ? 1 : 0
  
#   resource_arn = var.target_apigw_stage_arn
#   web_acl_arn  = aws_wafv2_web_acl.apigw.arn

#   # Explicit dependency guarantees logs exist before traffic starts routing
#   depends_on = [
#     aws_cloudwatch_log_group.waf_apigw
#   ]
# }

