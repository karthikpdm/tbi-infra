import boto3
import json
import os
import uuid
import re
import traceback
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError
from utils import resolve_access
import mimetypes

def get_content_type(filename):
    content_type, _ = mimetypes.guess_type(filename)
    return content_type or "application/octet-stream"

s3 = boto3.client("s3")
dynamodb = boto3.resource("dynamodb")
lambda_client = boto3.client("lambda")

BUCKET = os.environ["BUCKET_NAME"]
EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"]
LOG_TABLE_NAME = os.environ.get("LOG_TABLE", "")
TBI_CASE_REPOSITORIES_TABLE_NAME = os.environ.get("TBI_CASE_REPOSITORIES_TABLE", "")
# Optional — enables async job mode (fixes the API Gateway 29s timeout risk
# on large folder moves). Not required: if unset, moves just run
# synchronously in the request/response cycle as before. Once this table +
# self-invoke permission (lambda:InvokeFunction on this function's own ARN)
# are provisioned, large moves automatically switch to background jobs —
# no code change needed, so this is safe to deploy before the infra exists.
MOVE_JOBS_TABLE = os.environ.get("MOVE_JOBS_TABLE", "")

evidence_table = dynamodb.Table(EVIDENCE_TABLE)
log_table = dynamodb.Table(LOG_TABLE_NAME) if LOG_TABLE_NAME else None
case_repo_table = dynamodb.Table(TBI_CASE_REPOSITORIES_TABLE_NAME) if TBI_CASE_REPOSITORIES_TABLE_NAME else None
jobs_table = dynamodb.Table(MOVE_JOBS_TABLE) if MOVE_JOBS_TABLE else None

# 50MB per part for multipart copy
MULTIPART_THRESHOLD = 50 * 1024 * 1024
PART_SIZE = 5 * 1024 * 1024
from html import escape
import os

SAFE_FILENAME_RE = re.compile(r"^[A-Za-z0-9._\- ]+$")

# Same fields / precedence order updateCaseSizeDynamoDB uses when indexing
# a freshly-uploaded file — reused here so moved files keep their checksum
# instead of silently losing it (head_object was already being called with
# ChecksumMode="ENABLED", the checksum fields just weren't being read out
# of the response or carried over to the new evidence record).
CHECKSUM_FIELDS = [
    "ChecksumCRC64NVME",
    "ChecksumCRC32",
    "ChecksumCRC32C",
    "ChecksumSHA1",
    "ChecksumSHA256",
]

def extract_checksum(head):
    for field in CHECKSUM_FIELDS:
        if field in head:
            return head[field], field.replace("Checksum", "")
    return None, None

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
              evidence_number, destination_case_number, destination_prefix,
              source_case_number="temp"):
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
            "source_case_number": source_case_number,
            "destination_case_number": destination_case_number,
            "destination_prefix": destination_prefix,
            "case_size": case_size,
        }
        item = {k: v for k, v in item.items() if v is not None and v != "" and v != {}}
        log_table.put_item(Item=item)
    except Exception as e:
        print("Exception occur: ", e)


# Dedup helper — was missing the folder-scoping filter (it queried every
# item in the whole case and treated ANY name match anywhere as a
# collision), so moving a folder into another folder renamed its contents
# whenever some unrelated file elsewhere in the case happened to share a
# name — even though there was no real collision at the actual
# destination. Now scoped with begins_with, same as resolve_unique_folder_name.

def _resolve_unique_name(original_name: str, folder_path: str, case_number: str) -> str:
    original_name = sanitize_filename(original_name)

    ext = ('.' + original_name.rsplit('.', 1)[-1]) if '.' in original_name else ''
    base = original_name[:-len(ext)] if ext else original_name

    existing_names = set()
    kwargs = {
        "KeyConditionExpression": Key("case_number").eq(case_number) &
                                  Key("file_name_path").begins_with(f"PARENT#{folder_path}#NODE#")
    }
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

def get_filename_from_s3_key(key: str) -> str:
    return key.split("/")[-1] if key else ""
    
