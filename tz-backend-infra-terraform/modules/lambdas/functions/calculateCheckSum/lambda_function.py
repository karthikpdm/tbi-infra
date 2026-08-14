# import json

# def lambda_handler(event, context):
#     # TODO implement
#     return {
#         'statusCode': 200,
#         'body': json.dumps('Hello from Lambda!')
#     }


import boto3
import hashlib
import json
import os
from datetime import datetime, timezone

from botocore.exceptions import BotoCoreError, ClientError


# ------------------------------------------------------------------
# AWS clients and resources
# ------------------------------------------------------------------

s3_client = boto3.client("s3")
dynamodb = boto3.resource("dynamodb")

EVIDENCE_TABLE_NAME = os.environ["EVIDENCE_TABLE"]
EVIDENCE_TABLE = dynamodb.Table(EVIDENCE_TABLE_NAME)


# ------------------------------------------------------------------
# Configuration
# ------------------------------------------------------------------

CHUNK_SIZE = 8 * 1024 * 1024  # 8 MB
TEN_GB = 10 * 1024 * 1024 * 1024


# ------------------------------------------------------------------
# Lambda handler
# ------------------------------------------------------------------

def lambda_handler(event, context):
    """
    Expected event:

    {
        "bucket": "bucket-name",
        "key": "private/user-id/case-number/file.bin",
        "case_number": "2022-0000002",
        "file_name_path": "PARENT#New/#NODE#file.bin",
        "s3_object_version_id": "version-id",
        "size": 123456
    }
    """

    print("CHECKSUM WORKER EVENT:", json.dumps(event, default=str))

    try:
        payload = validate_event(event)

        bucket = payload["bucket"]
        key = payload["key"]
        case_number = payload["case_number"]
        file_name_path = payload["file_name_path"]
        version_id = payload["s3_object_version_id"]
        file_size = payload["size"]

        print(
            f"Starting checksum calculation: "
            f"bucket={bucket}, "
            f"key={key}, "
            f"size={file_size}, "
            f"version_id={version_id or 'not-versioned'}"
        )

        # Keep the current application limit.
        if file_size >= TEN_GB:
            message = (
                f"Full SHA256 calculation skipped because file size "
                f"is greater than or equal to 10 GB. size={file_size}"
            )

            print(message)

            update_checksum_skipped(
                case_number=case_number,
                file_name_path=file_name_path,
                version_id=version_id,
                reason=message
            )

            return build_response(
                status_code=200,
                body={
                    "success": True,
                    "status": "SKIPPED_SIZE_LIMIT",
                    "message": message,
                    "bucket": bucket,
                    "key": key
                }
            )

        update_checksum_processing(
            case_number=case_number,
            file_name_path=file_name_path,
            version_id=version_id
        )

        checksum = calculate_s3_sha256(
            bucket=bucket,
            key=key,
            version_id=version_id
        )

        checksum_updated = update_checksum_completed(
            case_number=case_number,
            file_name_path=file_name_path,
            version_id=version_id,
            checksum=checksum
        )

        if not checksum_updated:
            message = (
                "Checksum was calculated but not stored because the "
                "DynamoDB record no longer points to the same S3 version."
            )

            print(message)

            return build_response(
                status_code=409,
                body={
                    "success": False,
                    "status": "STALE_VERSION",
                    "message": message,
                    "bucket": bucket,
                    "key": key,
                    "checksum": checksum
                }
            )

        print(
            f"Full file SHA256 completed: "
            f"key={key}, checksum={checksum}"
        )

        return build_response(
            status_code=200,
            body={
                "success": True,
                "status": "COMPLETED",
                "message": "Checksum calculated and stored successfully",
                "bucket": bucket,
                "key": key,
                "checksum": checksum,
                "checksum_algorithm": "SHA256"
            }
        )

    except ValueError as error:
        print(f"[INVALID_EVENT] {error}")

        return build_response(
            status_code=400,
            body={
                "success": False,
                "status": "INVALID_EVENT",
                "message": str(error)
            }
        )

    except ClientError as error:
        print(
            "[AWS_CLIENT_ERROR]",
            json.dumps(
                error.response,
                default=str
            )
        )

        safely_update_failed_status(event, error)

        # Raise so asynchronous Lambda retry and destination handling work.
        raise

    except BotoCoreError as error:
        print(f"[BOTO_CORE_ERROR] {error}")

        safely_update_failed_status(event, error)

        raise

    except Exception as error:
        print(
            f"[CHECKSUM_WORKER_ERROR] "
            f"type={type(error).__name__}, error={error}"
        )

        safely_update_failed_status(event, error)

        raise


