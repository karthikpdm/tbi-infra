output "vpc_id" {
  value       = aws_vpc.this.id
  description = "ID of the VPC"
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value = [
    aws_subnet.private_az1.id,
    aws_subnet.private_az2.id
  ]
}


output "public_subnet_ids" {
  description = "Public subnet IDs"
  value = [
    aws_subnet.public_az1.id,
    aws_subnet.public_az2.id
  ]
}


output "lambda_security_group_id" {
  value       = aws_security_group.lambda.id
  description = "Security group ID for Lambda functions"
}

output "nat_gateway_id" {
  value       = aws_nat_gateway.this.id
  description = "ID of the NAT gateway"
}

output "internet_gateway_id" {
  value       = aws_internet_gateway.this.id
  description = "ID of the internet gateway"
}

output "s3_vpc_endpoint_id" {
  value       = aws_vpc_endpoint.s3.id
  description = "ID of the S3 VPC gateway endpoint"
}

output "dynamodb_vpc_endpoint_id" {
  value       = aws_vpc_endpoint.dynamodb.id
  description = "ID of the DynamoDB VPC gateway endpoint"
}

output "flow_log_id" {
  description = "VPC Flow Log ID — captures REJECT traffic for security audit and Trivy AWS-0178 compliance"
  value       = aws_flow_log.vpc.id
}