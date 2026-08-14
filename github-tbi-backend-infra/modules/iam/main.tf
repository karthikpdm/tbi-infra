data "aws_iam_policy_document" "assume_role" {
  statement {
    sid     = "LambdaAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = var.assume_services
    }
  }
}

resource "aws_iam_role" "this" {
  name               = var.role_name
  path               = "/service-role/"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
  tags               = var.tags
}

# Attach all requested managed policies (AWS-managed or customer-managed ARNs)
resource "aws_iam_role_policy_attachment" "managed" {
  for_each   = toset(var.managed_policy_arns)
  role       = aws_iam_role.this.name
  policy_arn = each.key
}

# Attach all inline policies to the role
resource "aws_iam_role_policy" "inline" {
  for_each = var.inline_policies
  name     = each.key
  role     = aws_iam_role.this.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for stmt in each.value.statements : merge(
        {
          Sid       = stmt.sid
          Effect    = "Allow"
          Action    = stmt.actions
          Resource  = distinct(stmt.resources)
      },
      stmt.condition != null ? { Condition = stmt.condition} : {})
    ]
  })
}







