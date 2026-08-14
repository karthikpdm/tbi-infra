# ============================================================================
# ROOT MODULE: ECR with Automated Docker Build & Push
# Location: modules/ecr/main.tf
# Purpose: Build Docker image from Dockerfile and push to ECR automatically
# Features: Auto-triggers on Dockerfile changes, auto-tags with commit hash
# ============================================================================



# locals {
#   # Compute git commit hash for image tag (changes = rebuild)
#   docker_tag = try(
#     data.external.git_commit.result.hash,
#     "latest"
#   )
# }

# ============================================================================
# 1. Get Git Commit Hash (for image tagging)
# ============================================================================
# This ensures image is rebuilt whenever Dockerfile or code changes
# data "external" "git_commit" {
#   program = ["bash", "-c", "cd ${var.dockerfile_path} && git rev-parse --short HEAD 2>/dev/null || echo '{\"hash\": \"latest\"}'"]
  
#   depends_on = [
#     # Force re-evaluation if Dockerfile changes
#     data.archive_file.dockerfile_build_context
#   ]
# }


# ============================================================================
# 1. Get Git Commit Hash (for image tagging)
# ============================================================================
# This structure guarantees valid JSON output format to satisfy Terraform's constraints
# data "external" "git_commit" {
#   program = [
#     "bash", 
#     "-c", 
#     "cd ${var.dockerfile_path} && HASH=$(git rev-parse --short HEAD 2>/dev/null || echo 'latest') && echo \"{\\\"hash\\\":\\\"$HASH\\\"}\""
#   ]
  
#   depends_on = [
#     data.archive_file.dockerfile_build_context
#   ]
# }


# # ============================================================================
# # 2. Create Build Context (Dockerfile + entrypoint.sh)
# # ============================================================================
# data "archive_file" "dockerfile_build_context" {
#   type        = "zip"
#   source_dir  = var.dockerfile_path
#   output_path = "${var.build_context_dir}/build-context-${md5(
#     join(",", concat(
#       [for f in fileset(var.dockerfile_path, "**/*") : "${var.dockerfile_path}/${f}:${filemd5("${var.dockerfile_path}/${f}")}"]
#     ))
#   )}.zip"
# }

# ============================================================================
# 3. ECR REPOSITORY
# ============================================================================
resource "aws_ecr_repository" "batch_zip_worker" {
  name                 = var.ecr_repository_name
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = var.kms_key_arn
  }

  tags = merge(
    var.tags,
    {
      Name        = var.ecr_repository_name
      Module      = "ecr"
      Environment = var.environment
    }
  )
}


# ============================================================================
# 1. GENERATE STABLE CONTENT HASH (Your Requested Logic)
# ============================================================================
# locals {
#   # Targets only your core container runtime asset fingerprints
#   docker_files = ["Dockerfile", "entrypoint.sh"]

#   # Generates a completely static, content-driven fingerprint 
#   # This only alters if the actual code inside Dockerfile or entrypoint.sh changes
#   container_hash = md5(join("", [
#     for f in local.docker_files : filemd5("${var.dockerfile_path}/${f}")
#   ]))
# }





locals {

  docker_build_hash = md5(join(",", [
    for f in fileset(var.dockerfile_path, "**") :
    "${f}:${filemd5("${var.dockerfile_path}/${f}")}"
  ]))

  short_hash = substr(
    local.docker_build_hash,
    length(local.docker_build_hash) - 5,
    5
  )

  image_tag = "${formatdate("YYYYMMDD", plantimestamp())}-${local.short_hash}"
}

# ============================================================================
# 2. Create Build Context (Using Stable Content Output Location)
# ============================================================================
data "archive_file" "dockerfile_build_context" {
  type        = "zip"
  source_dir  = var.dockerfile_path
  # FIXED: Static naming format keeps Terraform's caching mechanism stable across runs
  output_path = "${var.build_context_dir}/build-context-${var.environment}.zip"
}

# ============================================================================
# 3. BUILD DOCKER IMAGE (Local Docker Build)
# ============================================================================
resource "null_resource" "docker_build" {
  triggers = {
    # Tied directly to our content-aware local fingerprint
    build_hash = local.docker_build_hash
  }

  provisioner "local-exec" {
    # FIXED: Swapped out self.triggers references to eliminate update evaluation race loops
    command = <<-EOT
      cd ${var.dockerfile_path}

      docker build \
        -t ${var.ecr_repository_name}:${local.docker_build_hash} \
        .
    EOT

    environment = {
      DOCKER_BUILDKIT = "1"
    }
  }

  depends_on = [
    aws_ecr_repository.batch_zip_worker
  ]
}

# ============================================================================
# 4. TAG AND PUSH TO ECR (Local Docker Push)
# ============================================================================
resource "null_resource" "docker_push" {

  triggers = {
    build_hash     = null_resource.docker_build.triggers.build_hash
    repository_url = aws_ecr_repository.batch_zip_worker.repository_url
  }

  provisioner "local-exec" {
    command = <<-EOT
      set -e

      REPO_URL="${aws_ecr_repository.batch_zip_worker.repository_url}"


      echo "Image Tag: ${local.image_tag}"

      docker tag \
        ${var.ecr_repository_name}:$FULL_HASH \
        $REPO_URL:${local.image_tag}

      aws ecr get-login-password --region ${var.aws_region} | \
        docker login --username AWS --password-stdin $REPO_URL

      docker push $REPO_URL:${local.image_tag}

      echo "Successfully pushed:"
      echo "$REPO_URL:${local.image_tag}"

    EOT
  }

  depends_on = [
    null_resource.docker_build
  ]
}

