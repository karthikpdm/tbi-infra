############################################
# BACKUP VAULT
############################################

resource "aws_backup_vault" "vault" {
  name        = var.ddb_backup_vault_name
  kms_key_arn = var.ddb_backup_kms_key_arn

  tags = var.tags
}

############################################
# AWS BACKUP SERVICE ROLE
############################################

resource "aws_iam_role" "backup_role" {
  name = "tbi-dems-ddb-backup-role-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"

        Principal = {
          Service = "backup.amazonaws.com"
        }

        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = var.tags
}

############################################
# BACKUP POLICY
############################################

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_iam_role_policy_attachment" "restore" {
  role       = aws_iam_role.backup_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
}

############################################
# BACKUP PLAN
############################################

resource "aws_backup_plan" "backup_plan" {
  name = var.ddb_backup_plan

  rule {
    rule_name         = "tbi-dems-daily-dynamodb-backup-${var.environment}"
    target_vault_name = aws_backup_vault.vault.name

    # Daily 05:00 UTC
    schedule = "cron(0 5 * * ? *)"

    lifecycle {
      delete_after = var.retention_days
    }
  }

  tags = var.tags
}

############################################
# BACKUP SELECTION
############################################

resource "aws_backup_selection" "backup_selection" {
  iam_role_arn = aws_iam_role.backup_role.arn

  name    = "tbi-dems-dynamodb-backup-selection-${var.environment}"
  plan_id = aws_backup_plan.backup_plan.id

  resources = var.ddb_table_arns
}