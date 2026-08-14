# ============================================================================
# MODULE: AWS Batch - Zip Worker Infrastructure
# Location: modules/batch/main.tf
# Purpose: Compute environment, job queue, and job definition for zip-worker
# Security: VPC isolation, SPOT instances, KMS encryption, least-privilege IAM

# Data source to fetch your current AWS Account ID dynamically for the SLR ARN
data "aws_caller_identity" "current" {}

# ============================================================================
# 1. COMPUTE ENVIRONMENT - AWS Batch (VPC with SPOT instances)
# ============================================================================
resource "aws_batch_compute_environment" "compute_environment" {
  compute_environment_name = var.batch_compute_environment_name
  type                     = "MANAGED"
  state                    = "ENABLED"
  # service_role             = aws_iam_role.batch_service_role.arn
  # BEST PRACTICE: Use the native AWS Batch Service-Linked Role
  # service_role              =  var.batch_service_role_arn
  # service_role = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/://amazonaws.com"
  # service_role = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/://amazonaws.com"
  #  REPLACE IT WITH THIS EXACT LINE:
  # service_role = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/://amazonaws.com"
  service_role = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/batch.amazonaws.com/AWSServiceRoleForBatch"




  compute_resources {
    type                = "SPOT"  # Cost-optimized (60-80% discount)
    allocation_strategy = "SPOT_CAPACITY_OPTIMIZED"  # Best for reliability
    
    min_vcpus     = var.min_vcpus   # Scale down to 0 when no jobs
    max_vcpus     = var.max_vcpus
    desired_vcpus = var.desired_vcpus  # Start at 0, scale as needed

    instance_type = var.instance_types  # e.g., ["c5n.large", "c5n.xlarge"]
    
    subnets            = var.private_subnet_ids  # Private VPC subnets only
    security_group_ids = [aws_security_group.batch_compute.id]
    # instance_role      = aws_iam_instance_profile.batch_ec2_instance_profile.arn
    instance_role      = var.batch_ec2_instance_profile_arn
    # Spot Fleet IAM role (required for SPOT pricing)
    # spot_iam_fleet_role = var.batch_spot_fleet_role_arn

    # Launch template for advanced EC2 configuration
    # launch_template {
    #   launch_template_id = var.launch_template_id  # Can be null, will use defaults
    #   version            = var.launch_template_version
    # }


        # FIXED: The [1] creates a single-item loop if true, or an empty loop if false
    dynamic "launch_template" {
      for_each = var.launch_template_id != null && var.launch_template_id != "" ? [1] : []
      content {
        launch_template_id = var.launch_template_id
        version            = var.launch_template_version != null ? var.launch_template_version : "$Latest"
      }
    }


    # EBS optimization for better I/O (important for large zip operations)
    ec2_configuration {
      image_type            = var.image_type  # Latest ECS-optimized AMI
      image_id_override     = var.ami_id  # Optional: use custom AMI
    }

    tags = merge(
      var.tags,
      {
        Name = var.batch_compute_environment_name
      }
    )
  }

  tags = merge(
    var.tags,
    {
      Name = var.batch_compute_environment_name
    }
  )

  # depends_on = [
  #   aws_iam_role_policy.batch_service_role_policy
  # ]
}

# ============================================================================
# 2. JOB QUEUE
# ============================================================================
resource "aws_batch_job_queue" "batch_job_queue" {
  name     = var.batch_job_queue_name
  state    = "ENABLED"
  priority = 1

  compute_environment_order {
    order               = 1
    compute_environment = aws_batch_compute_environment.compute_environment.arn
  }

  tags = merge(
    var.tags,
    {
      Name = var.batch_job_queue_name
    }
  )

  depends_on = [
    aws_batch_compute_environment.compute_environment
  ]
}
# ============================================================================
# 3. JOB DEFINITION - Container Image Configuration
# ============================================================================
resource "aws_batch_job_definition" "job_definition" {
  name             = var.batch_job_definition_name
  type             = "container"
  platform_capabilities = ["EC2"]
  
  # This allows updating the definition without changing version
  # Jobs will use the latest revision if no revision number specified
  revision         = null

  container_properties = jsonencode({
    image           = var.container_image  # From ECR module output
    vcpus           = var.job_vcpu
    memory          = var.job_memory_mb
    # jobRoleArn      = aws_iam_role.batch_job_role.arn  # Container task permissions
    jobRoleArn      = var.batch_job_role_arn
    
    # Environment variables passed to container
    environment = [
      for key, value in var.job_environment_variables : {
        name  = key
        value = value
      }
    ]

    # CloudWatch Logs configuration
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.batch_job_logs.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "zip-worker"
      }
    }

    # EBS scratch volume for intermediate files
    volumes = [
      {
        name = "scratch"
        host = {
          sourcePath = var.sourcePath
        }
      }
    ]

    # Mount the scratch volume into container
    mountPoints = [
      {
        containerPath = var.containerPath
        readOnly      = false
        sourceVolume  = "scratch"
      }
    ]

    # Resource limits
    ulimits = [
      {
        name      = "nofile"       # Open file descriptors
        softLimit = 65536
        hardLimit = 65536
      }
    ]

    # Retry strategy
    retryStrategy = {
      attempts = var.job_retry_attempts
      evaluateOnExit = [
        {
          onStatus   = "Task*"
          onExitCode = "0"
          onReason   = null
        },
        {
          onStatus   = "Task*"
          onExitCode = "1-255"
          onReason   = null
        }
      ]
    }

    # Timeout for individual job (hours * 3600 seconds)
    timeout = {
      attemptDurationSeconds = var.job_timeout_seconds
    }
  })

  tags = merge(
    var.tags,
    {
      Name = var.batch_job_definition_name
    }
  )

  depends_on = [
    aws_cloudwatch_log_group.batch_job_logs
    # ,
    # aws_iam_role.batch_job_role
  ]
}

# ============================================================================
# 4. CLOUDWATCH LOG GROUP for Batch Jobs
# ============================================================================
resource "aws_cloudwatch_log_group" "batch_job_logs" {
  name              = "/aws/batch/${var.batch_job_definition_name}-${var.environment}"
  retention_in_days = var.log_retention_days

  kms_key_id = var.cloudwatch_kms_key_arn

  tags = var.tags
  
}

# ============================================================================
# 5. SECURITY GROUP for Batch Compute Environment
# ============================================================================
resource "aws_security_group" "batch_compute" {
  name_prefix = "tbi-dems-batch-sg-batch-${var.environment}"
  description = "Security group for Batch compute environment (zip-worker)"
  vpc_id      = var.vpc_id

  # Egress: Allow outbound to VPC endpoints and within VPC
  # (S3, DynamoDB via VPC endpoints; no public internet)
  egress {
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
    description = "Allow all TCP within VPC"
  }

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
    description = "Allow HTTPS for VPC endpoints"
  }

  # No ingress needed from outside (Batch jobs are push-initiated)
  # Internal communication only

  tags = var.tags
  

  lifecycle {
    create_before_destroy = true
  }
}