# ------------------------------------------------------------------
# Event validation
# ------------------------------------------------------------------

def validate_event(event):
    if not isinstance(event, dict):
        raise ValueError("Event must be a JSON object")

    required_fields = [
        "bucket",
        "key",
        "case_number",
        "file_name_path",
        "size"
    ]

    missing_fields = [
        field
        for field in required_fields
        if event.get(field) is None or event.get(field) == ""
    ]

    if missing_fields:
        raise ValueError(
            f"Missing required fields: {', '.join(missing_fields)}"
        )

    try:
        file_size = int(event["size"])
    except (TypeError, ValueError):
        raise ValueError("size must be a valid integer")

    if file_size < 0:
        raise ValueError("size cannot be negative")

    return {
        "bucket": str(event["bucket"]),
        "key": str(event["key"]),
        "case_number": str(event["case_number"]),
        "file_name_path": str(event["file_name_path"]),
        "s3_object_version_id": str(
            event.get("s3_object_version_id") or ""
        ),
        "size": file_size
    }


# ------------------------------------------------------------------
# SHA256 calculation
# ------------------------------------------------------------------

def calculate_s3_sha256(bucket, key, version_id=""):
    """
    Streams the S3 object in 8 MB chunks and calculates the SHA256
    of the entire file.

    The entire object is not loaded into Lambda memory.
    """

    request = {
        "Bucket": bucket,
        "Key": key
    }

    # Read the exact S3 version that triggered the indexer Lambda.
    if version_id:
        request["VersionId"] = version_id

    print(
        f"Downloading S3 object for checksum: "
        f"bucket={bucket}, key={key}, "
        f"version_id={version_id or 'current'}"
    )

    response = s3_client.get_object(**request)
    stream = response["Body"]

    sha256_hash = hashlib.sha256()
    total_bytes_read = 0

    try:
        while True:
            chunk = stream.read(CHUNK_SIZE)

            if not chunk:
                break

            sha256_hash.update(chunk)
            total_bytes_read += len(chunk)

            print(
                f"Checksum progress: "
                f"key={key}, bytes_read={total_bytes_read}"
            )

    finally:
        stream.close()

    checksum = sha256_hash.hexdigest()

    print(
        f"Checksum stream completed: "
        f"key={key}, "
        f"bytes_read={total_bytes_read}, "
        f"checksum={checksum}"
    )

    return checksum


# ------------------------------------------------------------------
# DynamoDB status updates
# ------------------------------------------------------------------

def update_checksum_processing(
    case_number,
    file_name_path,
    version_id
):
    now = current_timestamp()

    update_arguments = {
        "Key": {
            "case_number": case_number,
            "file_name_path": file_name_path
        },
        "UpdateExpression": """
            SET checksum_status = :status,
                checksum_started_at = :started_at,
                checksum_error = :empty
        """,
        "ExpressionAttributeValues": {
            ":status": "PROCESSING",
            ":started_at": now,
            ":empty": ""
        },
        "ConditionExpression": "attribute_exists(case_number)"
    }

    if version_id:
        update_arguments["ConditionExpression"] += (
            " AND s3_object_version_id = :expected_version"
        )

        update_arguments["ExpressionAttributeValues"][
            ":expected_version"
        ] = version_id

    try:
        EVIDENCE_TABLE.update_item(**update_arguments)

        print(
            f"Checksum status changed to PROCESSING: "
            f"case_number={case_number}, "
            f"file_name_path={file_name_path}"
        )

    except ClientError as error:
        if is_conditional_check_failure(error):
            print(
                "Skipping PROCESSING status because the DynamoDB "
                "record does not exist or references another version."
            )
            return False

        raise

    return True


