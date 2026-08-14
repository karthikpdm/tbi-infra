############################################
# QUICKSIGHT MODULE — main.tf
############################################

############################################
# PROVIDER REQUIREMENT
# Declares that this module expects a second AWS provider aliased as "aws.identity"
# WHY: QuickSight groups and users must always be created in us-east-1 regardless of the deployment region — the identity provider forces us-east-1 for all QuickSight resources
############################################
terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      configuration_aliases = [aws.identity]
    }
  }
}


############################################
# LOCALS
# Centralises QuickSight group names, account ID,region, and bundle zip path so they are defined once and referenced consistently throughout
############################################
locals {
  namespace      = "default"
  admin_group    = var.qs_admin_group_name
  readonly_group = var.qs_readonly_group_name
  aws_account_id = var.account_id
  region         = var.region
  bundle_zip     = var.bundle_zip_path
  import_job_id  = "tbi-dems-${substr(filemd5(local.bundle_zip), 0, 8)}"
  # import_job_id uses first 8 chars of bundle zip MD5
  # ensures a unique stable job ID per zip file version
}


############################################
# QUICKSIGHT SERVICE ROLE — DATA SOURCE
# References the existing QuickSight service role
# WHY: QuickSight creates this role automatically during account setup — Terraform references it to attach the inline policy rather than recreating it
############################################
data "aws_iam_role" "quicksight_service_role" {
  name = "aws-quicksight-service-role-v0"
}


############################################
# QUICKSIGHT SERVICE ROLE INLINE POLICY
# Grants QuickSight permission to query Athena,read Glue catalog, access S3 result buckets,invoke the Athena connector Lambda, and useLake Formation for data access control
# WHY: QuickSight cannot access DynamoDB data through Athena without these permissions
############################################
resource "aws_iam_role_policy" "quicksight_policy" {
  name = "quicksight-policy"
  role = data.aws_iam_role.quicksight_service_role.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AthenaAccess"
        Effect = "Allow"
        Action = [
          "athena:BatchGetQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults",
          "athena:GetQueryResultsStream",
          "athena:ListQueryExecutions",
          "athena:StartQueryExecution",
          "athena:StopQueryExecution",
          "athena:ListWorkGroups",
          "athena:GetWorkGroup",
          "athena:GetDataCatalog",
          "athena:GetDatabase",
          "athena:GetTableMetadata",
          "athena:ListDataCatalogs",
          "athena:ListDatabases",
          "athena:ListTableMetadata"
        ]
        Resource = [
          "arn:aws:athena:${var.region}:${var.account_id}:workgroup/${var.athena_workgroup_name}",
          "arn:aws:athena:${var.region}:${var.account_id}:datacatalog/AwsDataCatalog",
          "arn:aws:athena:${var.region}:${var.account_id}:datacatalog/${var.athena_catalog_name}"
        ]
      },
      {
        Sid    = "GlueReadAccess"
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetDatabases",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetPartition",
          "glue:GetPartitions",
          "glue:BatchGetPartition",
          "glue:GetCatalogImportStatus",
          "glue:GetCatalog",
          "glue:GetCatalogs",
          "glue:GetConnection"
        ]
        Resource = [
          "arn:aws:glue:${var.region}:${var.account_id}:catalog",
          "arn:aws:glue:${var.region}:${var.account_id}:database/${var.glue_database_name}",
          "arn:aws:glue:${var.region}:${var.account_id}:table/${var.glue_database_name}/*",
          "arn:aws:glue:${var.region}:${var.account_id}:connection/${var.glue_connection_name}"
        ]
      },
      {
        Sid    = "S3AthenaResultsAndSpillAccess"
        Effect = "Allow"
        Action = [
          "s3:GetBucketLocation",
          "s3:GetObject",
          "s3:ListBucket",
          "s3:ListBucketMultipartUploads",
          "s3:ListMultipartUploadParts",
          "s3:AbortMultipartUpload",
          "s3:PutObject",
          "s3:PutObjectAcl",
          "s3:GetBucketAcl",
          "s3:GetObjectVersion",
          "s3:GetLifecycleConfiguration",
          "s3:PutLifecycleConfiguration",
          "s3:DeleteObject"
        ]
        Resource = [
          "arn:aws:s3:::${var.athena_results_bucket}",
          "arn:aws:s3:::${var.athena_results_bucket}/*"
        ]
      },
      {
        Sid      = "S3ListAllBuckets"
        Effect   = "Allow"
        Action   = ["s3:ListAllMyBuckets"]
        Resource = "arn:aws:s3:::*"
        # Required for QuickSight S3 bucket discovery UI
      },
      {
        Sid    = "LambdaConnectorInvoke"
        Effect = "Allow"
        Action = ["lambda:InvokeFunction"]
        Resource = [
          "arn:aws:lambda:${var.region}:${var.account_id}:function:${var.company}-${var.project}-athena-connector-${var.environment}",
          "arn:aws:lambda:${var.region}:${var.account_id}:function:${var.company}-${var.project}-athena-connector-${var.environment}:*"
          # Includes versioned ARN — QuickSight may invoke specific Lambda versions
        ]
      },
      {
        Sid      = "LakeFormationAccess"
        Effect   = "Allow"
        Action   = ["lakeformation:GetDataAccess"]
        Resource = "*"
        # Required when Glue catalog tables are governed by Lake Formation
      }
    ]
  })

  # lifecycle {
  #   prevent_destroy = true
  # }
  # Commented out — re-enable in production to prevent accidental
  # policy deletion breaking the QuickSight dashboard
}



