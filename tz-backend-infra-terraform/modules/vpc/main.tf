############################################
# Availability Zones
############################################
data "aws_availability_zones" "available" {}
data "aws_caller_identity" "current" {}

############################################
# VPC
############################################
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(var.tags, {
    Name = var.vpc_name
  })
}

############################################
# Internet Gateway
############################################
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, {
    Name = var.internet_gateway
  })
}

############################################
# Public Subnet AZ1
############################################
#trivy:ignore:AWS-0164
resource "aws_subnet" "public_az1" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.public_subnet_az1_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = merge(var.tags, {
    Name = "${var.public_subnet}-az1"
  })
}

############################################
# Public Subnet AZ2
############################################
#trivy:ignore:AWS-0164
resource "aws_subnet" "public_az2" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.public_subnet_az2_cidr
  availability_zone       = data.aws_availability_zones.available.names[1]
  map_public_ip_on_launch = true

  tags = merge(var.tags, {
    Name = "${var.public_subnet}-az2"
  })
}

############################################
# Private Subnet AZ1
############################################
resource "aws_subnet" "private_az1" {
  vpc_id            = aws_vpc.this.id
  cidr_block        = var.private_subnet_az1_cidr
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = merge(var.tags, {
    Name = "${var.private_subnet}-az1"
  })
}

############################################
# Private Subnet AZ2
############################################
resource "aws_subnet" "private_az2" {
  vpc_id            = aws_vpc.this.id
  cidr_block        = var.private_subnet_az2_cidr
  availability_zone = data.aws_availability_zones.available.names[1]

  tags = merge(var.tags, {
    Name = "${var.private_subnet}-az2"
  })
}

############################################
# Elastic IP for NAT Gateway
# Purpose: Lambda in private subnet needs
# NAT to reach AWS services / internet
############################################
resource "aws_eip" "nat" {
  domain = "vpc"

  depends_on = [aws_internet_gateway.this]

  tags = merge(var.tags, {
    Name = "${var.company}-${var.project}-nat-eip-${var.environment}"
  })
}

############################################
# NAT Gateway
# Single NAT in Public AZ1
############################################
resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public_az1.id

  depends_on = [aws_internet_gateway.this]

  tags = merge(var.tags, {
    Name = var.nat_gateway
  })
}

############################################
# Public Route Table
############################################
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(var.tags, {
    Name = var.public_route_table
  })
}

############################################
# Public RT Association AZ1
############################################
resource "aws_route_table_association" "public_az1" {
  subnet_id      = aws_subnet.public_az1.id
  route_table_id = aws_route_table.public.id
}

############################################
# Public RT Association AZ2
############################################
resource "aws_route_table_association" "public_az2" {
  subnet_id      = aws_subnet.public_az2.id
  route_table_id = aws_route_table.public.id
}

############################################
# Private Route Table
# Routes outbound traffic through NAT GW
############################################
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this.id
  }

  tags = merge(var.tags, {
    Name = var.private_route_table
  })
}

############################################
# Private RT Association AZ1
############################################
resource "aws_route_table_association" "private_az1" {
  subnet_id      = aws_subnet.private_az1.id
  route_table_id = aws_route_table.private.id
}

############################################
# Private RT Association AZ2
############################################
resource "aws_route_table_association" "private_az2" {
  subnet_id      = aws_subnet.private_az2.id
  route_table_id = aws_route_table.private.id
}

############################################
# Lambda Security Group
# Purpose: Controls traffic for Lambda
# functions running inside the VPC
############################################
#trivy:ignore:AWS-0104
resource "aws_security_group" "lambda" {
  name        = var.security_group_lb
  description = "Security group for Lambda functions"
  vpc_id      = aws_vpc.this.id

  # No inbound — Lambda is never called directly via network
  ingress = []

  # Allow all outbound — Lambda needs to reach
  # DynamoDB, S3, SQS, Cognito, SES etc via NAT

   egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "HTTPS outbound to AWS services via NAT"
  }

  # DNS resolution — required for AWS service endpoint resolution
  egress {
    from_port   = 53
    to_port     = 53
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "DNS resolution"
  }

  tags = merge(var.tags, {
    Name = var.security_group_lb
  })
}

############################################
# VPC Endpoints (optional but recommended)
# Purpose: Avoids NAT costs for AWS service
# calls — traffic stays within AWS network
############################################

# S3 Gateway Endpoint — free, no NAT needed for S3
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = merge(var.tags, {
    Name = var.vpc_endpoint_s3
  })
}

# DynamoDB Gateway Endpoint — free, no NAT needed for DynamoDB
# Add this variable to your modules/vpc/variables.tf file first:
# variable "allowed_dynamodb_table_arns" { type = list(string) }

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  # DYNAMIC COMPLIANCE POLICY: Locks network paths strictly to the loops' tables
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowOnlyVPCGeneratedComplianceTables"
        Effect    = "Allow"
        Principal = "*"
        Action    = [
          "dynamodb:GetItem",
          "dynamodb:BatchGetItem",
          "dynamodb:PutItem",
          "dynamodb:BatchWriteItem",
          "dynamodb:UpdateItem",
          "dynamodb:DeleteItem",
          "dynamodb:Query",
          "dynamodb:Scan",
          "dynamodb:DescribeTable"
        ]
        # Injects the array of all 20+ tables automatically
        Resource = var.allowed_dynamodb_table_arns 
        
        Condition = {
          StringEquals = {
            # Strictly locks down access to your own AWS account mapping
            "aws:PrincipalAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })

  tags = merge(var.tags, {
    Name = var.vpc_endpoint_dynamodb
  })
}







############################################
# VPC FLOW LOGS
# Captures IP traffic metadata for all network
# interfaces in the VPC — required for security
# audit and incident investigation
# WHY: Fixes Trivy AWS-0178 — REJECT logs show
# blocked connection attempts which is critical
# for detecting lateral movement or exfiltration
############################################
resource "aws_cloudwatch_log_group" "vpc_flow_logs" {
  name              = "/aws/vpc/flowlogs/${var.vpc_name}"
  retention_in_days = 30
  # 30 days retention — covers most incident investigation timelines
  # increase to 90+ in production for compliance

  kms_key_id = var.cloudwatch_logs_kms_key_arn

  tags = merge(var.tags, {
    Name = "${var.vpc_name}-flow-logs"
  })
}

resource "aws_iam_role" "vpc_flow_logs" {
  name = "${var.company}-${var.project}-vpc-flow-logs-role-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "vpc-flow-logs.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "vpc_flow_logs" {
  name = "${var.company}-${var.project}-vpc-flow-logs-policy-${var.environment}"
  role = aws_iam_role.vpc_flow_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams"
      ]
      Resource = "${aws_cloudwatch_log_group.vpc_flow_logs.arn}:*"
    }]
  })
}

resource "aws_flow_log" "vpc" {
  vpc_id          = aws_vpc.this.id
  traffic_type    = "REJECT"
  # REJECT only — captures blocked traffic for security analysis
  # ALL would capture every packet — very high CloudWatch cost
  # REJECT is sufficient for threat detection and compliance

  iam_role_arn    = aws_iam_role.vpc_flow_logs.arn
  log_destination = aws_cloudwatch_log_group.vpc_flow_logs.arn

  tags = merge(var.tags, {
    Name = "${var.vpc_name}-flow-logs"
  })

  depends_on = [aws_cloudwatch_log_group.vpc_flow_logs]
}