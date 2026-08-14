############################################
# GLUE CRAWLER IAM ROLE
# Service role assumed by the Glue crawler to access DynamoDB, Glue catalog, KMS, and CloudWatch
############################################

resource "aws_iam_role" "glue_crawler_role" {
  name = "${var.glue_crawler_role_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "glue.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = var.tags
}

# GLUE CRAWLER POLICY — DynamoDB + Glue Catalog Grants the crawler permission to scan the target DynamoDB table and read/write the Glue catalog
resource "aws_iam_role_policy" "glue_crawler_policy" {
  role = aws_iam_role.glue_crawler_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [

      # DynamoDB read for crawler
      {
        Sid    = "DynamoDBReadAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:Scan",
          "dynamodb:DescribeTable"
        ]
        Resource = "arn:aws:dynamodb:${var.region}:${var.account_id}:table/${var.quicksight_dynamodb_table_name}"
      },

      # Glue Catalog, Database, Tables, Crawler
      {
        Sid    = "GlueCrawlerAccess"
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetDatabases",
          "glue:GetTable",
          "glue:GetTables",
          "glue:CreateTable",
          "glue:UpdateTable",
          "glue:GetPartition",
          "glue:GetPartitions",
          "glue:BatchCreatePartition",
          "glue:UpdatePartition",
          "glue:GetCrawler",
          "glue:GetCrawlers",
          "glue:StartCrawler",
          "glue:StopCrawler"
        ]
        Resource = [
          "arn:aws:glue:${var.region}:${var.account_id}:catalog",
          "arn:aws:glue:${var.region}:${var.account_id}:database/${var.glue_catalog_database_name}",
          "arn:aws:glue:${var.region}:${var.account_id}:table/${var.glue_catalog_database_name}/*",
          "arn:aws:glue:${var.region}:${var.account_id}:crawler/*"
        ]
      }
    ]
  })
}

############################################
# GLUE SECURITY CONFIG POLICY
# Grants the crawler permission to read the Glue security configuration it is attached to
# WHY: Without this the crawler fails even though it shows READY — actual run is marked FAILED
############################################

resource "aws_iam_role_policy" "glue_crawler_security_config" {
  name = "tbi-dems-glue-crawler-security-config-${var.environment}"
  role = aws_iam_role.glue_crawler_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "GlueReadSecurityConfiguration"
        Effect = "Allow"
        Action = [
          "glue:GetSecurityConfiguration"
        ]
        Resource = "*"
      }
    ]
  })
}

############################################
# GLUE KMS ACCESS POLICY
# Grants the crawler permission to use the Glue KMS key for encrypting job bookmarks,CloudWatch logs, and S3 spill data
############################################
resource "aws_iam_role_policy" "glue_kms_access" {
  name = "tbi_dems_glue_kms_access_policy"
  role = aws_iam_role.glue_crawler_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "GlueKmsAccess"
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = aws_kms_key.glue.arn
      }
    ]
  })
}

############################################
# ── NEW: CloudWatch Logs access for Glue crawler ──────────
# Glue crawler writes logs to /aws-glue/crawlers-role/<role-name>/<crawler-name>
# Without this → crawler fails with AccessDeniedException on logs:PutLogEvents
# Even though crawler shows READY state, the actual run is marked FAILED
############################################

resource "aws_iam_role_policy" "glue_cloudwatch_logs" {
  name = "tbi_dems_glue_cloudwatch_logs_policy"
  role = aws_iam_role.glue_crawler_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "GlueCloudWatchLogsAccess"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:AssociateKmsKey"
        ]
        Resource = [
          "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws-glue/*",
          "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws-glue/*:log-stream:*"
        ]
      }
    ]
  })
}


############################################
# Glue Connection (Athena Federated)
# Creates a DynamoDB-type Glue connection that the Athena connector Lambda uses to query DynamoDB tables through federated SQL
############################################
resource "aws_glue_connection" "athena_dynamodb_connection" {
  name = "${var.glue_connection_name}"

  connection_type = "DYNAMODB"
  connection_properties = {}

  athena_properties = {
    spill_bucket             = var.athena_spill_bucket
    spill_prefix             = var.athena_spill_prefix
    disable_spill_encryption = "false"
    lambda_function_arn      = "arn:aws:lambda:${var.region}:${var.account_id}:function:${var.company}_${var.project}_athena_connector_${var.environment}"
  }

  tags = var.tags
}