############################################
# QUICKSIGHT ADMIN GROUP
# Creates the admin group in QuickSight default namespace 
# WHY: QuickSight identity management always lives in us-east-1 regardless of deployment region
############################################
resource "aws_quicksight_group" "admin" {
  provider       = aws.identity
  aws_account_id = local.aws_account_id
  namespace      = local.namespace
  group_name     = local.admin_group
  description    = "TBI Admin - full permissions"
}

# QUICKSIGHT READONLY GROUP
resource "aws_quicksight_group" "readonly" {
  provider       = aws.identity
  aws_account_id = local.aws_account_id
  namespace      = local.namespace
  group_name     = local.readonly_group
  description    = "TBI Readonly - read only permissions"
}



################################################################################################################

resource "null_resource" "bundle_import" {
  depends_on = [
    aws_quicksight_group.admin,
    aws_quicksight_group.readonly,
    data.aws_iam_role.quicksight_service_role
  ]

  triggers = {
    always_run                     = timestamp()
    account_id                     = local.aws_account_id
    region                         = local.region
    bundle_path                    = local.bundle_zip
    dashboard_id                   = var.qs_dashboard_id
    analysis_id                    = var.qs_analysis_id
    dataset_caseevent_id           = var.qs_dataset_caseevent_id
    dataset_caseeventlogtemp_id    = var.qs_dataset_caseeventlogtemp_id
    datasource_caseevent_id        = var.qs_datasource_caseevent_id
    datasource_caseeventlogtemp_id = var.qs_datasource_caseeventlogtemp_id
  }

  lifecycle {
    ignore_changes = [triggers["always_run"]]
  }

  # ══════════════════════════════════════════════════════════
  # WINDOWS CREATE — Comment this out when running on Linux
  # ══════════════════════════════════════════════════════════
  # provisioner "local-exec" {
  #   when        = create
  #   interpreter = ["PowerShell", "-Command"]
  #   command     = <<-EOT
  #     $ACCOUNT      = "${local.aws_account_id}"
  #     $REGION       = "${local.region}"
  #     $DASHBOARD_ID = "${var.qs_dashboard_id}"

  #     Write-Host "Checking if dashboard exists: $DASHBOARD_ID"

  #     $existing = aws quicksight describe-dashboard `
  #       --aws-account-id $ACCOUNT `
  #       --dashboard-id $DASHBOARD_ID `
  #       --region $REGION 2>$null | ConvertFrom-Json

  #     if ($existing.Dashboard.DashboardId -eq $DASHBOARD_ID) {
  #       Write-Host "Dashboard already exists — skipping import!"
  #       exit 0
  #     }

  #     Write-Host "Dashboard not found — starting fresh import!"
  #     $JOB_ID = "tbi-dems-$(Get-Date -Format 'yyyyMMddHHmmss')"
  #     Write-Host "Job ID: $JOB_ID"

  #     $bytes      = [System.IO.File]::ReadAllBytes("${local.bundle_zip}")
  #     $b64        = [System.Convert]::ToBase64String($bytes)
  #     $sourcePath = "$PWD/bundle_source.json"
  #     [System.IO.File]::WriteAllText($sourcePath, '{"Body":"' + $b64 + '"}', [System.Text.UTF8Encoding]::new($false))
  #     $sourceFwd  = (Resolve-Path $sourcePath).Path.Replace("\", "/")

  #     aws quicksight start-asset-bundle-import-job `
  #       --aws-account-id $ACCOUNT `
  #       --asset-bundle-import-job-id $JOB_ID `
  #       --asset-bundle-import-source "file://$sourceFwd" `
  #       --region $REGION `
  #       --failure-action ROLLBACK

  #     Remove-Item $sourcePath -Force -ErrorAction SilentlyContinue

  #     do {
  #       Start-Sleep -Seconds 15
  #       $r      = aws quicksight describe-asset-bundle-import-job `
  #         --aws-account-id $ACCOUNT `
  #         --asset-bundle-import-job-id $JOB_ID `
  #         --region $REGION 2>$null | ConvertFrom-Json
  #       $status = $r.JobStatus
  #       Write-Host "Status: $status"
  #       if ($status -like "FAILED*") {
  #         $r.Errors | ForEach-Object { Write-Host "ERROR: $($_.Type): $($_.Message)" }
  #         throw "Import FAILED!"
  #       }
  #     } while ($status -ne "SUCCESSFUL")

  #     Write-Host "=== IMPORT SUCCESSFUL ==="
  #   EOT
  # }
  # # ══════════════════════════════════════════════════════════
  # # END WINDOWS CREATE
  # # ══════════════════════════════════════════════════════════

  # # ══════════════════════════════════════════════════════════
  # # WINDOWS DESTROY — Comment this out when running on Linux
  # # ══════════════════════════════════════════════════════════
  # provisioner "local-exec" {
  #   when        = destroy
  #   interpreter = ["PowerShell", "-Command"]
  #   command     = <<-EOT
  #     $ACCOUNT                     = "${self.triggers.account_id}"
  #     $REGION                      = "${self.triggers.region}"
  #     $DASHBOARD_ID                = "${self.triggers.dashboard_id}"
  #     $ANALYSIS_ID                 = "${self.triggers.analysis_id}"
  #     $DATASET_CASEEVENT           = "${self.triggers.dataset_caseevent_id}"
  #     $DATASET_CASEEVENTLOGTEMP    = "${self.triggers.dataset_caseeventlogtemp_id}"
  #     $DATASOURCE_CASEEVENT        = "${self.triggers.datasource_caseevent_id}"
  #     $DATASOURCE_CASEEVENTLOGTEMP = "${self.triggers.datasource_caseeventlogtemp_id}"

  #     Write-Host "=== Deleting QuickSight resources ==="
  #     aws quicksight delete-dashboard   --aws-account-id $ACCOUNT --region $REGION --dashboard-id   $DASHBOARD_ID                2>$null; Write-Host "Dashboard deleted:   $DASHBOARD_ID"
  #     aws quicksight delete-analysis    --aws-account-id $ACCOUNT --region $REGION --analysis-id    $ANALYSIS_ID                 2>$null; Write-Host "Analysis deleted:    $ANALYSIS_ID"
  #     aws quicksight delete-data-set    --aws-account-id $ACCOUNT --region $REGION --data-set-id    $DATASET_CASEEVENT           2>$null; Write-Host "Dataset deleted:     $DATASET_CASEEVENT"
  #     aws quicksight delete-data-set    --aws-account-id $ACCOUNT --region $REGION --data-set-id    $DATASET_CASEEVENTLOGTEMP    2>$null; Write-Host "Dataset deleted:     $DATASET_CASEEVENTLOGTEMP"
  #     aws quicksight delete-data-source --aws-account-id $ACCOUNT --region $REGION --data-source-id $DATASOURCE_CASEEVENT        2>$null; Write-Host "Datasource deleted:  $DATASOURCE_CASEEVENT"
  #     aws quicksight delete-data-source --aws-account-id $ACCOUNT --region $REGION --data-source-id $DATASOURCE_CASEEVENTLOGTEMP 2>$null; Write-Host "Datasource deleted:  $DATASOURCE_CASEEVENTLOGTEMP"
  #     Write-Host "=== All resources deleted ==="
  #   EOT
  # }
  # ══════════════════════════════════════════════════════════
  # END WINDOWS DESTROY
  # ══════════════════════════════════════════════════════════
# ══════════════════════════════════════════════════════════
  # LINUX CREATE — Comment this out when running on Windows
  # ══════════════════════════════════════════════════════════
provisioner "local-exec" {
    when        = create
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      ACCOUNT="${local.aws_account_id}"
      REGION="${local.region}"
      DASHBOARD_ID="${var.qs_dashboard_id}"
      BUNDLE_ZIP="${local.bundle_zip}"

      echo "Checking if dashboard exists: $DASHBOARD_ID"
      EXISTING=$(aws quicksight describe-dashboard \
        --aws-account-id "$ACCOUNT" \
        --dashboard-id "$DASHBOARD_ID" \
        --region "$REGION" \
        --query "Dashboard.DashboardId" \
        --output text 2>/dev/null || echo "")

      if [ "$EXISTING" = "$DASHBOARD_ID" ]; then
        echo "Dashboard already exists — skipping import!"
        exit 0
      fi

      echo "Dashboard not found — starting fresh import!"
      JOB_ID="tbi-dems-$(date +%Y%m%d%H%M%S)"
      echo "Job ID: $JOB_ID"

      B64=$(base64 < "$BUNDLE_ZIP" | tr -d '\n')
      SOURCE_PATH="$PWD/bundle_source.json"
      printf '{"Body":"%s"}' "$B64" > "$SOURCE_PATH"

      aws quicksight start-asset-bundle-import-job \
        --aws-account-id "$ACCOUNT" \
        --asset-bundle-import-job-id "$JOB_ID" \
        --asset-bundle-import-source "file://$SOURCE_PATH" \
        --region "$REGION" \
        --failure-action ROLLBACK

      rm -f "$SOURCE_PATH"

      while true; do
        sleep 15
        STATUS=$(aws quicksight describe-asset-bundle-import-job \
          --aws-account-id "$ACCOUNT" \
          --asset-bundle-import-job-id "$JOB_ID" \
          --region "$REGION" \
          --query "JobStatus" \
          --output text 2>/dev/null || echo "")
        echo "Status: $STATUS"
        if echo "$STATUS" | grep -q "FAILED"; then
          echo "Import FAILED!"
          exit 1
        fi
        if [ "$STATUS" = "SUCCESSFUL" ]; then
          break
        fi
      done

      echo "=== IMPORT SUCCESSFUL ==="
    EOT
  }
  # ══════════════════════════════════════════════════════════
  # END LINUX CREATE
  # ══════════════════════════════════════════════════════════


  # ══════════════════════════════════════════════════════════
  # LINUX DESTROY — Comment this out when running on Windows
  # ══════════════════════════════════════════════════════════
  provisioner "local-exec" {
    when        = destroy
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      ACCOUNT="${self.triggers.account_id}"
      REGION="${self.triggers.region}"
      DASHBOARD_ID="${self.triggers.dashboard_id}"
      ANALYSIS_ID="${self.triggers.analysis_id}"
      DATASET_CASEEVENT="${self.triggers.dataset_caseevent_id}"
      DATASET_CASEEVENTLOGTEMP="${self.triggers.dataset_caseeventlogtemp_id}"
      DATASOURCE_CASEEVENT="${self.triggers.datasource_caseevent_id}"
      DATASOURCE_CASEEVENTLOGTEMP="${self.triggers.datasource_caseeventlogtemp_id}"

      echo "=== Deleting QuickSight resources ==="
      aws quicksight delete-dashboard   --aws-account-id "$ACCOUNT" --region "$REGION" --dashboard-id   "$DASHBOARD_ID"                2>/dev/null; echo "Dashboard deleted:   $DASHBOARD_ID"
      aws quicksight delete-analysis    --aws-account-id "$ACCOUNT" --region "$REGION" --analysis-id    "$ANALYSIS_ID"                 2>/dev/null; echo "Analysis deleted:    $ANALYSIS_ID"
      aws quicksight delete-data-set    --aws-account-id "$ACCOUNT" --region "$REGION" --data-set-id    "$DATASET_CASEEVENT"           2>/dev/null; echo "Dataset deleted:     $DATASET_CASEEVENT"
      aws quicksight delete-data-set    --aws-account-id "$ACCOUNT" --region "$REGION" --data-set-id    "$DATASET_CASEEVENTLOGTEMP"    2>/dev/null; echo "Dataset deleted:     $DATASET_CASEEVENTLOGTEMP"
      aws quicksight delete-data-source --aws-account-id "$ACCOUNT" --region "$REGION" --data-source-id "$DATASOURCE_CASEEVENT"        2>/dev/null; echo "Datasource deleted:  $DATASOURCE_CASEEVENT"
      aws quicksight delete-data-source --aws-account-id "$ACCOUNT" --region "$REGION" --data-source-id "$DATASOURCE_CASEEVENTLOGTEMP" 2>/dev/null; echo "Datasource deleted:  $DATASOURCE_CASEEVENTLOGTEMP"
      echo "=== All resources deleted ==="
    EOT
  }
  # ══════════════════════════════════════════════════════════
  # END LINUX DESTROY
  # ══════════════════════════════════════════════════════════
}



