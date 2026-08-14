# # ============================================================================
# # Dockerfile: AWS Batch Zip-Worker
# # Purpose: Create Docker image for zipping evidence files in Batch
# # Base: Python 3.11 (lightweight, AWS SDK support)
# # ============================================================================

# FROM public.ecr.aws/amazonlinux/amazonlinux:2023

# # Set working directory
# WORKDIR /app



# # ============================================================================
# # 1. INSTALL SYSTEM PACKAGES
# # ============================================================================
# # RUN apt-get update && apt-get install -y --no-install-recommends \
# #     # Zip utilities
# #     zip \
# #     unzip \
# #     # AWS CLI dependencies
# #     curl \
# #     groff \
# #     less \
# #     # Development tools
# #     build-essential \
# #     git \
# #     jq \
# #     # Monitoring/debugging
# #     htop \
# #     iotop \
# #     # Cleanup to reduce image size
# #     && rm -rf /var/lib/apt/lists/*



# # ============================================================================
# # 2. INSTALL AWS CLI v2 (most recent)
# # ============================================================================
# RUN curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip" && \
#     unzip awscliv2.zip && \
#     ./aws/install && \
#     rm -rf ./aws awscliv2.zip

# # ============================================================================
# # 3. INSTALL PYTHON DEPENDENCIES
# # ============================================================================
# RUN pip install --no-cache-dir \
#     boto3==1.28.* \
#     botocore==1.31.* \
#     requests==2.31.* \
#     python-dateutil==2.8.* \
#     urllib3==2.0.* \
#     tqdm==4.66.* \
#     && pip cache purge

# # ============================================================================
# # 4. CREATE REQUIRED DIRECTORIES
# # ============================================================================
# RUN mkdir -p \
#     /app \
#     /mnt/batch-scratch \
#     /tmp/zip-staging \
#     && chmod 755 /mnt/batch-scratch /tmp/zip-staging

# # ============================================================================
# # 5. COPY ENTRYPOINT SCRIPT
# # ============================================================================
# COPY entrypoint.sh /app/entrypoint.sh
# RUN chmod +x /app/entrypoint.sh

# # ============================================================================
# # 6. SET ENVIRONMENT VARIABLES (Defaults, can be overridden)
# # ============================================================================
# ENV \
#     # AWS Configuration
#     AWS_DEFAULT_REGION=us-east-2 \
#     AWS_DEFAULT_OUTPUT=json \
#     # Batch Configuration
#     CHUNK_TARGET_BYTES=75000000000 \
#     SCRATCH_DIR=/mnt/batch-scratch \
#     # Python Configuration
#     PYTHONUNBUFFERED=1 \
#     PYTHONDONTWRITEBYTECODE=1 \
#     # Zip Configuration
#     ZIP_COMPRESSION_LEVEL=6 \
#     # Logging
#     LOG_LEVEL=INFO

# # ============================================================================
# # 7. HEALTH CHECK (Optional, for local testing)
# # ============================================================================
# HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
#     CMD which python3 && which aws && which zip || exit 1

# # ============================================================================
# # 8. ENTRYPOINT
# # ============================================================================
# # Run the entrypoint script on container start
# ENTRYPOINT ["/app/entrypoint.sh"]

# # ============================================================================
# # METADATA
# # ============================================================================
# LABEL \
#     maintainer="devops@trianz.com" \
#     description="AWS Batch zip-worker for TBI DEMS Downloads feature" \
#     version="1.0.0" \
#     org.opencontainers.image.source="https://github.com/Karthik-TBI/tz-backend-infra-terraform" \
#     org.opencontainers.image.vendor="Trianz"

# # ============================================================================
# # BUILD NOTES
# # ============================================================================
# # Build command:
# #   docker build -t tbi-dems-zip-worker:latest .
# #
# # Run locally for testing:
# #   docker run -it \
# #     -v ~/.aws:/root/.aws \
# #     -e AWS_PROFILE=dev \
# #     -e EVIDENCE_BUCKET=tbi-dems-evidence-dev \
# #     -e DELIVERY_BUCKET=tbi-dems-delivery-dev \
# #     -e JOB_ID=test-job-123 \



# #     -e REQUESTED_BY=user@example.com \
# #     -e OBJECT_KEYS='["s3://bucket/file1.pdf","s3://bucket/file2.pdf"]' \
# #     tbi-dems-zip-worker:latest
# #
# # In Batch, use containerOverrides to pass environment variables
# # ============================================================================









FROM public.ecr.aws/amazonlinux/amazonlinux:2023

RUN dnf install -y pigz zip unzip tar gzip python3-pip unzip \
    && curl -sSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip \
    && unzip -q /tmp/awscliv2.zip -d /tmp \
    && /tmp/aws/install \
    && rm -rf /tmp/awscliv2.zip /tmp/aws \
    && dnf clean all

WORKDIR /opt/zip-worker
COPY entrypoint.sh ./entrypoint.sh
RUN chmod +x ./entrypoint.sh

ENTRYPOINT ["./entrypoint.sh"]