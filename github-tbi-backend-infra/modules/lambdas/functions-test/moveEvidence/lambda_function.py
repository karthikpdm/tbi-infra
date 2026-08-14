import boto3
import json
import os
import uuid
import re
from datetime import datetime
from decimal import Decimal
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError

s3 = boto3.client("s3")
dynamodb = boto3.resource("dynamodb")

BUCKET = os.environ["BUCKET_NAME"]
EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"]
LOG_TABLE_NAME = os.environ.get("LOG_TABLE", "")
TBI_CASE_REPOSITORIES_TABLE_NAME = os.environ.get("TBI_CASE_REPOSITORIES_TABLE", "")

evidence_table = dynamodb.Table(EVIDENCE_TABLE)
log_table = dynamodb.Table(LOG_TABLE_NAME) if LOG_TABLE_NAME else None
case_repo_table = dynamodb.Table(TBI_CASE_REPOSITORIES_TABLE_NAME) if TBI_CASE_REPOSITORIES_TABLE_NAME else None

# 50MB per part for multipart copy
MULTIPART_THRESHOLD = 50 * 1024 * 1024
PART_SIZE = 5 * 1024 * 1024
from html import escape
import os

SAFE_FILENAME_RE = re.compile(r"^[A-Za-z0-9._\- ]+$")

def sanitize_filename(name: str, default: str = "file") -> str:
    if not name or not isinstance(name, str):
        return default

    name = os.path.basename(name)
    name = re.sub(r"[\x00-\x1F\x7F]", "", name)
    NAME = name.strip()

    if not name:
        return default

    return name

def safe_out(value):
    return escape(str(value), quote=True) if value is not None else ""

def validate_user_id(user_id):
    """Validate user_id format to prevent injection attacks."""
    if not user_id or not isinstance(user_id, str):
        return False
    return bool(re.match(r'^[a-zA-Z0-9_@.\-]+$', user_id))

def validate_case_number(case_number):
    """Validate case_number format to prevent injection attacks."""
    if not case_number or not isinstance(case_number, str):
        return False
    return bool(re.match(r'^[a-zA-Z0-9_-]+$', case_number))

def build_response(status_code, body):
    return {
        "statusCode": status_code,
        "body": json.dumps(body),
    }

def get_method(event):
    return (
        event.get("requestContext", {}).get("http", {}).get("method")
        or event.get("httpMethod")
        or "POST"
    )

def get_claims(event):
    authorizer = event.get("requestContext", {}).get("authorizer") or {}
    claims = (authorizer.get("jwt", {}) or {}).get("claims")
    if not claims:
        claims = authorizer.get("claims")
    if not claims:
        claims = event.get("requestContext", {}).get("identity") or {}
    return claims or {}

def extract_identity_id_from_s3_key(s3_key: str) -> str:
    if not s3_key:
        return ""
    parts = s3_key.split("/")
    if len(parts) >= 2 and parts[0] == "private":
        return parts[1]
    return ""

def get_case_details(case_number, user_id):
    """Fetch case details from DynamoDB with validation."""
    if not case_repo_table or not case_number or not user_id:
        return {}

    # Type safety check
    if not isinstance(case_number, str) or not isinstance(user_id, str):
        return {}

    # Format validation to prevent NoSQL injection
    if not validate_case_number(case_number) or not validate_user_id(user_id):
        return {}

    try:
        resp = case_repo_table.get_item(Key={"user_name": user_id, "case_number": case_number})
        return resp.get("Item", {})
    except Exception as e:
        return {}

def split_event(event_name: str):
    if not event_name:
        return None, None
    e = event_name.strip().lower()
    if e.startswith("temp_file_"):
        return "evidence", e[len("temp_file_"):]
    if e.startswith("case_"):
        return "case", e[len("case_"):]
    if e.startswith("evidence_"):
        return "evidence", e[len("evidence_"):]
    parts = e.split("_", 1)
    event_type = parts[0]
    event_status = parts[1] if len(parts) > 1 else None
    return event_type, event_status

