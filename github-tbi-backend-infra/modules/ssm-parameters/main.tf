resource "aws_ssm_parameter" "params" {
  name        = var.name
  type  = "String"
  value = jsonencode(var.value)   
  description = var.description
  tags        = var.tags
}