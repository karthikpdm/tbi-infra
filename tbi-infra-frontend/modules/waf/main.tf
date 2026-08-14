
############################################
# COGNITO WAF — REGIONAL SCOPE
# Protects the Cognito User Pool hosted UI and auth endpoints from attacks
# scope = REGIONAL — required for Cognito

#
# Rules in priority order:
# 1. RateLimit    — brute force protection (100 req/5min)
# 2. GeoBlock     — allow US + IN only
# 3. CommonRules  — OWASP Top 10 (SQLi, XSS etc)
# 4. BadInputs    — known exploit patterns
# 5. AnonymousIP  — blocks TOR, VPN, proxies
# 6. IPReputation — blocks known bad IPs
# 7. BotControl   — blocks credential stuffing bots
############################################
resource "aws_wafv2_web_acl" "cognito" {
  name        = var.cognito_waf_name
  description = "WAF for Cognito User Pool - protects auth endpoints"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  ############################################
  # RULE 1: Rate Limiting
  # Blocks IPs making more than 100 requests per 5 minutes — prevents brute force and credential stuffing on auth endpoints
  ############################################
  rule {
    name     = "RateLimitRule"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit                 = 100
        aggregate_key_type    = "IP"
        evaluation_window_sec = 300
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
  # Blocks all countries except US and IN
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
      metric_name                = "${var.cognito_waf_name}-geo-block"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 3: AWS Core Rule Set
  # AWS managed rules for OWASP Top 10: SQL injection, XSS, path traversal, local/remote file inclusion etc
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

      rule_action_override {
        name = "EC2MetaDataSSRF_QUERYARGUMENTS"

        action_to_use {
          count {}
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
  # Blocks requests containing patterns that are known to exploit vulnerabilities — log4j, SSRF, path traversal patterns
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
  # Blocks requests from TOR exit nodes, VPN providers, open proxies, and hosting providers commonly used for attacks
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
  # Blocks IPs with bad reputation tracked by Amazon threat intelligence — includes known malicious IPs, botnets, scanners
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
  # Blocks automated bots targeting auth endpoints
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
# Associates the REGIONAL WAF with the Cognito User Pool ARN
############################################
resource "aws_wafv2_web_acl_association" "cognito" {
  resource_arn = var.cognito_user_pool_arn
  web_acl_arn  = aws_wafv2_web_acl.cognito.arn
}



############################################
resource "aws_cloudwatch_log_group" "waf_cognito" {
  name              = "aws-waf-logs-${var.cognito_waf_name}"
  retention_in_days = 365
  tags              = var.tags
}

############################################
# WAF LOGGING CONFIGURATION
# Streams WAF decisions to CloudWatch
# logging_filter: DROP COUNT actions
# WHY: COUNT actions are informational only —
# filtering them out reduces log noise and
# cost while keeping all BLOCK decisions
# for security analysis
############################################
resource "aws_wafv2_web_acl_logging_configuration" "cognito" {
  log_destination_configs = [aws_cloudwatch_log_group.waf_cognito.arn]
  resource_arn            = aws_wafv2_web_acl.cognito.arn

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
############################################
resource "aws_wafv2_web_acl" "amplify" {
  provider    = aws.WAF
  name        = var.amplify_waf_name
  description = "WAF for Amplify app - protects frontend"
  scope       = "CLOUDFRONT"

  default_action {
    allow {}
  }

  ############################################
  # RULE 1: Rate Limiting
  # Higher limit than Cognito (500 vs 100)
  #  Frontend has more legitimate traffic — page loads, asset requests, API calls 60 second window vs 300 for Cognito
  ############################################
  rule {
    name     = "RateLimitRule"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit                 = 500
        aggregate_key_type    = "IP"
        evaluation_window_sec = 60
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.amplify_waf_name}-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 2: Geo Block
  # Same as Cognito WAF — US and IN only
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
      metric_name                = "${var.amplify_waf_name}-geo-block"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 3: AWS Core Rule Set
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
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.amplify_waf_name}-common-rules"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 4: Known Bad Inputs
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
      metric_name                = "${var.amplify_waf_name}-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 5: Amazon IP Reputation List
  ############################################
  rule {
    name     = "AWSManagedRulesAmazonIpReputationList"
    priority = 5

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
      metric_name                = "${var.amplify_waf_name}-ip-reputation"
      sampled_requests_enabled   = true
    }
  }

  ############################################
  # RULE 6: Bot Control
  # Blocks scrapers and automated attacks
  # on the frontend — protects against
  # content scraping and DDoS bots
  ############################################
  rule {
    name     = "AWSManagedRulesBotControlRuleSet"
    priority = 6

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
      metric_name                = "${var.amplify_waf_name}-bot-control"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.amplify_waf_name}-waf"
    sampled_requests_enabled   = true
  }

  tags = var.tags
}

############################################
# ATTACH AMPLIFY WAF
# Associates the CLOUDFRONT WAF with the
# Amplify app ARN via aws.WAF provider
############################################
resource "aws_wafv2_web_acl_association" "amplify" {
  provider     = aws.WAF
  resource_arn = var.amplify_app_arn
  web_acl_arn  = aws_wafv2_web_acl.amplify.arn
}

############################################
# CLOUDWATCH LOG GROUPS FOR WAF LOGS
# Name MUST start with "aws-waf-logs-"
# WHY: AWS hard requirement — any other prefix
# causes WAFInvalidParameterException on
# PutLoggingConfiguration
# retention_in_days = 365 — 1 year retention
# for security audit and incident investigation


resource "aws_cloudwatch_log_group" "waf_amplify" {
  provider          = aws.WAF
  name              = "aws-waf-logs-${var.amplify_waf_name}"
  retention_in_days = 365
  tags              = var.tags
}



resource "aws_wafv2_web_acl_logging_configuration" "amplify" {
  provider                = aws.WAF
  log_destination_configs = [aws_cloudwatch_log_group.waf_amplify.arn]
  resource_arn            = aws_wafv2_web_acl.amplify.arn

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