def multipart_copy(src_key: str, dest_key: str, file_size: int, metadata: dict):
    upload_id = None
    try:
        filename = get_filename_from_s3_key(dest_key)
        content_type = get_content_type(filename)
        mpu = s3.create_multipart_upload(
            Bucket=BUCKET,
            Key=dest_key,
            Metadata=metadata,
            ContentType=content_type,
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

    # Multipart upload cannot complete with zero parts — S3 rejects
    # CompleteMultipartUpload with an empty Parts list as "MalformedXML".
    # Any file under the multipart threshold (this always includes
    # zero-byte files/folder markers, which produce zero parts) needs a
    # plain single-shot server-side copy instead. MULTIPART_THRESHOLD was
    # already defined for this but never actually used — every move went
    # through the multipart path regardless of size, so zero-byte items
    # silently failed every time.
    if file_size < MULTIPART_THRESHOLD:
        filename = get_filename_from_s3_key(dest_key)
        content_type = get_content_type(filename)
        s3.copy_object(
            Bucket=BUCKET,
            Key=dest_key,
            CopySource={"Bucket": BUCKET, "Key": src_key},
            Metadata=metadata,
            MetadataDirective="REPLACE",
            ContentType=content_type,
            ServerSideEncryption="AES256",
        )
        return file_size

    try:
        multipart_copy(src_key, dest_key, file_size, metadata)
    except Exception as e:
        try:
            s3.delete_object(Bucket=BUCKET, Key=dest_key)
        except Exception as e:
            print("Exception occur: ", e)
        raise
    return file_size


# ---------- Folder-move helpers ----------
# Moving a FOLDER means: resolve a unique name for it at the destination,
# recreate it there, then walk every descendant (files and subfolders, any
# depth) and recreate each one under the equivalent relative path — mirrors
# the same "always suffix on collision" policy createFolder already uses.

def get_children_prefix(folder_file_name_path: str):
    """
    Folder : PARENT#{parent_path}#NODE#{folderName}
    Returns: PARENT#{parent_path}{folderName}/   (prefix matching all descendants)
    """
    last_slash = folder_file_name_path.rfind('/')
    if last_slash == -1:
        return None
    base = folder_file_name_path[:last_slash + 1]        # "PARENT#temp/"
    node_part = folder_file_name_path[last_slash + 1:]   # "#NODE#Evidence Folder"
    if not node_part.startswith('#NODE#'):
        return None
    folder_name = node_part[len('#NODE#'):]
    return f"{base}{folder_name}/"                       # "PARENT#temp/Evidence Folder/"


def get_all_descendants(case_number: str, folder_file_name_path: str):
    """Returns (items, children_prefix) — every file/subfolder nested under the folder, any depth."""
    children_prefix = get_children_prefix(folder_file_name_path)
    if not children_prefix:
        return [], None

    items = []
    kwargs = {
        "KeyConditionExpression": Key("case_number").eq(case_number) &
                                  Key("file_name_path").begins_with(children_prefix),
    }
    while True:
        resp = evidence_table.query(**kwargs)
        items.extend(resp.get("Items", []))
        last_key = resp.get("LastEvaluatedKey")
        if not last_key:
            break
        kwargs["ExclusiveStartKey"] = last_key
    return items, children_prefix


def resolve_unique_folder_name(folder_name: str, parent_path: str, case_number: str) -> str:
    """Same dedup policy as createFolder lambda — never silently merge into an existing folder."""
    resp = evidence_table.query(
        KeyConditionExpression=Key("case_number").eq(case_number) &
                                Key("file_name_path").begins_with(f"PARENT#{parent_path}#NODE#")
    )
    existing = {
        item.get("name") for item in resp.get("Items", [])
        if item.get("type", "").upper() == "FOLDER" and item.get("name")
    }
    if folder_name not in existing:
        return folder_name
    counter = 1
    while f"{folder_name}_{counter}" in existing:
        counter += 1
    return f"{folder_name}_{counter}"


def create_folder_marker(dest_parent_prefix, folder_name, destination_case_number,
                          user_id, user_name, email, source_record=None):
    now = datetime.utcnow().isoformat()
    file_name_path = f"PARENT#{dest_parent_prefix}#NODE#{folder_name}"
    item = {
        "case_number": destination_case_number,
        "file_name_path": file_name_path,
        "name": folder_name,
        "type": "FOLDER",
        "is_deleted": False,
        "email": email,
        "user_name": user_name,
        "user_id": user_id,
        "created_at": now,
        "last_modified": now,
        "modified_by": user_name,
        "modified_by_email": email,
        "owner_user": user_id,
    }
    if source_record:
        if source_record.get("evidence_number"):
            item["evidence_number"] = source_record["evidence_number"]
        if source_record.get("description"):
            item["description"] = source_record["description"]
    evidence_table.put_item(Item=item)
    return file_name_path


# def move_single_file(record, dest_parent_prefix, destination_case_number,
#                       user_id, user_name, email, source_case_number,
#                       evidence_number="", description=""):
#     """
#     Moves one FILE evidence record using its own stored s3_key as the
#     source — avoids re-deriving the S3 path from file_name_path, which is
#     what caused the original nested-folder bug. Returns (resolved_name, error).
#     """
#     src_s3_key = record.get("s3_key")
#     if not src_s3_key:
#         return None, "Source file missing s3_key"

#     original_name = record.get("name") or get_filename_from_s3_key(src_s3_key)

#     try:
#         resolved_name = _resolve_unique_name(original_name, dest_parent_prefix, destination_case_number)
#     except Exception:
#         resolved_name = original_name

#     dest_s3_key = f"private/{user_id}/{dest_parent_prefix}{resolved_name}"

#     try:
#         head = s3.head_object(Bucket=BUCKET, Key=src_s3_key, ChecksumMode="ENABLED")
#         metadata = head.get("Metadata", {})
#         checksum_value, checksum_algorithm = extract_checksum(head)
#     except ClientError:
#         return None, "File not found in S3"

#     metadata['evidencenumber'] = evidence_number
#     metadata['description'] = description
#     metadata['case_number'] = destination_case_number
#     metadata['user_id'] = user_id
#     metadata['user_name'] = user_name
#     metadata['email'] = email

#     file_size = copy_s3_object(src_s3_key, dest_s3_key, metadata)

#     dest_file_name_path = f"PARENT#{dest_parent_prefix}#NODE#{resolved_name}"
#     evidence_table.put_item(Item={
#         "case_number": destination_case_number,
#         "file_name_path": dest_file_name_path,
#         "s3_key": dest_s3_key,
#         "name": resolved_name,
#         "type": "FILE",
#         "file_type": get_file_type(resolved_name),
#         "size": Decimal(int(file_size)),
#         "evidence_number": evidence_number,
#         "description": (description or "").lower(),
#         "user_name": user_name,
#         "user_id": user_id,
#         "email": email,
#         "owner_user": user_id,
#         "uploaded_by": user_id,
#         "is_deleted": False,
#         "created_at": datetime.utcnow().isoformat(),
#         "last_modified": datetime.utcnow().isoformat(),
#         **({"checksum": checksum_value} if checksum_value else {}),
#         **({"checksum_algorithm": checksum_algorithm} if checksum_algorithm else {}),
#     })

#     evidence_table.delete_item(
#         Key={"case_number": source_case_number, "file_name_path": record["file_name_path"]}
#     )
#     s3.delete_object(Bucket=BUCKET, Key=src_s3_key)

#     return resolved_name, None

def move_single_file(
    record,
    dest_parent_prefix,
    destination_case_number,
    user_id,
    user_name,
    email,
    source_case_number,
    evidence_number="",
    description="",
):
    """
    Move one FILE evidence item.

    The evidence checksum is read exclusively from the source DynamoDB
    evidence record. S3 checksum fields are not used as the evidence
    checksum.

    Returns:
        resolved_name, error
    """
    if not record:
        return None, "Source evidence record is missing"

    if (record.get("type") or "").upper() == "FOLDER":
        return None, "move_single_file cannot move a folder record"

    src_s3_key = record.get("s3_key")

    if not src_s3_key:
        return None, "Source file missing s3_key"

    checksum_value = normalize_checksum(record.get("checksum"))

    if not checksum_value:
        return None, "Checksum missing in DynamoDB"

    # Carry the algorithm only if it already exists in DynamoDB.
    # Do not derive it from S3.
    checksum_algorithm = record.get("checksum_algorithm")

    if isinstance(checksum_algorithm, str):
        checksum_algorithm = checksum_algorithm.strip() or None

    original_name = (
        record.get("name")
        or get_filename_from_s3_key(src_s3_key)
    )

    original_name = sanitize_filename(original_name)

    try:
        resolved_name = _resolve_unique_name(
            original_name,
            dest_parent_prefix,
            destination_case_number,
        )
    except Exception as error:
        print(
            "Failed to resolve unique destination name:",
            original_name,
            repr(error),
        )
        resolved_name = original_name

    dest_s3_key = (
        f"private/{user_id}/"
        f"{dest_parent_prefix}"
        f"{resolved_name}"
    )

    try:
        # HeadObject is used only to confirm that the object exists and
        # to retain its user-defined metadata.
        #
        # ChecksumMode is intentionally not enabled because DynamoDB is
        # the source of truth for checksum validation.
        head = s3.head_object(
            Bucket=BUCKET,
            Key=src_s3_key,
        )

        metadata = dict(head.get("Metadata", {}))

    except ClientError as error:
        error_code = (
            error.response
            .get("Error", {})
            .get("Code", "Unknown")
        )

        if error_code in (
            "404",
            "NoSuchKey",
            "NotFound",
        ):
            return None, "File not found in S3"

        print(
            "Unable to access source S3 object:",
            src_s3_key,
            repr(error),
        )

        return None, (
            f"Unable to access source file in S3: {error_code}"
        )

    # User-defined S3 metadata must contain strings.
    metadata["evidencenumber"] = str(evidence_number or "")
    metadata["description"] = str(description or "")
    metadata["case_number"] = str(destination_case_number)
    metadata["user_id"] = str(user_id)
    metadata["user_name"] = str(user_name)
    metadata["email"] = str(email)

    try:
        file_size = copy_s3_object(
            src_s3_key,
            dest_s3_key,
            metadata,
        )
    except ClientError as error:
        print(
            "S3 copy failed:",
            src_s3_key,
            dest_s3_key,
            repr(error),
        )
        return None, "Failed to copy file in S3"
    except Exception as error:
        print(
            "S3 copy failed:",
            src_s3_key,
            dest_s3_key,
            repr(error),
        )
        return None, str(error)

    dest_file_name_path = (
        f"PARENT#{dest_parent_prefix}"
        f"#NODE#{resolved_name}"
    )

    now = datetime.utcnow().isoformat()

    destination_item = {
        "case_number": destination_case_number,
        "file_name_path": dest_file_name_path,
        "s3_key": dest_s3_key,
        "name": resolved_name,
        "type": "FILE",
        "file_type": get_file_type(resolved_name),
        "size": Decimal(int(file_size)),
        "evidence_number": evidence_number or "",
        "description": (description or "").lower(),
        "user_name": user_name,
        "user_id": user_id,
        "email": email,
        "owner_user": user_id,
        "uploaded_by": user_id,
        "is_deleted": False,
        "created_at": now,
        "last_modified": now,

        # This value comes only from the source DynamoDB record.
        "checksum": checksum_value,
    }

    if checksum_algorithm:
        destination_item["checksum_algorithm"] = checksum_algorithm

    try:
        evidence_table.put_item(
            Item=destination_item,
            ConditionExpression=(
                "attribute_not_exists(case_number) "
                "AND attribute_not_exists(file_name_path)"
            ),
        )
    except ClientError as error:
        error_code = (
            error.response
            .get("Error", {})
            .get("Code", "Unknown")
        )

        # The copied S3 object must be removed if the destination
        # DynamoDB record could not be safely created.
        try:
            s3.delete_object(
                Bucket=BUCKET,
                Key=dest_s3_key,
            )
        except Exception as cleanup_error:
            print(
                "Failed to clean destination S3 object:",
                dest_s3_key,
                repr(cleanup_error),
            )

        if error_code == "ConditionalCheckFailedException":
            return None, "Destination evidence record already exists"

        print(
            "Destination DynamoDB put failed:",
            dest_file_name_path,
            repr(error),
        )

        return None, "Failed to create destination evidence record"

    # Delete the source only after both the destination S3 object and
    # destination DynamoDB record were successfully created.
    try:
        evidence_table.delete_item(
            Key={
                "case_number": source_case_number,
                "file_name_path": record["file_name_path"],
            },
            ConditionExpression=(
                "attribute_exists(case_number) "
                "AND attribute_exists(file_name_path)"
            ),
        )
    except ClientError as error:
        print(
            "Source DynamoDB delete failed:",
            record.get("file_name_path"),
            repr(error),
        )

        # Do not delete the source S3 object when the source DynamoDB
        # record could not be removed.
        return None, (
            "Destination was created but source DynamoDB cleanup failed"
        )

    try:
        s3.delete_object(
            Bucket=BUCKET,
            Key=src_s3_key,
        )
    except ClientError as error:
        print(
            "Source S3 delete failed:",
            src_s3_key,
            repr(error),
        )

        return None, (
            "Destination was created but source S3 cleanup failed"
        )

    return resolved_name, None

def move_folder(record, destination_case_number, destination_prefix,
                 user_id, user_name, email, source_case_number):
    """
    Recursively moves a FOLDER: resolves a unique name for it at the
    destination, recreates it there, then walks every descendant (any
    depth) and recreates each under the equivalent relative path.
    Returns (moved, failed) lists.
    """
    moved = []
    failed = []

    folder_name = record.get("name", "")
    resolved_folder_name = resolve_unique_folder_name(folder_name, destination_prefix, destination_case_number)
    dest_folder_prefix = f"{destination_prefix}{resolved_folder_name}/"

    create_folder_marker(
        destination_prefix, resolved_folder_name, destination_case_number,
        user_id, user_name, email, source_record=record
    )
    moved.append(dest_folder_prefix)

    descendants, children_prefix = get_all_descendants(source_case_number, record["file_name_path"])
    # Shallowest first so parent subfolders exist before their children —
    # not strictly required (each item is created independently) but keeps
    # behaviour predictable and easier to reason about if this needs
    # extending later (e.g. per-level dedup).
    descendants.sort(key=lambda item: item.get("file_name_path", "")[len(children_prefix):].count('/'))

    for child in descendants:
        rest = child.get("file_name_path", "")[len(children_prefix):]
        try:
            sub_path, name = rest.split("#NODE#", 1)
        except ValueError:
            failed.append({"file": child.get("file_name_path", "unknown"), "reason": "Malformed child path"})
            continue

        child_dest_parent_prefix = f"{dest_folder_prefix}{sub_path}"

        if child.get("type", "").upper() == "FOLDER":
            create_folder_marker(
                child_dest_parent_prefix, name, destination_case_number,
                user_id, user_name, email, source_record=child
            )
            moved.append(f"{child_dest_parent_prefix}{name}/")
            evidence_table.delete_item(
                Key={"case_number": source_case_number, "file_name_path": child["file_name_path"]}
            )
        else:
            resolved_name, err = move_single_file(
                child, child_dest_parent_prefix, destination_case_number,
                user_id, user_name, email, source_case_number,
                evidence_number=child.get("evidence_number", ""),
                description=child.get("description", ""),
            )
            if err:
                failed.append({"file": child.get("name", name), "reason": err})
            else:
                moved.append(resolved_name)

    # Delete the top folder's own source record last (children are gone by now)
    evidence_table.delete_item(
        Key={"case_number": source_case_number, "file_name_path": record["file_name_path"]}
    )

    return moved, failed


# ---------- Shared move execution (used by both sync and async job paths) ----------

# def execute_moves(files, source_case_number, destination_case_number, destination_prefix,
#                    path_owner_id, user_id, user_name, email, move_event_name):
#     moved = []
#     failed = []

#     for file in files:
#         file_name_path = file.get("file_name_path")
#         if not file_name_path:
#             failed.append({"file": "unknown", "reason": "Missing file_name_path"})
#             continue

#         # Look up the source record first — this tells us whether we're
#         # moving a single FILE or a FOLDER (recurse through every nested
#         # file/subfolder). It also gives us the file's real s3_key
#         # directly, instead of re-deriving the S3 path from
#         # file_name_path — that re-derivation is exactly what caused
#         # files inside nested folders to fail to move.
#         record = evidence_table.get_item(
#             Key={"case_number": source_case_number, "file_name_path": file_name_path}
#         ).get("Item")

#         if not record:
#             failed.append({"file": file_name_path, "reason": "Record not found in DB"})
#             continue

#         try:
#             if record.get("type", "").upper() == "FOLDER":
#                 folder_moved, folder_failed = move_folder(
#                     record, destination_case_number, destination_prefix,
#                     path_owner_id, user_name, email, source_case_number
#                 )
#                 moved.extend(folder_moved)
#                 failed.extend(folder_failed)
#                 if folder_moved:
#                     write_log(
#                         event_name=move_event_name,
#                         case_number=source_case_number,
#                         user_id=user_id,
#                         email=email,
#                         filename=record.get("name", ""),
#                         file_size=0,
#                         evidence_number=record.get("evidence_number", ""),
#                         destination_case_number=destination_case_number,
#                         destination_prefix=destination_prefix,
#                         source_case_number=source_case_number,
#                     )
#             else:
#                 resolved_name, err = move_single_file(
#                     record, destination_prefix, destination_case_number,
#                     path_owner_id, user_name, email, source_case_number,
#                     evidence_number=file.get("evidence_number", ""),
#                     description=file.get("description", ""),
#                 )
#                 if err:
#                     failed.append({"file": record.get("name", file_name_path), "reason": err})
#                 else:
#                     moved.append(resolved_name)
#                     write_log(
#                         event_name=move_event_name,
#                         case_number=source_case_number,
#                         user_id=user_id,
#                         email=email,
#                         filename=resolved_name,
#                         file_size=record.get("size", 0),
#                         evidence_number=file.get("evidence_number", ""),
#                         destination_case_number=destination_case_number,
#                         destination_prefix=destination_prefix,
#                         source_case_number=source_case_number,
#                     )

#         except Exception as e:
#             print(f"execute_moves: failed on {file_name_path}: {e}")
#             traceback.print_exc()
#             failed.append({"file": record.get("name", file_name_path), "reason": str(e)})

#     return moved, failed
def execute_moves(
    files,
    source_case_number,
    destination_case_number,
    destination_prefix,
    path_owner_id,
    user_id,
    user_name,
    email,
    move_event_name,
):
    moved = []
    failed = []

    # Important:
    # Validate the complete request before copying or deleting anything.
    #
    # This includes every FILE nested inside a selected folder.
    missing_checksums, invalid_records = collect_missing_checksum_files(
        files,
        source_case_number,
    )

    if invalid_records:
        print(
            "Move blocked because source records are invalid:",
            invalid_records,
        )
        return [], invalid_records

    if missing_checksums:
        print(
            "Move blocked because DynamoDB checksum is missing:",
            missing_checksums,
        )
        return [], missing_checksums

    for file in files:
        file_name_path = file.get("file_name_path")

        if not file_name_path:
            failed.append({
                "file": "unknown",
                "reason": "Missing file_name_path",
            })
            continue

        try:
            record = evidence_table.get_item(
                Key={
                    "case_number": source_case_number,
                    "file_name_path": file_name_path,
                },
                ConsistentRead=True,
            ).get("Item")
        except ClientError as error:
            print(
                "Unable to read source evidence record:",
                file_name_path,
                repr(error),
            )
            failed.append({
                "file": file_name_path,
                "reason": "Unable to read source record from DynamoDB",
            })
            continue

        if not record:
            failed.append({
                "file": file_name_path,
                "reason": "Record not found in DynamoDB",
            })
            continue

        try:
            if (record.get("type") or "").upper() == "FOLDER":
                folder_moved, folder_failed = move_folder(
                    record,
                    destination_case_number,
                    destination_prefix,
                    path_owner_id,
                    user_name,
                    email,
                    source_case_number,
                )

                moved.extend(folder_moved)
                failed.extend(folder_failed)

                if folder_moved:
                    write_log(
                        event_name=move_event_name,
                        case_number=source_case_number,
                        user_id=user_id,
                        email=email,
                        filename=record.get("name", ""),
                        file_size=0,
                        evidence_number=record.get(
                            "evidence_number",
                            "",
                        ),
                        destination_case_number=(
                            destination_case_number
                        ),
                        destination_prefix=destination_prefix,
                        source_case_number=source_case_number,
                    )

            else:
                # Defensive second validation immediately before moving
                # the file. The earlier pre-validation prevents partial
                # folder/request moves, while this check protects against
                # direct/internal calls and unexpected record changes.
                if not has_checksum(record):
                    failed.append({
                        "file": record.get(
                            "name",
                            file_name_path,
                        ),
                        "file_name_path": file_name_path,
                        "reason": "Checksum missing in DynamoDB",
                    })
                    continue

                resolved_name, error = move_single_file(
                    record,
                    destination_prefix,
                    destination_case_number,
                    path_owner_id,
                    user_name,
                    email,
                    source_case_number,
                    evidence_number=file.get(
                        "evidence_number",
                        record.get("evidence_number", ""),
                    ),
                    description=file.get(
                        "description",
                        record.get("description", ""),
                    ),
                )

                if error:
                    failed.append({
                        "file": record.get(
                            "name",
                            file_name_path,
                        ),
                        "reason": error,
                    })
                else:
                    moved.append(resolved_name)

                    write_log(
                        event_name=move_event_name,
                        case_number=source_case_number,
                        user_id=user_id,
                        email=email,
                        filename=resolved_name,
                        file_size=record.get("size", 0),
                        evidence_number=file.get(
                            "evidence_number",
                            record.get("evidence_number", ""),
                        ),
                        destination_case_number=(
                            destination_case_number
                        ),
                        destination_prefix=destination_prefix,
                        source_case_number=source_case_number,
                    )

        except Exception as error:
            print(
                f"execute_moves failed on {file_name_path}: "
                f"{error}"
            )
            traceback.print_exc()

            failed.append({
                "file": record.get(
                    "name",
                    file_name_path,
                ),
                "reason": str(error),
            })

    return moved, failed

# ---------- Async job helpers ----------

def set_job_status(job_id, status, extra=None):
    if not jobs_table:
        return
    expr = "SET #s = :s"
    names = {"#s": "status"}
    values = {":s": status}
    if extra:
        for k, v in extra.items():
            expr += f", {k} = :{k}"
            values[f":{k}"] = v
    jobs_table.update_item(
        Key={"job_id": job_id},
        UpdateExpression=expr,
        ExpressionAttributeNames=names,
        ExpressionAttributeValues=values,
    )


def run_move_job(event):
    """Worker path — invoked asynchronously (Event) by this same function,
    never directly by API Gateway. Mirrors the zipFolder worker's shape:
    the async invoke payload carries everything needed to run, so this
    doesn't need to re-derive or re-validate anything."""
    job_id = event["job_id"]
    set_job_status(job_id, "RUNNING")
    try:
        moved, failed = execute_moves(
            event.get("files", []),
            event["source_case_number"],
            event["destination_case_number"],
            event["destination_prefix"],
            event["path_owner_id"],
            event["user_id"],
            event["user_name"],
            event["email"],
            event["move_event_name"],
        )
        set_job_status(
            job_id,
            "FAILED" if (failed and not moved) else "COMPLETED",
            {"moved": moved, "failed": failed},
        )
    except Exception as e:
        set_job_status(job_id, "FAILED", {"err": str(e)})
        raise


def get_move_status(body):
    job_id = body.get("job_id")
    if not job_id:
        return build_response(400, {"message": "job_id is required"})
    if not jobs_table:
        return build_response(404, {"message": "Job tracking not configured"})
    item = jobs_table.get_item(Key={"job_id": job_id}).get("Item")
    if not item:
        return build_response(404, {"message": "Job not found"})
    return build_response(200, {
        "status": item.get("status"),
        "moved": item.get("moved", []),
        "failed": item.get("failed", []),
        "err": item.get("err"),
    })


# ---------- Lambda handler ----------

# def start_move_job(body, claims, user_id, context):
#     files = body.get("files", [])
#     destination_case_number = body.get("destination_case_number", "")
#     destination_prefix = body.get("destination_prefix", "")
#     # Optional — when omitted this behaves exactly as before (moving out
#     # of the caller's own Temp scratch space). When set to a real case
#     # number, this is an intra-case (or cross-case) reorganize move.
#     source_case_number_input = (body.get("source_case_number") or "").strip()

#     if not files or not destination_case_number:
#         return build_response(400, {"message": "files and destination_case_number are required"})

#     email = (claims.get("email") or "").strip()
#     user_name = email or user_id

#     if not user_id:
#         return build_response(401, {"message": "Unauthorized: missing sub in claims"})

#     is_temp_source = not source_case_number_input or source_case_number_input == "temp"
#     source_case_number = f"temp_{user_id}" if is_temp_source else source_case_number_input

#     # Destination can be Temp too — reorganizing within Temp itself,
#     # not just moving out of it into a case.
#     is_temp_destination = destination_case_number == "temp"
#     resolved_destination_case_number = (
#         f"temp_{user_id}" if is_temp_destination else destination_case_number
#     )

#     # Access control: Temp is always the caller's own scratch space, so
#     # no case lookup is needed there — on either side. Any REAL case —
#     # source or destination — must go through the same resolve_access
#     # check every other case-scoped endpoint uses. This also resolves
#     # the case's actual owner_user_id, which S3 paths are keyed on —
#     # not necessarily the caller's own sub (e.g. an ADMIN reorganizing
#     # files within an agent's case). Previously the destination case
#     # was never verified at all, even for the existing Temp -> Case
#     # flow; that gap is closed here too.
#     path_owner_id = user_id

#     if not is_temp_source:
#         if not validate_case_number(source_case_number):
#             return build_response(400, {"message": "Invalid source_case_number"})
#         source_access = resolve_access(claims, user_id, source_case_number)
#         if source_access["statusCode"] != 200:
#             return build_response(source_access["statusCode"], {"message": source_access["message"]})
#         path_owner_id = source_access.get("owner_user_id") or path_owner_id

#     if not is_temp_destination:
#         if not validate_case_number(destination_case_number):
#             return build_response(400, {"message": "Invalid destination_case_number"})
#         dest_access = resolve_access(claims, user_id, destination_case_number)
#         if dest_access["statusCode"] != 200:
#             return build_response(dest_access["statusCode"], {"message": dest_access["message"]})
#         path_owner_id = dest_access.get("owner_user_id") or path_owner_id

#     move_event_name = (
#         "TEMP_FILE_MOVED_TO_CASE" if is_temp_source and not is_temp_destination
#         else "TEMP_FILE_REORGANIZED" if is_temp_source and is_temp_destination
#         else "EVIDENCE_MOVED"
#     )

#     # No job table configured yet (MOVE_JOBS_TABLE env var unset) — run
#     # synchronously exactly as before. Safe default: this endpoint keeps
#     # working for small moves even before the async infra is provisioned,
#     # it just doesn't get timeout protection until then.
#     if not jobs_table:
#         moved, failed = execute_moves(
#             files, source_case_number, resolved_destination_case_number, destination_prefix,
#             path_owner_id, user_id, user_name, email, move_event_name
#         )
#         if failed and not moved:
#             return build_response(500, {"message": "All items failed to move", "failed": failed})
#         return build_response(200, {
#             "message": f"{len(moved)} item(s) moved successfully",
#             "moved": moved,
#             "failed": failed,
#             "status": "COMPLETED",
#             "destination_path_used": f"private/{path_owner_id}/{destination_case_number}/",
#             "destination_prefix_received": destination_prefix,
#         })

#     job_id = str(uuid.uuid4())
#     jobs_table.put_item(Item={
#         "job_id": job_id,
#         "status": "PENDING",
#         "requested_by": user_id,
#         "created_at": datetime.utcnow().isoformat(),
#         "expiry_time": int((datetime.now(timezone.utc) + timedelta(days=1)).timestamp()),
#     })

#     lambda_client.invoke(
#         FunctionName=context.invoked_function_arn,
#         InvocationType="Event",
#         Payload=json.dumps({
#             "job_id": job_id,
#             "files": files,
#             "source_case_number": source_case_number,
#             "destination_case_number": resolved_destination_case_number,
#             "destination_prefix": destination_prefix,
#             "path_owner_id": path_owner_id,
#             "user_id": user_id,
#             "user_name": user_name,
#             "email": email,
#             "move_event_name": move_event_name,
#         }),
#     )

#     return build_response(202, {"job_id": job_id, "status": "PENDING"})

def start_move_job(body, claims, user_id, context):
    files = body.get("files", [])
    destination_case_number = (
        body.get("destination_case_number", "")
        or ""
    ).strip()
    destination_prefix = (
        body.get("destination_prefix", "")
        or ""
    ).strip()

    source_case_number_input = (
        body.get("source_case_number")
        or ""
    ).strip()

    if not files or not destination_case_number:
        return build_response(
            400,
            {
                "message": (
                    "files and destination_case_number "
                    "are required"
                )
            },
        )

    if not isinstance(files, list):
        return build_response(
            400,
            {"message": "files must be an array"},
        )

    email = (claims.get("email") or "").strip()
    user_name = email or user_id

    if not user_id:
        return build_response(
            401,
            {"message": "Unauthorized: missing sub in claims"},
        )

    is_temp_source = (
        not source_case_number_input
        or source_case_number_input == "temp"
    )

    source_case_number = (
        f"temp_{user_id}"
        if is_temp_source
        else source_case_number_input
    )

    is_temp_destination = (
        destination_case_number == "temp"
    )

    resolved_destination_case_number = (
        f"temp_{user_id}"
        if is_temp_destination
        else destination_case_number
    )

    path_owner_id = user_id

    if not is_temp_source:
        if not validate_case_number(source_case_number):
            return build_response(
                400,
                {"message": "Invalid source_case_number"},
            )

        source_access = resolve_access(
            claims,
            user_id,
            source_case_number,
        )

        if source_access["statusCode"] != 200:
            return build_response(
                source_access["statusCode"],
                {"message": source_access["message"]},
            )

        path_owner_id = (
            source_access.get("owner_user_id")
            or path_owner_id
        )

    if not is_temp_destination:
        if not validate_case_number(
            destination_case_number
        ):
            return build_response(
                400,
                {
                    "message": (
                        "Invalid destination_case_number"
                    )
                },
            )

        destination_access = resolve_access(
            claims,
            user_id,
            destination_case_number,
        )

        if destination_access["statusCode"] != 200:
            return build_response(
                destination_access["statusCode"],
                {"message": destination_access["message"]},
            )

        path_owner_id = (
            destination_access.get("owner_user_id")
            or path_owner_id
        )

    # Authorization is complete. It is now safe to inspect the source
    # evidence records.
    missing_checksums, invalid_records = (
        collect_missing_checksum_files(
            files,
            source_case_number,
        )
    )

    if invalid_records:
        return build_response(
            400,
            {
                "message": (
                    "Move blocked because one or more "
                    "source evidence records are invalid"
                ),
                "failed": invalid_records,
                "status": "REJECTED",
            },
        )

    if missing_checksums:
        return build_response(
            409,
            {
                "message": (
                    "Move blocked because one or more files "
                    "do not have a checksum in DynamoDB"
                ),
                "failed": missing_checksums,
                "status": "REJECTED",
            },
        )

    move_event_name = (
        "TEMP_FILE_MOVED_TO_CASE"
        if is_temp_source and not is_temp_destination
        else "TEMP_FILE_REORGANIZED"
        if is_temp_source and is_temp_destination
        else "EVIDENCE_MOVED"
    )

    if not jobs_table:
        moved, failed = execute_moves(
            files,
            source_case_number,
            resolved_destination_case_number,
            destination_prefix,
            path_owner_id,
            user_id,
            user_name,
            email,
            move_event_name,
        )

        if failed and not moved:
            checksum_failure = any(
                item.get("reason")
                == "Checksum missing in DynamoDB"
                for item in failed
            )

            return build_response(
                409 if checksum_failure else 500,
                {
                    "message": (
                        "Move blocked because checksum is "
                        "missing in DynamoDB"
                        if checksum_failure
                        else "All items failed to move"
                    ),
                    "failed": failed,
                    "status": "REJECTED",
                },
            )

        return build_response(
            200,
            {
                "message": (
                    f"{len(moved)} item(s) moved successfully"
                ),
                "moved": moved,
                "failed": failed,
                "status": "COMPLETED",
                "destination_path_used": (
                    f"private/{path_owner_id}/"
                    f"{destination_case_number}/"
                ),
                "destination_prefix_received": (
                    destination_prefix
                ),
            },
        )

    job_id = str(uuid.uuid4())

    jobs_table.put_item(
        Item={
            "job_id": job_id,
            "status": "PENDING",
            "requested_by": user_id,
            "created_at": datetime.utcnow().isoformat(),
            "expiry_time": int(
                (
                    datetime.now(timezone.utc)
                    + timedelta(days=1)
                ).timestamp()
            ),
        }
    )

    lambda_client.invoke(
        FunctionName=context.invoked_function_arn,
        InvocationType="Event",
        Payload=json.dumps({
            "job_id": job_id,
            "files": files,
            "source_case_number": source_case_number,
            "destination_case_number": (
                resolved_destination_case_number
            ),
            "destination_prefix": destination_prefix,
            "path_owner_id": path_owner_id,
            "user_id": user_id,
            "user_name": user_name,
            "email": email,
            "move_event_name": move_event_name,
        }).encode("utf-8"),
    )

    return build_response(
        202,
        {
            "job_id": job_id,
            "status": "PENDING",
        },
    )
def lambda_handler(event, context):
    # Async self-invoke worker path — the payload from start_move_job has a
    # bare job_id with no API Gateway envelope, unlike a real HTTP request.
    if "job_id" in event and "requestContext" not in event:
        return run_move_job(event)

    try:
        claims = event["requestContext"]["authorizer"]['jwt']["claims"]
        user_id = claims["sub"]

        body = json.loads(event.get("body", "{}"))
        mode = body.get("mode", "move-start")

        if mode == "move-status":
            return get_move_status(body)

        return start_move_job(body, claims, user_id, context)

    except Exception as e:
        # NOTE: this used to swallow the real exception entirely (bare
        # `except Exception:` with no logging) — the generic message went
        # back to the client but nothing was ever written to CloudWatch,
        # so failures here were completely invisible. Always log before
        # returning a generic error.
        print("moveEvidence lambda_handler failed:", repr(e))
        traceback.print_exc()
        return build_response(500, {"message": "Internal server error"})



def normalize_checksum(value):
    """
    Normalize a checksum value read from DynamoDB.

    DynamoDB is the source of truth for the evidence checksum.
    S3 checksum headers are not used for evidence validation.
    """
    if value is None:
        return None

    if isinstance(value, str):
        value = value.strip()
        return value if value else None

    value_as_string = str(value).strip()
    return value_as_string if value_as_string else None


def has_checksum(record: dict) -> bool:
    """
    Return True only when a DynamoDB FILE record contains a non-empty
    checksum field.
    """
    if not record:
        return False

    return normalize_checksum(record.get("checksum")) is not None


def collect_missing_checksum_files(files, source_case_number):
    """
    Validate every selected evidence item before a move starts.

    Rules:
    - FILE records must have a non-empty DynamoDB checksum.
    - FOLDER records do not require a checksum.
    - Every FILE nested inside a selected folder must have a checksum.
    - Missing or malformed DynamoDB records block the entire move.

    Returns:
        missing_checksums: files without a DynamoDB checksum
        invalid_records: missing or malformed source records
    """
    missing_checksums = []
    invalid_records = []
    checked_paths = set()

    for requested_file in files:
        file_name_path = requested_file.get("file_name_path")

        if not file_name_path:
            invalid_records.append({
                "file": "unknown",
                "reason": "Missing file_name_path",
            })
            continue

        if file_name_path in checked_paths:
            continue

        checked_paths.add(file_name_path)

        try:
            record = evidence_table.get_item(
                Key={
                    "case_number": source_case_number,
                    "file_name_path": file_name_path,
                },
                ConsistentRead=True,
            ).get("Item")
        except ClientError as error:
            print(
                "Checksum validation DynamoDB read failed:",
                file_name_path,
                repr(error),
            )
            invalid_records.append({
                "file": file_name_path,
                "file_name_path": file_name_path,
                "reason": "Unable to read evidence record from DynamoDB",
            })
            continue

        if not record:
            invalid_records.append({
                "file": file_name_path,
                "file_name_path": file_name_path,
                "reason": "Record not found in DynamoDB",
            })
            continue

        record_type = (record.get("type") or "").upper()

        if record_type == "FOLDER":
            descendants, children_prefix = get_all_descendants(
                source_case_number,
                record["file_name_path"],
            )

            if not children_prefix:
                invalid_records.append({
                    "file": record.get("name", file_name_path),
                    "file_name_path": file_name_path,
                    "reason": "Malformed folder path",
                })
                continue

            for child in descendants:
                child_path = child.get("file_name_path")

                if not child_path:
                    invalid_records.append({
                        "file": child.get("name", "unknown"),
                        "reason": "Nested evidence record is missing file_name_path",
                    })
                    continue

                if child_path in checked_paths:
                    continue

                checked_paths.add(child_path)

                child_type = (child.get("type") or "").upper()

                # Folder records themselves do not need checksums.
                if child_type == "FOLDER":
                    continue

                if not has_checksum(child):
                    missing_checksums.append({
                        "file": child.get("name", child_path),
                        "file_name_path": child_path,
                        "reason": "Checksum missing in DynamoDB",
                    })

        elif not has_checksum(record):
            missing_checksums.append({
                "file": record.get("name", file_name_path),
                "file_name_path": file_name_path,
                "reason": "Checksum missing in DynamoDB",
            })

    return missing_checksums, invalid_records