def update_checksum_completed(
    case_number,
    file_name_path,
    version_id,
    checksum
):
    now = current_timestamp()

    expression_values = {
        ":checksum": checksum,
        ":algorithm": "SHA256",
        ":status": "COMPLETED",
        ":completed_at": now,
        ":last_modified": now,
        ":empty": ""
    }

    condition_expression = "attribute_exists(case_number)"

    if version_id:
        condition_expression += (
            " AND s3_object_version_id = :expected_version"
        )
        expression_values[":expected_version"] = version_id

    try:
        EVIDENCE_TABLE.update_item(
            Key={
                "case_number": case_number,
                "file_name_path": file_name_path
            },
            UpdateExpression="""
                SET checksum = :checksum,
                    checksum_algorithm = :algorithm,
                    checksum_status = :status,
                    checksum_completed_at = :completed_at,
                    checksum_error = :empty,
                    last_modified = :last_modified
            """,
            ConditionExpression=condition_expression,
            ExpressionAttributeValues=expression_values
        )

        return True

    except ClientError as error:
        if is_conditional_check_failure(error):
            print(
                "Checksum update ignored because the evidence record "
                "does not exist or references a different S3 version."
            )
            return False

        raise


def update_checksum_skipped(
    case_number,
    file_name_path,
    version_id,
    reason
):
    now = current_timestamp()

    expression_values = {
        ":status": "SKIPPED_SIZE_LIMIT",
        ":reason": reason[:1000],
        ":completed_at": now
    }

    condition_expression = "attribute_exists(case_number)"

    if version_id:
        condition_expression += (
            " AND s3_object_version_id = :expected_version"
        )
        expression_values[":expected_version"] = version_id

    try:
        EVIDENCE_TABLE.update_item(
            Key={
                "case_number": case_number,
                "file_name_path": file_name_path
            },
            UpdateExpression="""
                SET checksum_status = :status,
                    checksum_error = :reason,
                    checksum_completed_at = :completed_at
            """,
            ConditionExpression=condition_expression,
            ExpressionAttributeValues=expression_values
        )

        return True

    except ClientError as error:
        if is_conditional_check_failure(error):
            print(
                "Skip status was not stored because the evidence record "
                "does not exist or references another S3 version."
            )
            return False

        raise


def update_checksum_failed(
    case_number,
    file_name_path,
    version_id,
    error_message
):
    now = current_timestamp()

    expression_values = {
        ":status": "FAILED",
        ":error": str(error_message)[:1000],
        ":failed_at": now
    }

    condition_expression = "attribute_exists(case_number)"

    if version_id:
        condition_expression += (
            " AND s3_object_version_id = :expected_version"
        )
        expression_values[":expected_version"] = version_id

    try:
        EVIDENCE_TABLE.update_item(
            Key={
                "case_number": case_number,
                "file_name_path": file_name_path
            },
            UpdateExpression="""
                SET checksum_status = :status,
                    checksum_error = :error,
                    checksum_failed_at = :failed_at
            """,
            ConditionExpression=condition_expression,
            ExpressionAttributeValues=expression_values
        )

        print(
            f"Checksum status changed to FAILED: "
            f"case_number={case_number}, "
            f"file_name_path={file_name_path}"
        )

        return True

    except ClientError as error:
        if is_conditional_check_failure(error):
            print(
                "FAILED status was not stored because the evidence "
                "record does not exist or references another version."
            )
            return False

        raise


def safely_update_failed_status(event, error):
    """
    Attempts to mark the checksum as FAILED without hiding the
    original exception.
    """

    if not isinstance(event, dict):
        return

    case_number = event.get("case_number")
    file_name_path = event.get("file_name_path")

    if not case_number or not file_name_path:
        return

    try:
        update_checksum_failed(
            case_number=str(case_number),
            file_name_path=str(file_name_path),
            version_id=str(
                event.get("s3_object_version_id") or ""
            ),
            error_message=str(error)
        )

    except Exception as update_error:
        print(
            f"[FAILED_STATUS_UPDATE_ERROR] "
            f"type={type(update_error).__name__}, "
            f"error={update_error}"
        )


# ------------------------------------------------------------------
# Utility functions
# ------------------------------------------------------------------

def current_timestamp():
    return datetime.now(timezone.utc).isoformat()


def is_conditional_check_failure(error):
    return (
        isinstance(error, ClientError)
        and error.response.get("Error", {}).get("Code")
        == "ConditionalCheckFailedException"
    )


def build_response(status_code, body):
    """
    The invoking Lambda does not receive this response when using
    InvocationType='Event', but it is useful for logging and manual tests.
    """

    return {
        "statusCode": status_code,
        "body": json.dumps(body, default=str)
    }