def get_file_type(name):
    if not name:
        return None
    ext = name.split(".")[-1].lower() if "." in name else ""
    if ext in ("jpg", "jpeg", "png", "gif", "webp", "bmp", "svg"):
        return "image"
    if ext in ("mp4", "webm", "avi", "mov", "ogg"):
        return "video"
    if ext in ("mp3", "wav", "aac", "flac", "m4a"):
        return "audio"
    if ext in ("pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "csv"):
        return "document"
    if ext in ("zip", "rar", "tar", "gz"):
        return "archive"
    return ext or "unknown"

def write_log(event_name, case_number, user_id, email, filename, file_size,
              evidence_number, destination_case_number, destination_prefix):
    if not log_table:
        return
    try:
        now = datetime.utcnow()
        event_timestamp = now.strftime("%Y-%m-%d %H:%M:%S")
        case_details = get_case_details(destination_case_number, user_id)
        case_size = case_details.get("size") or case_details.get("updated_size")
        if isinstance(case_size, Decimal):
            case_size = int(case_size)

        event_type_simple, event_status = split_event(event_name)
        safe_filename = sanitize_filename(filename)
        item = {
            "case_number_pk": f"CASE#{destination_case_number}",
            "event_timestamp_sk": f"{event_timestamp}#{event_name}",
            "event_id": str(uuid.uuid4()),
            "event_type": event_type_simple,
            "event_status": event_status,
            "event_timestamp": event_timestamp,
            "event_datetime": now.strftime("%Y-%m-%d"),
            "case_number": destination_case_number,
            "case_title": case_details.get("case_title"),
            "division": case_details.get("division"),
            "unit": case_details.get("unit"),
            "squad": case_details.get("squad"),
            "case_agent_names": case_details.get("case_agents"),
            "jurisdiction": ", ".join(case_details.get("jurisdiction", []))
            if isinstance(case_details.get("jurisdiction"), list)
            else case_details.get("jurisdiction"),
            "performed_by": user_id,
            "performed_by_email": email,
            "shared_by_email": email,
            "file_name": safe_filename,
            "file_type": get_file_type(safe_filename),
            "file_size": file_size,
            "evidence_number": evidence_number,
            "source_case_number": "temp",
            "destination_case_number": destination_case_number,
            "destination_prefix": destination_prefix,
            "case_size": case_size,
        }
        item = {k: v for k, v in item.items() if v is not None and v != "" and v != {}}
        log_table.put_item(Item=item)
    except Exception as e:
        print("Exception occur: ", e)


# NEW: dedup helper — same logic as multipart upload lambda

def _resolve_unique_name(original_name: str, folder_path: str, case_number: str) -> str:
    original_name = sanitize_filename(original_name)

    ext = ('.' + original_name.rsplit('.', 1)[-1]) if '.' in original_name else ''
    base = original_name[:-len(ext)] if ext else original_name

    existing_names = set()
    kwargs = {"KeyConditionExpression": Key("case_number").eq(case_number)}
    while True:
        response = evidence_table.query(**kwargs)
        for item in response.get("Items",[]):
            if item.get("name"):
                existing_names.add(item["name"])
        last = response.get("LastEvaluatedKey")
        if not last:
            break
        kwargs["ExclusiveStartKey"] = last
    if original_name not in existing_names:
        return original_name

    counter = 1
    while f"{base}_{counter}{ext}" in existing_names:
        counter += 1

    return sanitize_filename(f"{base}_{counter}{ext}")

# ---------- Copy helpers (simple vs multipart) ----------

def get_object_size(key: str) -> int:
    head = s3.head_object(Bucket=BUCKET, Key=key)
    return head["ContentLength"]


def multipart_copy(src_key: str, dest_key: str, file_size: int, metadata: dict):
    upload_id = None
    try:
        mpu = s3.create_multipart_upload(
            Bucket=BUCKET,
            Key=dest_key,
            Metadata=metadata,
            ServerSideEncryption="AES256",
            ChecksumAlgorithm='SHA256'
        )
        upload_id = mpu["UploadId"]

        parts = []
        byte_position = 0
        part_number = 1

        while byte_position < file_size:
            end_byte = min(byte_position + PART_SIZE - 1, file_size - 1)
            copy_range = f"bytes={byte_position}-{end_byte}"
            response = s3.upload_part_copy(
                Bucket=BUCKET,
                Key=dest_key,
                UploadId=upload_id,
                PartNumber=part_number,
                CopySource={"Bucket": BUCKET, "Key": src_key},
                CopySourceRange=copy_range,
            )
            parts.append({
                "PartNumber": part_number,
                "ETag": response["CopyPartResult"]["ETag"],
                "ChecksumSHA256": response["CopyPartResult"]["ChecksumSHA256"],
            })
            byte_position += PART_SIZE
            part_number += 1

        s3.complete_multipart_upload(
            Bucket=BUCKET,
            Key=dest_key,
            UploadId=upload_id,
            MultipartUpload={"Parts": parts},
        )

    except Exception as e:
        if upload_id:
            try:
                s3.abort_multipart_upload(Bucket=BUCKET, Key=dest_key, UploadId=upload_id)
            except Exception as e:
                print("Exception occur: ", e)
        raise

def copy_s3_object(src_key: str, dest_key: str, metadata: dict) -> int:
    file_size = get_object_size(src_key)
    try:
        multipart_copy(src_key, dest_key, file_size, metadata)
    except Exception as e:
        try:
            s3.delete_object(Bucket=BUCKET, Key=dest_key)
        except Exception as e:
            print("Exception occur: ", e)
        raise
    return file_size


# ---------- Lambda handler ----------

def lambda_handler(event, context):
    try:
        claims = event["requestContext"]["authorizer"]['jwt']["claims"]
        user_id = claims["sub"]

        body = json.loads(event.get("body", "{}"))

        files = body.get("files", [])
        destination_case_number = body.get("destination_case_number", "")
        destination_prefix = body.get("destination_prefix", "")
        identity_id_from_body = body.get("identity_id", "")

        if not files or not destination_case_number:
            return build_response(400, {"message": "files and destination_case_number are required"})

        email = (claims.get("email") or "").strip()
        user_name = email or user_id

        if not user_id:
            return build_response(401, {"message": "Unauthorized: missing sub in claims"})

        # destination_prefix arrives as "{case_number}/subfolder/" e.g. "2018-0146732/Evidence/"
        # folder_path for dedup must match what S3 event lambda writes: same format
        folder_path = destination_prefix  # already in correct format

        moved = []
        failed = []

        for file in files:
            file_name_path = file.get("file_name_path")
            filename_from_path = file_name_path.split("/#NODE#")[1]
            prefix = f"private/{user_id}/temp/{filename_from_path}"

            try:
                head = s3.head_object(Bucket=BUCKET, Key=prefix, ChecksumMode="ENABLED")
                metadata = head.get("Metadata", {})
            except ClientError as e:
                failed.append({"file": filename_from_path, "reason": "File not found in S3"})
                continue

            # NEW: resolve duplicate name on backend — no longer trusted from frontend
            original_name = filename_from_path
            try:
                resolved_name = _resolve_unique_name(original_name, folder_path, destination_case_number)
            except Exception as e:
                resolved_name = original_name

            dest_s3_key = f"private/{user_id}/{destination_prefix}{resolved_name}"

            try:
                metadata['evidencenumber'] = file.get('evidence_number', '')
                metadata['description'] = file.get('description', '')
                metadata['case_number'] = destination_case_number
                metadata['user_id'] = user_id
                metadata['user_name'] = user_name
                metadata['email'] = email
                file_size = copy_s3_object(prefix, dest_s3_key, metadata)
                
                if not isinstance(f"temp_{user_id}", str):
                    raise ValueError(f"case_number must be a string")


                dest_file_name_path = f"PARENT#{destination_prefix}#NODE#{resolved_name}"
                evidence_table.put_item(Item={
                    "case_number": destination_case_number,
                    "file_name_path": dest_file_name_path,
                    "s3_key": dest_s3_key,
                    "name": resolved_name,
                    "type": "FILE",
                    "file_type": get_file_type(resolved_name),
                    "size": Decimal(int(file_size)),
                    "evidence_number": file.get("evidence_number", ""),
                    "description": file.get("description", "").lower(),
                    "user_name": user_name,
                    "user_id": user_id,
                    "email": email,
                    "owner_user": user_id,
                    "uploaded_by": user_id,
                    "is_deleted": False,
                    "created_at": datetime.utcnow().isoformat(),
                    "last_modified": datetime.utcnow().isoformat(),
                })
                if file_name_path:
                    evidence_table.delete_item(
                        Key={"case_number": f"temp_{user_id}","file_name_path": file_name_path}
                    )
                s3.delete_object(Bucket=BUCKET, Key=prefix)
                moved.append(resolved_name)

                write_log(
                    event_name="TEMP_FILE_MOVED_TO_CASE",
                    case_number="temp",
                    user_id=user_id,
                    email=email,
                    filename=resolved_name,
                    file_size=file_size,
                    evidence_number=file.get("evidence_number", ""),
                    destination_case_number=destination_case_number,
                    destination_prefix=destination_prefix,
                )

            except Exception as e:
                failed.append({"file": resolved_name, "reason": str(e)})

        if failed and not moved:
            return build_response(500, {"message": "All files failed to move", "failed": failed})

        return build_response(200, {
            "message": f"{len(moved)} file(s) moved successfully",
            "moved": moved,
            "failed": failed,
            "destination_path_used": f"private/{user_id}/{destination_case_number}/",
            "destination_prefix_received": destination_prefix,
        })


    except Exception:
        return build_response(500, {"message": "Internal server error"})