################################################################################################################



resource "null_resource" "set_permissions" {
  depends_on = [
    null_resource.bundle_import,
    aws_quicksight_group.admin,
    aws_quicksight_group.readonly
  ]

  triggers = {
    always_run                     = timestamp()
    account_id                     = local.aws_account_id
    region                         = local.region
    admin_arn                      = aws_quicksight_group.admin.arn
    readonly_arn                   = aws_quicksight_group.readonly.arn
    dashboard_id                   = var.qs_dashboard_id
    analysis_id                    = var.qs_analysis_id
    dataset_caseevent_id           = var.qs_dataset_caseevent_id
    dataset_caseeventlogtemp_id    = var.qs_dataset_caseeventlogtemp_id
    datasource_caseevent_id        = var.qs_datasource_caseevent_id
    datasource_caseeventlogtemp_id = var.qs_datasource_caseeventlogtemp_id
  }

  lifecycle {
    ignore_changes = [triggers["always_run"]]
  }

  # ══════════════════════════════════════════════════════════
  # WINDOWS PERMISSIONS — Comment this out when running on Linux
  # ══════════════════════════════════════════════════════════
  # provisioner "local-exec" {
  #   interpreter = ["PowerShell", "-Command"]
  #   command     = <<-EOT
  #     $ACCOUNT  = "${local.aws_account_id}"
  #     $REGION   = "${local.region}"
  #     $ADMIN    = "${aws_quicksight_group.admin.arn}"
  #     $READONLY = "${aws_quicksight_group.readonly.arn}"

  #     $DASHBOARD_ID                = "${var.qs_dashboard_id}"
  #     $ANALYSIS_ID                 = "${var.qs_analysis_id}"
  #     $DATASET_CASEEVENT           = "${var.qs_dataset_caseevent_id}"
  #     $DATASET_CASEEVENTLOGTEMP    = "${var.qs_dataset_caseeventlogtemp_id}"
  #     $DATASOURCE_CASEEVENT        = "${var.qs_datasource_caseevent_id}"
  #     $DATASOURCE_CASEEVENTLOGTEMP = "${var.qs_datasource_caseeventlogtemp_id}"

  #     Write-Host "IDs from variables:"
  #     Write-Host "  datasource_caseevent        : $DATASOURCE_CASEEVENT"
  #     Write-Host "  datasource_caseeventlogtemp : $DATASOURCE_CASEEVENTLOGTEMP"
  #     Write-Host "  dataset_caseevent           : $DATASET_CASEEVENT"
  #     Write-Host "  dataset_caseeventlogtemp    : $DATASET_CASEEVENTLOGTEMP"
  #     Write-Host "  analysis                    : $ANALYSIS_ID"
  #     Write-Host "  dashboard                   : $DASHBOARD_ID"

  #     $SRC_ADMIN = '"quicksight:PassDataSource","quicksight:DescribeDataSourcePermissions","quicksight:UpdateDataSource","quicksight:UpdateDataSourcePermissions","quicksight:DescribeDataSource","quicksight:DeleteDataSource"'
  #     $DS_ADMIN  = '"quicksight:DeleteDataSet","quicksight:UpdateDataSetPermissions","quicksight:PutDataSetRefreshProperties","quicksight:CreateRefreshSchedule","quicksight:CancelIngestion","quicksight:PassDataSet","quicksight:UpdateRefreshSchedule","quicksight:ListRefreshSchedules","quicksight:DeleteRefreshSchedule","quicksight:DescribeDataSetRefreshProperties","quicksight:DescribeDataSet","quicksight:CreateIngestion","quicksight:DescribeRefreshSchedule","quicksight:ListIngestions","quicksight:DescribeDataSetPermissions","quicksight:UpdateDataSet","quicksight:DeleteDataSetRefreshProperties","quicksight:DescribeIngestion"'
  #     $AN_ADMIN  = '"quicksight:RestoreAnalysis","quicksight:UpdateAnalysisPermissions","quicksight:DeleteAnalysis","quicksight:DescribeAnalysisPermissions","quicksight:QueryAnalysis","quicksight:DescribeAnalysis","quicksight:UpdateAnalysis"'
  #     $DB_ADMIN  = '"quicksight:DescribeDashboard","quicksight:ListDashboardVersions","quicksight:UpdateDashboardPermissions","quicksight:QueryDashboard","quicksight:UpdateDashboard","quicksight:DeleteDashboard","quicksight:DescribeDashboardPermissions","quicksight:UpdateDashboardPublishedVersion"'
  #     $SRC_READ  = '"quicksight:DescribeDataSource","quicksight:DescribeDataSourcePermissions","quicksight:PassDataSource"'
  #     $DS_READ   = '"quicksight:DescribeDataSet","quicksight:DescribeDataSetPermissions","quicksight:PassDataSet","quicksight:DescribeIngestion","quicksight:ListIngestions"'
  #     $AN_READ   = '"quicksight:RestoreAnalysis","quicksight:UpdateAnalysisPermissions","quicksight:DeleteAnalysis","quicksight:QueryAnalysis","quicksight:DescribeAnalysisPermissions","quicksight:DescribeAnalysis","quicksight:UpdateAnalysis"'
  #     $DB_READ   = '"quicksight:DescribeDashboard","quicksight:ListDashboardVersions","quicksight:QueryDashboard"'

  #     function Set-Permission($cmd, $flag, $id, $adminActions, $readActions) {
  #       $perms     = '[{"Principal":"' + $ADMIN + '","Actions":[' + $adminActions + ']},{"Principal":"' + $READONLY + '","Actions":[' + $readActions + ']}]'
  #       $permsFile = "$env:TEMP\perm_$id.json"
  #       [System.IO.File]::WriteAllText($permsFile, $perms, [System.Text.UTF8Encoding]::new($false))
  #       aws quicksight $cmd `
  #         --aws-account-id $ACCOUNT `
  #         --region $REGION `
  #         $flag $id `
  #         --grant-permissions "file://$permsFile"
  #       Remove-Item $permsFile -Force -ErrorAction SilentlyContinue
  #       Write-Host "Done: $id"
  #     }

  #     Write-Host "=== Setting Permissions ==="
  #     Set-Permission "update-data-source-permissions" "--data-source-id" $DATASOURCE_CASEEVENT        $SRC_ADMIN $SRC_READ
  #     Set-Permission "update-data-source-permissions" "--data-source-id" $DATASOURCE_CASEEVENTLOGTEMP $SRC_ADMIN $SRC_READ
  #     Set-Permission "update-data-set-permissions"    "--data-set-id"    $DATASET_CASEEVENT           $DS_ADMIN  $DS_READ
  #     Set-Permission "update-data-set-permissions"    "--data-set-id"    $DATASET_CASEEVENTLOGTEMP    $DS_ADMIN  $DS_READ
  #     Set-Permission "update-analysis-permissions"    "--analysis-id"    $ANALYSIS_ID                 $AN_ADMIN  $AN_READ
  #     Set-Permission "update-dashboard-permissions"   "--dashboard-id"   $DASHBOARD_ID                $DB_ADMIN  $DB_READ
  #     Write-Host "=== All Permissions Done ==="
  #   EOT
  # }
  # ══════════════════════════════════════════════════════════
  # END WINDOWS PERMISSIONS
  # ══════════════════════════════════════════════════════════


  # ══════════════════════════════════════════════════════════
  # LINUX PERMISSIONS — Comment this out when running on Windows
  # ══════════════════════════════════════════════════════════
  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      ACCOUNT="${local.aws_account_id}"
      REGION="${local.region}"
      ADMIN="${aws_quicksight_group.admin.arn}"
      READONLY="${aws_quicksight_group.readonly.arn}"

      DASHBOARD_ID="${var.qs_dashboard_id}"
      ANALYSIS_ID="${var.qs_analysis_id}"
      DATASET_CASEEVENT="${var.qs_dataset_caseevent_id}"
      DATASET_CASEEVENTLOGTEMP="${var.qs_dataset_caseeventlogtemp_id}"
      DATASOURCE_CASEEVENT="${var.qs_datasource_caseevent_id}"
      DATASOURCE_CASEEVENTLOGTEMP="${var.qs_datasource_caseeventlogtemp_id}"

      echo "IDs from variables:"
      echo "  datasource_caseevent        : $DATASOURCE_CASEEVENT"
      echo "  datasource_caseeventlogtemp : $DATASOURCE_CASEEVENTLOGTEMP"
      echo "  dataset_caseevent           : $DATASET_CASEEVENT"
      echo "  dataset_caseeventlogtemp    : $DATASET_CASEEVENTLOGTEMP"
      echo "  analysis                    : $ANALYSIS_ID"
      echo "  dashboard                   : $DASHBOARD_ID"

      SRC_ADMIN='"quicksight:PassDataSource","quicksight:DescribeDataSourcePermissions","quicksight:UpdateDataSource","quicksight:UpdateDataSourcePermissions","quicksight:DescribeDataSource","quicksight:DeleteDataSource"'
      DS_ADMIN='"quicksight:DeleteDataSet","quicksight:UpdateDataSetPermissions","quicksight:PutDataSetRefreshProperties","quicksight:CreateRefreshSchedule","quicksight:CancelIngestion","quicksight:PassDataSet","quicksight:UpdateRefreshSchedule","quicksight:ListRefreshSchedules","quicksight:DeleteRefreshSchedule","quicksight:DescribeDataSetRefreshProperties","quicksight:DescribeDataSet","quicksight:CreateIngestion","quicksight:DescribeRefreshSchedule","quicksight:ListIngestions","quicksight:DescribeDataSetPermissions","quicksight:UpdateDataSet","quicksight:DeleteDataSetRefreshProperties","quicksight:DescribeIngestion"'
      AN_ADMIN='"quicksight:RestoreAnalysis","quicksight:UpdateAnalysisPermissions","quicksight:DeleteAnalysis","quicksight:DescribeAnalysisPermissions","quicksight:QueryAnalysis","quicksight:DescribeAnalysis","quicksight:UpdateAnalysis"'
      DB_ADMIN='"quicksight:DescribeDashboard","quicksight:ListDashboardVersions","quicksight:UpdateDashboardPermissions","quicksight:QueryDashboard","quicksight:UpdateDashboard","quicksight:DeleteDashboard","quicksight:DescribeDashboardPermissions","quicksight:UpdateDashboardPublishedVersion"'
      SRC_READ='"quicksight:DescribeDataSource","quicksight:DescribeDataSourcePermissions","quicksight:PassDataSource"'
      DS_READ='"quicksight:DescribeDataSet","quicksight:DescribeDataSetPermissions","quicksight:PassDataSet","quicksight:DescribeIngestion","quicksight:ListIngestions"'
      AN_READ='"quicksight:RestoreAnalysis","quicksight:UpdateAnalysisPermissions","quicksight:DeleteAnalysis","quicksight:QueryAnalysis","quicksight:DescribeAnalysisPermissions","quicksight:DescribeAnalysis","quicksight:UpdateAnalysis"'
      DB_READ='"quicksight:DescribeDashboard","quicksight:ListDashboardVersions","quicksight:QueryDashboard"'

      set_permission() {
        local CMD="$1" FLAG="$2" ID="$3" ADMIN_ACTIONS="$4" READ_ACTIONS="$5"
        PERMS_FILE="/tmp/perm_$ID.json"
        printf '[{"Principal":"%s","Actions":[%s]},{"Principal":"%s","Actions":[%s]}]' \
          "$ADMIN" "$ADMIN_ACTIONS" "$READONLY" "$READ_ACTIONS" > "$PERMS_FILE"
        aws quicksight "$CMD" --aws-account-id "$ACCOUNT" --region "$REGION" "$FLAG" "$ID" --grant-permissions "file://$PERMS_FILE"
        rm -f "$PERMS_FILE"
        echo "Done: $ID"
      }

      echo "=== Setting Permissions ==="
      set_permission "update-data-source-permissions" "--data-source-id" "$DATASOURCE_CASEEVENT"        "$SRC_ADMIN" "$SRC_READ"
      set_permission "update-data-source-permissions" "--data-source-id" "$DATASOURCE_CASEEVENTLOGTEMP" "$SRC_ADMIN" "$SRC_READ"
      set_permission "update-data-set-permissions"    "--data-set-id"    "$DATASET_CASEEVENT"           "$DS_ADMIN"  "$DS_READ"
      set_permission "update-data-set-permissions"    "--data-set-id"    "$DATASET_CASEEVENTLOGTEMP"    "$DS_ADMIN"  "$DS_READ"
      set_permission "update-analysis-permissions"    "--analysis-id"    "$ANALYSIS_ID"                 "$AN_ADMIN"  "$AN_READ"
      set_permission "update-dashboard-permissions"   "--dashboard-id"   "$DASHBOARD_ID"                "$DB_ADMIN"  "$DB_READ"
      echo "=== All Permissions Done ==="
    EOT
  }
  # ══════════════════════════════════════════════════════════
  # END LINUX PERMISSIONS
  # ══════════════════════════════════════════════════════════
}