############################################
# GLUE CATALOG DATABASE
# Creates the database in the Glue Data Catalog that stores the schema discovered by the crawler
# location_uri = "dynamo-db-flag" tells Glue this database maps to a DynamoDB source
############################################


resource "aws_glue_catalog_database" "dynamodb_db" {
  name = "${var.glue_catalog_database_name}"
  location_uri = "dynamo-db-flag"
  tags = var.tags
}





############################################
# GLUE KMS KEY
# Customer managed KMS key used to encrypt Glue CloudWatch logs, job bookmarks, and S3 data
# Key policy grants access to root, crawler role, and CloudWatch Logs service
############################################
resource "aws_kms_key" "glue" {
  description         = "KMS key for Glue security configuration and S3 encryption"
  enable_key_rotation = true

  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [

      {
        Sid    = "EnableRootAccess"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },

      
      {
        Sid    = "AllowGlueRoleKmsAccess"
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.glue_crawler_role.arn
        }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = "*"
      },

      
      {
        Sid    = "AllowCloudWatchLogsKmsAccess"
        Effect = "Allow"
        Principal = {
          Service = "logs.${var.region}.amazonaws.com"
        }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:GenerateDataKey",
          "kms:DescribeKey",
          "kms:GenerateDataKeyWithoutPlaintext"
        ]
        Resource = "*"
        Condition = {
          ArnLike = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:${var.region}:${var.account_id}:*"
          }
        }
      }
    ]
  })
}

############################################
# GLUE KMS KEY ALIAS
# Human-readable alias for the Glue KMS key
############################################
resource "aws_kms_alias" "glue" {
  name          = "alias/${var.company}_${var.project}_kms_glue1_${var.environment}"
  target_key_id = aws_kms_key.glue.key_id
}



############################################
# GLUE SECURITY CONFIGURATION
# Enforces KMS encryption on all three Glue data channels — CloudWatch logs, job bookmarks,and S3 output — using the Glue KMS key above
############################################
resource "aws_glue_security_configuration" "glue_security" {
  name = "${var.company}-${var.project}-glue-security-${var.environment}"

  encryption_configuration {

    cloudwatch_encryption {
      cloudwatch_encryption_mode = "SSE-KMS"
      kms_key_arn                = aws_kms_key.glue.arn
    }

    
    job_bookmarks_encryption {
      job_bookmarks_encryption_mode = "CSE-KMS"
      kms_key_arn                   = aws_kms_key.glue.arn
    }


    s3_encryption {
      s3_encryption_mode = "SSE-KMS"
      kms_key_arn        = aws_kms_key.glue.arn
    }
  }
}

############################################
# GLUE CRAWLER
# Connects to DynamoDB, discovers the table schema, and writes it to the Glue catalog database
# WHY: Athena needs the schema in Glue catalog to execute SQL queries against DynamoDB
############################################
resource "aws_glue_crawler" "dynamodb_crawler" {
  name          = "${var.glue_crawler_name}"
  database_name = aws_glue_catalog_database.dynamodb_db.name
  role          = aws_iam_role.glue_crawler_role.arn

  security_configuration = aws_glue_security_configuration.glue_security.name

  dynamodb_target {
    path     = var.quicksight_dynamodb_table_name
    scan_all = true
  }

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }

  recrawl_policy {
    recrawl_behavior = "CRAWL_EVERYTHING"
  }

  configuration = jsonencode({
    Version = 1.0
    CrawlerOutput = {
      Partitions = {
        AddOrUpdateBehavior = "InheritFromTable"
      }
    }
    Grouping = {
      TableGroupingPolicy = "CombineCompatibleSchemas"
    }
  })

  tags = var.tags

  depends_on = [
    aws_glue_connection.athena_dynamodb_connection,
    aws_iam_role.glue_crawler_role,
    aws_glue_security_configuration.glue_security
  ]
}



