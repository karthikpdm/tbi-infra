# resource "aws_iam_role" "apigw_cloudwatch_role" {
#   name = "apigateway-cloudwatch-role-${var.environment}"

#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       {
#         Effect = "Allow"
#         Principal = {
#           Service = "apigateway.amazonaws.com"
#         }
#         Action = "sts:AssumeRole"
#       }
#     ]
#   })
# }

# resource "aws_iam_role_policy" "apigw_cloudwatch_policy" {
#   role = aws_iam_role.apigw_cloudwatch_role.id

#   policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       {
#         Effect = "Allow"
#         Action = [
#           "logs:CreateLogGroup",
#           "logs:CreateLogStream",
#           "logs:DescribeLogGroups",
#           "logs:DescribeLogStreams",
#           "logs:PutLogEvents",
#           "logs:GetLogEvents",
#           "logs:FilterLogEvents"
#         ]
#         # Resource = "*"
#         Resource = "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/apigateway/*"
#       }
#     ]
#   })
# }

# resource "aws_api_gateway_account" "this" {
#   cloudwatch_role_arn = aws_iam_role.apigw_cloudwatch_role.arn
# }