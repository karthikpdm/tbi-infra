# ############################################
# # EXISTING AMPLIFY APPLICATION
# # Retrieves manually created Amplify app
# ############################################
# data "aws_amplify_app" "this" {
#   app_id = var.amplify_app_id
# }

# ############################################
# # CLOUDWATCH LOG GROUP
# #
# # Stores Amplify security and
# # operational monitoring logs
# ############################################
# resource "aws_cloudwatch_log_group" "amplify" {
#   name              = "/aws/amplify/${var.amplify_app_id}"
#   retention_in_days = 365
#   kms_key_id        = var.cloudwatch_kms_key_arn

#   tags = var.tags
# }

# ############################################
# # AMPLIFY 4XX ERROR ALARM
# #
# # Detects:
# # - Excessive client errors
# # - Potential scanning activity
# # - Broken application links
# ############################################
# resource "aws_cloudwatch_metric_alarm" "amplify_4xx" {
#   alarm_name          = "${var.amplify_app_id}-4xx-errors"
#   comparison_operator = "GreaterThanThreshold"
#   evaluation_periods  = 1
#   metric_name         = "4xxErrors"
#   namespace           = "AWS/Amplify"
#   period              = 300
#   statistic           = "Sum"
#   threshold           = 100

#   dimensions = {
#     App = var.amplify_app_id
#   }

#   tags = var.tags
# }

# ############################################
# # AMPLIFY 5XX ERROR ALARM
# #
# # Detects:
# # - Application failures
# # - Deployment issues
# # - Service outages
# ############################################
# resource "aws_cloudwatch_metric_alarm" "amplify_5xx" {
#   alarm_name          = "${var.amplify_app_id}-5xx-errors"
#   comparison_operator = "GreaterThanThreshold"
#   evaluation_periods  = 1
#   metric_name         = "5xxErrors"
#   namespace           = "AWS/Amplify"
#   period              = 300
#   statistic           = "Sum"
#   threshold           = 10

#   dimensions = {
#     App = var.amplify_app_id
#   }

#   tags = var.tags
# }

# ############################################
# # AMPLIFY REQUEST SPIKE ALARM
# #
# # Detects:
# # - DDoS activity
# # - Traffic anomalies
# # - Unexpected traffic spikes
# ############################################
# resource "aws_cloudwatch_metric_alarm" "amplify_request_spike" {
#   alarm_name          = "${var.amplify_app_id}-request-spike"
#   comparison_operator = "GreaterThanThreshold"
#   evaluation_periods  = 1
#   metric_name         = "Requests"
#   namespace           = "AWS/Amplify"
#   period              = 300
#   statistic           = "Sum"
#   threshold           = 50000

#   dimensions = {
#     App = var.amplify_app_id
#   }

#   tags = var.tags
# }

# ############################################
# # AMPLIFY AVAILABILITY ALARM
# #
# # Detects:
# # - Frontend availability issues
# # - Service degradation
# ############################################
# resource "aws_cloudwatch_metric_alarm" "amplify_availability" {
#   alarm_name          = "${var.amplify_app_id}-availability"
#   comparison_operator = "LessThanThreshold"
#   evaluation_periods  = 1
#   metric_name         = "SuccessfulRequests"
#   namespace           = "AWS/Amplify"
#   period              = 300
#   statistic           = "Average"
#   threshold           = 95

#   dimensions = {
#     App = var.amplify_app_id
#   }

#   tags = var.tags
# }

# ############################################
# # OUTPUTS
# ############################################
# output "amplify_app_id" {
#   value = data.aws_amplify_app.this.id
# }

# output "amplify_app_arn" {
#   value = data.aws_amplify_app.this.arn
# }

# output "amplify_default_domain" {
#   value = data.aws_amplify_app.this.default_domain
# }