# docker push $REPO_URL:latest
# docker tag ${var.ecr_repository_name}:$IMAGE_TAG $REPO_URL:latest
# resource "null_resource" "docker_build" {

#   triggers = {
#     build_hash = data.archive_file.dockerfile_build_context.output_md5
#   }

#   provisioner "local-exec" {
#     command = <<-EOT
#       cd ${var.dockerfile_path}

#       docker build \
#         -t ${var.ecr_repository_name}:${self.triggers.build_hash} \
#         .
#     EOT

#     environment = {
#       DOCKER_BUILDKIT = "1"
#     }
#   }

#   depends_on = [
#     aws_ecr_repository.batch_zip_worker
#   ]
# }

# ============================================================================
# 5. AUTHENTICATE TO ECR
# ============================================================================
# Get ECR login credentials
data "aws_ecr_authorization_token" "token" {
  depends_on = [
    aws_ecr_repository.batch_zip_worker
  ]
}



# resource "null_resource" "docker_push" {

#   triggers = {
#     build_hash    = null_resource.docker_build.triggers.build_hash
#     repository_url = aws_ecr_repository.batch_zip_worker.repository_url
#   }

#   provisioner "local-exec" {

#     command = <<-EOT
#       set -e

#       REPO_URL="${aws_ecr_repository.batch_zip_worker.repository_url}"
#       IMAGE_TAG="${null_resource.docker_build.triggers.build_hash}"

#       docker tag ${var.ecr_repository_name}:$IMAGE_TAG $REPO_URL:$IMAGE_TAG
#       docker tag ${var.ecr_repository_name}:$IMAGE_TAG $REPO_URL:latest

#       aws ecr get-login-password --region ${var.aws_region} | \
#         docker login --username AWS --password-stdin $REPO_URL

#       docker push $REPO_URL:$IMAGE_TAG
#       docker push $REPO_URL:latest

#       echo "Successfully pushed $REPO_URL:$IMAGE_TAG"
#     EOT
#   }

#   depends_on = [
#     null_resource.docker_build
#   ]
# }

# ============================================================================
# 7. ECR LIFECYCLE POLICY (Clean up old images)
# ============================================================================
resource "aws_ecr_lifecycle_policy" "batch_zip_worker" {
  repository = aws_ecr_repository.batch_zip_worker.name

  policy = jsonencode({
    rules = [
      {
        # FIXED: Swapped priority to 1. Specific rules evaluate first.
        rulePriority = 1
        description  = "Delete untagged images after 7 days"
        selection = {
          tagStatus          = "untagged"
          countType          = "sinceImagePushed"
          countNumber        = 7
          countUnit          = "days"
        }
        action = {
          type = "expire"
        }
      },
      {
        # FIXED: Swapped priority to 2. 'any' rules must have the lowest priority.
        rulePriority = 2
        description  = "Keep latest 10 images"
        selection = {
          tagStatus     = "any"
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}


# ============================================================================
# 8. REPOSITORY POLICY
# ============================================================================
resource "aws_ecr_repository_policy" "batch_zip_worker" {
  repository = aws_ecr_repository.batch_zip_worker.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowBatchEC2ToPullImages"
        Effect = "Allow"
        Principal = {
          # CORRECT PRACTICE: The EC2 instance profile role pulls the image, not the Batch service principal
          AWS = var.batch_ec2_instance_role_arn
        }
        Action = [
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:BatchCheckLayerAvailability"
        ]
        # REMOVED the "Resource" block entirely. It is implicit because this policy is attached directly to the repository.
      }
    ]
  })
}

# ============================================================================
# CloudWatch Log Group for Image Scanning Results
# ============================================================================
resource "aws_cloudwatch_log_group" "ecr_scan_results" {
  name              = "/aws/ecr/${var.ecr_repository_name}-scan-results-${var.environment}"
  retention_in_days = var.log_retention_days

  kms_key_id = var.cloudwatch_kms_key_arn

  tags = merge(
    var.tags,
    {
      Name   = "${var.ecr_repository_name}-scan-logs"
      Module = "batch-ecr"
    }
  )
}

# # ============================================================================
# # (Optional) EventBridge Rule for ECR Image Push Notifications
# # ============================================================================
# # Useful for triggering Batch job definition updates automatically
# resource "aws_cloudwatch_event_rule" "ecr_image_push" {
#   count           = var.enable_push_notifications ? 1 : 0
#   name_prefix     = "${var.ecr_repository_name}-push-"
#   description     = "Trigger on ${var.ecr_repository_name} image push"
#   event_bus_name  = "default"

#   event_pattern = jsonencode({
#     source      = ["aws.ecr"]
#     detail-type = ["ECR Image Action"]
#     detail = {
#       action        = ["PUSH"]
#       result        = ["SUCCESS"]
#       repository-name = [var.ecr_repository_name]
#     }
#   })

#   tags = var.tags
# }


