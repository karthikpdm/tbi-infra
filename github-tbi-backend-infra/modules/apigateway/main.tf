############################################
# DATA SOURCES
# Purpose: Fetches existing AWS resource info
# that was created outside this module
############################################

data "aws_caller_identity" "current" {}


data "aws_region" "current" {}

# Looks up an existing Cognito User Pool by NAME
data "aws_cognito_user_pools" "this" {
  name = var.cognito_user_pool_name
}

# Fetches all app clients registered on the user pool
# WHY: The JWT authorizer needs the app client ID (audience) to validate tokens
data "aws_cognito_user_pool_clients" "this" {
  user_pool_id = data.aws_cognito_user_pools.this.ids[0]
}

# data "aws_amplify_app" "this" {
#   name = var.amplify_app_name
# }



data "external" "amplify" {
  program = [
    "bash",
    "-c",
    <<-EOT
      APP_ID=$(aws amplify list-apps --query "apps[?name=='${var.amplify_app_name}'].appId | [0]" --output text)

      DEFAULT_DOMAIN=$(aws amplify get-app --app-id "$APP_ID" --query "app.defaultDomain" --output text)

      echo "{\"domain\":\"https://${var.amplify_branch_name}.$${DEFAULT_DOMAIN}\"}"
    EOT
  ]
}


locals {
  allow_origins = distinct(
    concat(
      var.cors.allow_origins,
      compact([
        data.external.amplify.result.domain,
        var.custom_domain
      ])
    )
  )
}




############################################
# API GATEWAY HTTP API
# Purpose: Creates the HTTP API (not REST API) that routes all frontend requests to Lambdas
############################################

  resource "aws_apigatewayv2_api" "this" {
    name          = var.api_name
    protocol_type = "HTTP"

    cors_configuration {
      # allow_origins     = var.cors.allow_origins
      allow_origins     = local.allow_origins
      allow_headers     = var.cors.allow_headers
      allow_methods     = var.cors.allow_methods
      expose_headers    = var.cors.expose_headers
      allow_credentials = var.cors.allow_credentials
      max_age           = var.cors.max_age
    }

    tags = var.tags
  }

  #############################################
  # Authorizer (JWT Cognito)
  # Purpose: Validates Cognito JWT tokens on every protected API route automatically
  # WHY: Without this, anyone could call your Lambda endpoints without being logged in
  ############################################
  

  resource "aws_apigatewayv2_authorizer" "jwt" {
    name             = var.authorizer.name
    api_id           = aws_apigatewayv2_api.this.id
    authorizer_type  = "JWT"
    identity_sources = [var.authorizer.identity_source]

    jwt_configuration {
      audience = data.aws_cognito_user_pool_clients.this.client_ids
      issuer   = "https://cognito-idp.${data.aws_region.current.name}.amazonaws.com/${data.aws_cognito_user_pools.this.ids[0]}"
    }
  }

  ############################################
 # ROUTE MAP LOCAL
 # Purpose: Converts the routes list from tfvars into a map keyed by "METHOD /path"
 # WHY: Terraform for_each requires a map, not a list — this transformation enables creating one integration per unique route
 ############################################

  locals {
    route_map = {
      for r in var.routes :
      "${r.method} ${r.path}" => r
    }
  }

############################################
# LAMBDA INTEGRATIONS
# Purpose: Connects each API route to its specific Lambda function
# One integration is created per route
############################################

  resource "aws_apigatewayv2_integration" "lambda" {
    for_each = local.route_map

    api_id                 = aws_apigatewayv2_api.this.id
    integration_type       = "AWS_PROXY"
    integration_uri        = each.value.lambda_invoke_arn
    payload_format_version = each.value.payload_format_version
    timeout_milliseconds   = each.value.timeout_ms
  }

############################################
# API ROUTES
# Purpose: Maps HTTP method + path to a specific Lambda integration
# Also attaches JWT authorizer to protected routes
############################################
  resource "aws_apigatewayv2_route" "this" {
    for_each = local.route_map

    api_id     = aws_apigatewayv2_api.this.id
    route_key  = each.key
    target     = "integrations/${aws_apigatewayv2_integration.lambda[each.key].id}"

    authorization_type = each.value.auth ? "JWT" : "NONE"
    authorizer_id      = each.value.auth ? aws_apigatewayv2_authorizer.jwt.id : null
  }

############################################
# CLOUDWATCH LOG GROUP FOR API ACCESS LOGS
# Purpose: Stores every API request/response
# Only created if enable_apigw_access_logs = true in tfvars
############################################

  resource "aws_cloudwatch_log_group" "apigw_access_logs" {
    count = var.enable_apigw_access_logs ? 1 : 0

    name              = "/aws/apigateway/${var.api_name}-${var.environment}-access-logs"
    retention_in_days = var.apigw_log_retention_days
    kms_key_id = var.cloudwatch_logs_kms_key_arn
  }

#############################################
# Stages (default & environment)
# Purpose: The catch-all stage that handles all requests not matched by a named stage auto_deploy = true means changes go live immediately without manual deployment
#############################################
#trivy:ignore:AWS-0001
resource "aws_apigatewayv2_stage" "default" {
  count       = var.stages.create_default ? 1 : 0
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = var.stages.default_auto_deploy

  # Access Logging
  dynamic "access_log_settings" {
  for_each = var.enable_apigw_access_logs ? [1] : []

  content {
    destination_arn = aws_cloudwatch_log_group.apigw_access_logs[0].arn

    format = jsonencode({
      requestId      = "$context.requestId"
      ip             = "$context.identity.sourceIp"
      requestTime    = "$context.requestTime"
      httpMethod     = "$context.httpMethod"
      routeKey       = "$context.routeKey"
      status         = "$context.status"
      protocol       = "$context.protocol"
      responseLength = "$context.responseLength"
    })
  }
}

  tags = var.tags
}


############################################
# ENVIRONMENT STAGE (test/dev/prod)
# Purpose: Named stage for specific environment
############################################
#trivy:ignore:AWS-0001
resource "aws_apigatewayv2_stage" "dev" {
  count       = var.stages.create_env ? 1 : 0
  api_id      = aws_apigatewayv2_api.this.id
  name        = var.stage
  auto_deploy = var.stages.env_auto_deploy

  # Access Logging
  dynamic "access_log_settings" {
  for_each = var.enable_apigw_access_logs ? [1] : []

  content {
    destination_arn = aws_cloudwatch_log_group.apigw_access_logs[0].arn

    format = jsonencode({
      requestId      = "$context.requestId"
      ip             = "$context.identity.sourceIp"
      requestTime    = "$context.requestTime"
      httpMethod     = "$context.httpMethod"
      routeKey       = "$context.routeKey"
      status         = "$context.status"
      protocol       = "$context.protocol"
      responseLength = "$context.responseLength"
    })
  }
}

  tags = var.tags
}

############################################
# LAMBDA INVOKE PERMISSIONS
# Purpose: Grants API Gateway permission to invoke each Lambda function
# WHY: Lambda denies all invocations by default API Gateway needs explicit Allow permission
# One permission resource is created per route
############################################

resource "aws_lambda_permission" "apigw_invoke" {
  for_each = local.route_map

  statement_id = "AllowInvokeFromHttpApi-${replace(replace(
    replace(
      replace(
        replace(
        each.key, " ", "_"),
      "/", "_"),
    "{", ""),
    "}", ""),
  "+", "")}"

  action        = "lambda:InvokeFunction"
  function_name = each.value.lambda_function_arn
  principal     = "apigateway.amazonaws.com"

  source_arn = "${aws_apigatewayv2_api.this.execution_arn}/*/*"
}