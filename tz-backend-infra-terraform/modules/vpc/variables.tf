variable "company"             { type = string }
variable "project"             { type = string }
variable "environment"         { type = string }
variable "region"              { type = string }
variable "vpc_cidr"            { type = string }
variable "public_subnet_az1_cidr" {type = string}
variable "public_subnet_az2_cidr" {type = string}

variable "private_subnet_az1_cidr" {type = string}
variable "private_subnet_az2_cidr" {type = string}
# variable "availability_zone"   { type = string }
variable "tags"                { type = map(string) }

variable "vpc_name"  { type = string }
variable "internet_gateway" { type = string }
variable "public_subnet"   { type = string }
variable "private_subnet"  { type = string }
variable "nat_gateway" { type = string }
variable "public_route_table"   { type = string }
variable "private_route_table"  { type = string }
variable "security_group_lb" { type = string }
variable "vpc_endpoint_s3"   { type = string }
variable "vpc_endpoint_dynamodb"   { type = string }


variable "cloudwatch_logs_kms_key_arn" {
  description = "Customer managed KMS key ARN for CloudWatch log encryption — passed from module.kms_key.cloudwatch_kms_key_arn in root main.tf"
  type        = string
}

variable "allowed_dynamodb_table_arns" { type = list(string) }