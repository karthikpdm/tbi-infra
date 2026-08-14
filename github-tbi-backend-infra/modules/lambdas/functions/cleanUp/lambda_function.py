import json
import os
import boto3
import logging


logger = logging.getLogger()
logger.setLevel(logging.INFO)


s3 = boto3.client("s3")
BUCKET = os.environ["BUCKET"]


def lambda_handler(event, context):
    logger.info(f"Records received: {len(event.get('Records', []))}")

    deleted_keys = []
    skipped = []
    failed = []

    for record in event.get("Records", []):
        if record.get("eventName") != "REMOVE":
            skipped.append("not a REMOVE event")
            continue

        user_identity = record.get("userIdentity", {})
        if user_identity.get("type") != "Service" or user_identity.get("principalId") != "dynamodb.amazonaws.com":
            skipped.append("not a TTL expiry — manual delete, skipping")
            continue

        old_image = record.get("dynamodb", {}).get("OldImage", {})
        record_type = old_image.get("type", {}).get("S", "")
        if record_type.upper() != "FILE":
            skipped.append(f"type={record_type}, not a FILE — skipping S3 delete")
            continue

        s3_key = old_image.get("s3_key", {}).get("S")
        file_name_path = old_image.get("file_name_path", {}).get("S", "unknown")
        case_number = old_image.get("case_number", {}).get("S", "unknown")

        if not s3_key:
            logger.warning(f"No s3_key found for record: case={case_number} path={file_name_path}")
            skipped.append(file_name_path)
            continue

        try:
            s3.delete_object(Bucket=BUCKET, Key=s3_key)
            logger.info(f"Deleted S3 object: {s3_key} (case={case_number})")
            deleted_keys.append(s3_key)
        except Exception as e:
            logger.error(f"Failed to delete S3 object {s3_key}: {e}")
            failed.append({"key": s3_key, "reason": str(e)})

    logger.info(
        f"Done — deleted: {len(deleted_keys)}, skipped: {len(skipped)}, failed: {len(failed)}"
    )

    return {
        "deleted": deleted_keys,
        "skipped": skipped,
        "failed": failed,
    }