############################################
# POST-CRAWL DATETIME FORMAT FIX
# Runs the crawler and then patches the Glue catalog table to add datetimeFormatMapping
# WHY: QuickSight cannot parse event_timestamp as DATETIME without this mapping — it shows as a string instead of a date field
# Runs every time the crawler ID or table name changes
############################################

resource "null_resource" "fix_glue_datetime_format" {

  triggers = {
    crawler_id    = aws_glue_crawler.dynamodb_crawler.id
    database_name = aws_glue_catalog_database.dynamodb_db.name
    table_name    = var.quicksight_dynamodb_table_name
    region        = var.region
  }

  depends_on = [
    aws_glue_crawler.dynamodb_crawler,
    aws_glue_catalog_database.dynamodb_db
  ]

  # ══════════════════════════════════════════════════════════
  # WINDOWS BLOCK — Comment this out when running on Linux
  # ══════════════════════════════════════════════════════════
  # provisioner "local-exec" {
  #   interpreter = ["PowerShell", "-Command"]
  #   command     = <<-EOT
  #     Write-Host "Starting Glue crawler..."
  #     aws glue start-crawler `
  #       --name "${aws_glue_crawler.dynamodb_crawler.name}" `
  #       --region "${var.region}"

  #     Write-Host "Waiting for crawler to complete..."
  #     do {
  #       Start-Sleep -Seconds 15
  #       $crawler = aws glue get-crawler `
  #         --name "${aws_glue_crawler.dynamodb_crawler.name}" `
  #         --region "${var.region}" | ConvertFrom-Json
  #       $state = $crawler.Crawler.State
  #       Write-Host "Crawler state: $state"
  #     } while ($state -ne "READY")

  #     $lastStatus = $crawler.Crawler.LastCrawl.Status
  #     Write-Host "Last crawl status: $lastStatus"
  #     if ($lastStatus -eq "FAILED") {
  #       $errorMsg = $crawler.Crawler.LastCrawl.ErrorMessage
  #       Write-Host "ERROR: Crawler failed! $errorMsg"
  #       throw "Crawler failed: $errorMsg"
  #     }
  #     if ($lastStatus -eq "CANCELLED") {
  #       throw "Crawler was cancelled!"
  #     }
  #     Write-Host "Crawler completed successfully!"

  #     Write-Host "Getting existing Glue table config..."
  #     $table = aws glue get-table `
  #       --database-name "${aws_glue_catalog_database.dynamodb_db.name}" `
  #       --name "${var.quicksight_dynamodb_table_name}" `
  #       --region "${var.region}" | ConvertFrom-Json

  #     if ($table.Table.Parameters.datetimeFormatMapping) {
  #       Write-Host "datetimeFormatMapping already exists — skipping!"
  #     } else {
  #       Write-Host "Adding datetimeFormatMapping..."

  #       $tableInput = @{
  #         Name              = $table.Table.Name
  #         StorageDescriptor = $table.Table.StorageDescriptor
  #         Parameters        = $table.Table.Parameters
  #         TableType         = $table.Table.TableType
  #       }

  #       $tableInput.Parameters | Add-Member `
  #         -NotePropertyName "datetimeFormatMapping" `
  #         -NotePropertyValue "event_timestamp=yyyy-MM-dd HH:mm:ss" `
  #         -Force

  #       $tableInputJson = $tableInput | ConvertTo-Json -Depth 20 -Compress
  #       [System.IO.File]::WriteAllText("$PWD/table_input.json", $tableInputJson)

  #       aws glue update-table `
  #         --database-name "${aws_glue_catalog_database.dynamodb_db.name}" `
  #         --region "${var.region}" `
  #         --table-input file://table_input.json

  #       Remove-Item table_input.json -ErrorAction SilentlyContinue
  #       Write-Host "datetimeFormatMapping added successfully!"
  #     }

  #     $verify = aws glue get-table `
  #       --database-name "${aws_glue_catalog_database.dynamodb_db.name}" `
  #       --name "${var.quicksight_dynamodb_table_name}" `
  #       --region "${var.region}" `
  #       --query "Table.Parameters.datetimeFormatMapping" | ConvertFrom-Json

  #     Write-Host "datetimeFormatMapping: $verify"
  #     Write-Host "Done! event_timestamp will now work as DATETIME!"
  #   EOT
  # }
  # ══════════════════════════════════════════════════════════
  # END WINDOWS BLOCK
  # ══════════════════════════════════════════════════════════


  # ══════════════════════════════════════════════════════════
  # LINUX BLOCK — Comment this out when running on Windows
  # ══════════════════════════════════════════════════════════
  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      CRAWLER_NAME="${aws_glue_crawler.dynamodb_crawler.name}"
      REGION="${var.region}"
      DB_NAME="${aws_glue_catalog_database.dynamodb_db.name}"
      TABLE_NAME="${var.quicksight_dynamodb_table_name}"

      echo "Starting Glue crawler..."
      aws glue start-crawler --name "$CRAWLER_NAME" --region "$REGION"

      echo "Waiting for crawler to complete..."
      while true; do
        sleep 15
        STATE=$(aws glue get-crawler --name "$CRAWLER_NAME" --region "$REGION" --query "Crawler.State" --output text)
        echo "Crawler state: $STATE"
        if [ "$STATE" = "READY" ]; then
          break
        fi
      done

      LAST_STATUS=$(aws glue get-crawler --name "$CRAWLER_NAME" --region "$REGION" --query "Crawler.LastCrawl.Status" --output text)
      echo "Last crawl status: $LAST_STATUS"
      if [ "$LAST_STATUS" = "FAILED" ]; then
        ERROR_MSG=$(aws glue get-crawler --name "$CRAWLER_NAME" --region "$REGION" --query "Crawler.LastCrawl.ErrorMessage" --output text)
        echo "ERROR: Crawler failed! $ERROR_MSG"
        exit 1
      fi
      if [ "$LAST_STATUS" = "CANCELLED" ]; then
        echo "ERROR: Crawler was cancelled!"
        exit 1
      fi
      echo "Crawler completed successfully!"

      echo "Getting existing Glue table config..."
      EXISTING=$(aws glue get-table --database-name "$DB_NAME" --name "$TABLE_NAME" --region "$REGION" --query "Table.Parameters.datetimeFormatMapping" --output text 2>/dev/null || echo "")

      if [ -n "$EXISTING" ] && [ "$EXISTING" != "None" ]; then
        echo "datetimeFormatMapping already exists: $EXISTING — skipping!"
      else
        echo "Adding datetimeFormatMapping..."

        NAME=$(aws glue get-table --database-name "$DB_NAME" --name "$TABLE_NAME" --region "$REGION" --query "Table.Name" --output text)
        TABLE_TYPE=$(aws glue get-table --database-name "$DB_NAME" --name "$TABLE_NAME" --region "$REGION" --query "Table.TableType" --output text)
        STORAGE=$(aws glue get-table --database-name "$DB_NAME" --name "$TABLE_NAME" --region "$REGION" --query "Table.StorageDescriptor" --output json)
        PARAMS=$(aws glue get-table --database-name "$DB_NAME" --name "$TABLE_NAME" --region "$REGION" --query "Table.Parameters" --output json)

        PARAMS_UPDATED=$(echo "$PARAMS" | sed 's/}$/,"datetimeFormatMapping":"event_timestamp=yyyy-MM-dd HH:mm:ss"}/')

        TABLE_INPUT_FILE="$PWD/table_input.json"
        printf '{"Name":"%s","StorageDescriptor":%s,"Parameters":%s,"TableType":"%s"}' "$NAME" "$STORAGE" "$PARAMS_UPDATED" "$TABLE_TYPE" > "$TABLE_INPUT_FILE"

        aws glue update-table --database-name "$DB_NAME" --region "$REGION" --table-input "file://$TABLE_INPUT_FILE"
        rm -f "$TABLE_INPUT_FILE"
        echo "datetimeFormatMapping added successfully!"
      fi

      VERIFY=$(aws glue get-table --database-name "$DB_NAME" --name "$TABLE_NAME" --region "$REGION" --query "Table.Parameters.datetimeFormatMapping" --output text)
      echo "datetimeFormatMapping: $VERIFY"
      echo "Done! event_timestamp will now work as DATETIME!"
    EOT
  }
  # ══════════════════════════════════════════════════════════
  # END LINUX BLOCK
  # ══════════════════════════════════════════════════════════
}