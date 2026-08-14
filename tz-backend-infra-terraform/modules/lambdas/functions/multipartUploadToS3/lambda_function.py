import json
import os
import boto3
import logging
from boto3.dynamodb.conditions import Key
from utils import resolve_access
import re
import uuid
import html
import unicodedata
from botocore.config import Config
from botocore.exceptions import ClientError

_region = os.environ["AWS_REGION"]
s3 = boto3.client(
    "s3",
    region_name=_region,
    endpoint_url=f"https://s3.{_region}.amazonaws.com",
    config=Config(
        signature_version="s3v4",
        s3={"addressing_style": "virtual"}
    )
)
BUCKET = os.environ["BUCKET"]
EVIDENCE_TABLE = os.environ['EVIDENCE_TABLE']
logger = logging.getLogger()
logger.setLevel(logging.INFO)

dynamodb = boto3.resource('dynamodb')
evidence_table = dynamodb.Table(EVIDENCE_TABLE)

ADMIN_ROLE_NAME = os.environ['ADMIN_ROLE_NAME']
# added
# ADDED: KMS key ARN from environment variable
# WHY: Multipart upload was using AES256 (S3-managed keys) instead of
# customer-managed KMS key — this bypasses the KMS encryption policy
# applied to the bucket and loses audit trail in CloudTrail
# KMS_KEY_ARN = os.environ.get("KMS_KEY_ARN", "")

SAFE_FILENAME_RE = re.compile(r"^[A-Za-z0-9._\- ()]+$")
# SAFE_EXTENSION_RE = re.compile(r"^\.[A-Za-z0-9]+$")

def safe_output(value) -> str:
    """
    Encode/escape data that could be influenced by user input before returning it to clients
    (browser/HTML contexts). Do NOT use this for internal S3 keys or DynamoDB keys.
    """
    if value is None:
        return ""
    return html.escape(str(value), quote=True)


FORBIDDEN_CHARS_RE = re.compile(r'[\/\\:*?"<>|]')  # Windows + POSIX unsafe
CONTROL_CHARS_RE = re.compile(r"[\x00-\x1F\x7F]")

SAFE_EXTENSION_RE = re.compile(r"^\.[A-Za-z0-9]{1,10}$")

def sanitize_filename(name: str, default: str = "file") -> str:

    # Strip path
    name = os.path.basename(name)

    # Normalize Unicode (CRITICAL)
    name = unicodedata.normalize("NFC", name)

    # Remove control characters
    name = CONTROL_CHARS_RE.sub("", name).strip()

    # Replace forbidden filesystem characters
    name = FORBIDDEN_CHARS_RE.sub("_", name)

    base, ext = os.path.splitext(name)

    # Enforce safe extension only
    if not SAFE_EXTENSION_RE.fullmatch(ext):
        ext = ""

    if not base.strip():
        base = default

    # Enforce filesystem length safety (S3 is fine, OS is not)
    final_name = f"{base}{ext}"[:255]

    return final_name



# def sanitize_filename(name: str, default: str = "file") -> str:
#     ext = ""

#     if isinstance(name, str):
#         name = os.path.basename(name)
#         name = unicodedata.normalize("NFC", name)
#         name = re.sub(r"[\x00-\x1F\x7F]", "", name).strip()
#         ext = os.path.splitext(name)[1]

#         if SAFE_FILENAME_RE.fullmatch(name):
#             return name

#         if not SAFE_EXTENSION_RE.fullmatch(ext):
#             ext = ""

#     return f"file_{uuid.uuid4().hex[:8]}{ext}"


def lambda_handler(event, context):
    logger.info(f'Event: {json.dumps(event)}')
    try:
        claims = event["requestContext"]["authorizer"]['jwt']["claims"]

        user_id = claims["sub"]
        body = json.loads(event.get("body", "{}"))

        proxy = event.get("pathParameters", {}).get("proxy", "")
        logging.info(f'proxy: {proxy}')

        key = body.get('fileName', '') or body.get('key', '')
        logging.info(f"Key to upload: {key}")


        if not key:
            return {
                "statusCode": 400,
                "body": json.dumps({
                    "message": "Key does not exist"
                })
            }

        if "/Transcribe/" in key:
            return {
                "statusCode": 400,
                "body": json.dumps({
                    "message": "Uploads are not allowed in the Transcribe folder. This folder is system-generated"
                })
            }

        if "/Translate/" in key:
            return {
                "statusCode": 400,
                "body": json.dumps({
                    "message": "Uploads are not allowed in the Translate folder. This folder is system-generated."
                })
            }

        parts = key.split('/')
        case_number = parts[1]
        logger.info(f'Case Number: {case_number}')

        access = resolve_access(claims, user_id, case_number)
        logger.info(f"access: {access}")
        if access["statusCode"] != 200:
            return {
                "statusCode": access["statusCode"],
                "body": json.dumps({"message": access["message"]})
            }

        # Only override user_id when the caller is actually an admin AND the body
        # provides a non-empty user_id. Running this unconditionally breaks the
        # "temp" case for regular users (empty user_id -> GSI query crash).
        if access.get('role', '') == ADMIN_ROLE_NAME:
            body_user_id = body.get('user_id', '').strip()
            if body_user_id:
                user_id = body_user_id

        file_name_path = f"PARENT#{'/'.join(parts[1:-1])}#NODE#{parts[-1]}"
        logging.info(f"file_name_path: {file_name_path}")

        if proxy == "initiate":
            return initiate_upload(body, user_id)
        elif proxy == "presign-batch":
            return presign_batch(body, user_id)
        elif proxy == "presign":
            return generate_presigned_urls(body, user_id)
        elif proxy == "complete":
            return complete_upload(body, user_id)
        elif proxy == "list-parts":
            return list_uploaded_parts(body)
        elif proxy == "abort":
            return abort_upload(body, user_id)
        else:
            return {"statusCode": 404, "body": json.dumps({"error": "Not found"})}

    except Exception as e:
        logger.exception(f"Unhandled Exception: {e}")
        return {
            "statusCode": 500,
            "body": json.dumps({
                "message": "Something went wrong"
            })
        }


def create_upload_lock(case_number, folder_path, filename, upload_id=""):
    """
    Atomically reserve a filename during upload.
    Returns True if reservation succeeds, False if the name is already taken
    (i.e. an upload for this exact filename is already in progress).

    IMPORTANT: writes "name" so _resolve_unique_name can see this lock when
    scanning for conflicts (that field being absent was the original bug —
    the dedup scan silently skips items with no "name").
    """
    lock_key = f"UPLOAD_LOCK#{folder_path}#NODE#{filename}"

    try:
        evidence_table.put_item(
            Item={
                "case_number": case_number,
                "file_name_path": lock_key,
                "name": filename,
                "status": "UPLOADING",
                "upload_id": upload_id
            },
            ConditionExpression="attribute_not_exists(file_name_path)"
        )
        return True

    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return False
        raise


def set_upload_lock_id(case_number, folder_path, filename, upload_id):
    """
    Attach the real S3 UploadId to an already-created lock record
    (the multipart upload id isn't known until after create_upload_lock runs).
    """
    lock_key = f"UPLOAD_LOCK#{folder_path}#NODE#{filename}"
    try:
        evidence_table.update_item(
            Key={
                "case_number": case_number,
                "file_name_path": lock_key
            },
            UpdateExpression="SET upload_id = :u",
            ExpressionAttributeValues={":u": upload_id}
        )
    except Exception:
        logger.exception(f"Failed attaching upload id to lock {lock_key}")


def delete_upload_lock(case_number, folder_path, filename):
    """
    Remove upload reservation. Call this on both successful completion
    and on abort, or the filename stays blocked forever.
    """
    lock_key = f"UPLOAD_LOCK#{folder_path}#NODE#{filename}"

    try:
        evidence_table.delete_item(
            Key={
                "case_number": case_number,
                "file_name_path": lock_key
            }
        )
    except Exception:
        logger.exception(f"Failed deleting upload lock {lock_key}")


def _resolve_unique_name(original_name: str, folder_path: str, case_number: str, user_id="") -> str:
    """
    Query DynamoDB for existing names under folder_path and return a suffixed
    name if original_name already exists e.g. "report.pdf" -> "report_1.pdf".
    Returns original_name unchanged when no conflict is found.

    folder_path must include a trailing slash, e.g. "case_number/subfolder/".
    The expected DynamoDB key format is: PARENT#{folder_path}#NODE#{filename}

    NOTE: this alone does not prevent a race between two concurrent requests —
    it only picks a *candidate* name. The actual exclusivity guarantee comes
    from create_upload_lock's conditional put. Callers must loop:
    resolve -> try lock -> on failure, resolve again (now that names have grown).
    """
    ext = ('.' + original_name.rsplit('.', 1)[-1]) if '.' in original_name else ''
    base = original_name[: -len(ext)] if ext else original_name

    if case_number == "temp":
        if not user_id:
            logger.error("_resolve_unique_name: user_id is empty for temp case — skipping dedup")
            return original_name
        response = evidence_table.query(
            KeyConditionExpression=Key("case_number").eq(f"temp_{user_id}") &
            Key("file_name_path").begins_with(f"PARENT#{folder_path}#NODE#")
        )
    else:
        response = evidence_table.query(
            KeyConditionExpression=Key("case_number").eq(case_number)
        )

    items = response.get("Items", [])

    expected_prefix = f"PARENT#{folder_path}#NODE#"
    lock_prefix = f"UPLOAD_LOCK#{folder_path}#NODE#"

    logger.info(f"dedup-case_number={case_number} and user_id={user_id}")
    logger.info(f"folder_path={folder_path} expected_prefix={expected_prefix}")
    logger.info(f"items_returned={len(items)}")

    existing_names = set()
    for item in items:
        fnp = item.get("file_name_path", "")
        name = item.get("name", "")
        if not name:
            continue
        if fnp.startswith(expected_prefix) or fnp.startswith(lock_prefix):
            existing_names.add(name)

    logger.info(f"existing_names in folder: {existing_names}")

    if original_name not in existing_names:
        return original_name

    counter = 1
    while f"{base}_{counter}{ext}" in existing_names:
        counter += 1
    return sanitize_filename(f"{base}_{counter}{ext}")


def initiate_upload(body, user_id):
    file_name = body["fileName"]
    content_type = body.get("contentType", "application/octet-stream")
    metadata = body.get("metadata", {})
    parts = file_name.split('/')
    original_basename = parts[-1]                      # "report.pdf"
    case_number = parts[1] if len(parts) > 1 else ''   # "2018-0146732"
    folder_parts = parts[1:-1]                         # ["2018-0146732", "subfolder"]

    folder_path = "/".join(folder_parts) + "/"         # "2025-6710111/" or ".../Transcribe/"
    # Lock records for "temp" case are scoped per-user, same as _resolve_unique_name
    lock_case_number = f"temp_{user_id}" if case_number == "temp" else case_number

    resolved_basename = None
    max_attempts = 100

    try:
        for attempt in range(max_attempts):
            candidate = _resolve_unique_name(
                original_basename,
                folder_path,
                case_number,
                user_id
            )
            candidate = sanitize_filename(candidate)

            reserved = create_upload_lock(
                lock_case_number,
                folder_path,
                candidate
            )

            if reserved:
                resolved_basename = candidate
                break

            logger.info(f"Name '{candidate}' already locked, retrying (attempt {attempt + 1})")
            # Loop again: another upload holds `candidate` now, so the next
            # _resolve_unique_name call will see it (it scans UPLOAD_LOCK# items
            # too) and produce the next suffix.

        if resolved_basename is None:
            raise Exception(f"Could not reserve a unique filename for '{original_basename}' after {max_attempts} attempts")

        logger.info(f"original={original_basename} resolved={resolved_basename}")

    except Exception as e:
        logger.exception(f"initiate_upload failed: {e}")
        raise

    # key stays without "private/" — presign/complete/abort all do f"private/{key}"
    key_without_prefix = '/'.join(parts[:-1] + [resolved_basename])  # "{userId}/{case_number}/.../report_1.pdf"
    full_s3_key = f"private/{key_without_prefix}"                    # "private/{userId}/{case_number}/.../report_1.pdf"

    logger.info(f"Upload initiated: original={file_name} resolved={full_s3_key}")

    try:
        response = s3.create_multipart_upload(
            Bucket=BUCKET,
            Key=full_s3_key,
            ContentType=content_type,
            Metadata=metadata,
            ServerSideEncryption="AES256",
            ChecksumAlgorithm='SHA256'
        )
    except Exception:
        # Roll back the reservation if S3 never actually accepted the upload,
        # otherwise the filename stays locked forever with no upload behind it.
        logger.exception("create_multipart_upload failed after lock was reserved — releasing lock")
        delete_upload_lock(lock_case_number, folder_path, resolved_basename)
        raise

    set_upload_lock_id(lock_case_number, folder_path, resolved_basename, response["UploadId"])

    logger.info(f'UploadId generated: {response["UploadId"]}')
    return {
        "statusCode": 200,
        "body": json.dumps({
            "uploadId": response["UploadId"],
            "key": key_without_prefix,          # WITHOUT "private/" — presign/complete add it back
            "resolvedName": resolved_basename,   # frontend shows rename toast if differs from original
        })
    }


def presign_batch(body, user_id):
    try:
        upload_id = body.get('uploadId')
        key = body.get('key')
        parts = body.get('parts', [])

        if not upload_id or not key or not parts:
            return {
                "statusCode": 400,
                "body": json.dumps({"message": "Missing required fields"})
            }

        if len(parts) > 10:
            return {"statusCode": 400, "body": json.dumps({"message": "Maximum 10 parts per batch"})}

        prefix = f"private/{key}"
        presigned_urls = []
        for part in parts:
            part_number = part.get('partNumber')
            checksum = part.get('checksum')

            if not part_number or not checksum:
                return {"statusCode": 400, "body": json.dumps({"message": "Each part must have partNumber and checksum"})}

            url = s3.generate_presigned_url(
                ClientMethod="upload_part",
                Params={
                    'Bucket': BUCKET,
                    'Key': prefix,
                    "UploadId": upload_id,
                    'ChecksumSHA256': checksum,
                    "PartNumber": part_number,
                },
                ExpiresIn=3600,  # 1 hour
            )

            presigned_urls.append({
                'partNumber': part_number,
                'url': url
            })

        logger.info(f"Generated {len(presigned_urls)} presigned URLs for upload {upload_id}")

        return {"statusCode": 200, "body": json.dumps({"urls": presigned_urls})}

    except Exception as e:
        logger.error(f"Error in presign_batch: {str(e)}")
        return {"statusCode": 500, "body": json.dumps({"message": "Failed to generate presigned URLs"})}


def generate_presigned_urls(body, user_id):
    upload_id = body["uploadId"]
    key = body["key"]
    part_numbers = body["partNumbers"]
    checksum = body.get('checksum', '')
    urls = []
    logger.info(f'Generating presigned urls for parts: {part_numbers}')
    prefix = f"private/{key}"
    for part_number in part_numbers:
        url = s3.generate_presigned_url(
            ClientMethod="upload_part",
            Params={
                "Bucket": BUCKET,
                "Key": prefix,
                "UploadId": upload_id,
                "PartNumber": part_number,
                "ChecksumSHA256": checksum
            },
            ExpiresIn=3600
        )
        urls.append({"partNumber": part_number, "url": url})

    logger.info(f'Presigned urls generation completed for prefix: {prefix}')
    return {"statusCode": 200, "body": json.dumps({"urls": urls})}


def _lock_coords_from_key(key, user_id):
    """
    Derive (lock_case_number, folder_path, filename) from a client-supplied
    `key` (the value returned as "key" from initiate_upload), the same way
    initiate_upload derived them from fileName. Needed so complete/abort can
    release the correct lock record.
    """
    parts = key.split('/')
    filename = parts[-1]
    case_number = parts[1] if len(parts) > 1 else ''
    folder_path = "/".join(parts[1:-1]) + "/"
    lock_case_number = f"temp_{user_id}" if case_number == "temp" else case_number
    return lock_case_number, folder_path, filename


def complete_upload(body, user_id):
    print('entered in complete_upload')
    upload_id = body["uploadId"]
    key = body["key"]
    parts = body["parts"]

    if not parts:
        return {
            "statusCode": 400,
            "body": json.dumps({"message": "No parts to complete: file may be empty or upload failed"})
        }

    prefix = f"private/{key}"
    try:
        response = s3.complete_multipart_upload(
            Bucket=BUCKET, Key=prefix, UploadId=upload_id,
            MultipartUpload={"Parts": parts}
        )
        print('complete response: ', response)
    except Exception as e:
        logger.exception(f"complete_multipart_upload failed for {prefix}: {e}")
        return {"statusCode": 400, "body": json.dumps({"message": "Failed to complete upload"})}

    # Release the reservation now that the upload is done — otherwise the
    # filename stays blocked for future uploads even though it succeeded.
    lock_case_number, folder_path, filename = _lock_coords_from_key(key, user_id)
    delete_upload_lock(lock_case_number, folder_path, filename)

    logger.info(f"Upload completed for prefix: {prefix}")
    return {"statusCode": 200, "body": json.dumps({"location": response["Location"]})}

# List uploaded parts
def list_uploaded_parts(body):
    upload_id = body["uploadId"]
    key = body["key"]

    response = s3.list_parts(
        Bucket=BUCKET,
        Key=key,
        UploadId=upload_id
    )

    uploaded_parts = [{"PartNumber": p["PartNumber"], "ETag": p["ETag"]} for p in response.get("Parts", [])]

    return {"statusCode": 200, "body": json.dumps({"uploadedParts": uploaded_parts})}


def abort_upload(body, user_id=None):
    upload_id = body["uploadId"]
    key = body["key"]

    prefix = f"private/{key}"
    s3.abort_multipart_upload(Bucket=BUCKET, Key=prefix, UploadId=upload_id)

    # Release the reservation so this filename is available again.
    lock_case_number, folder_path, filename = _lock_coords_from_key(key, user_id or "")
    delete_upload_lock(lock_case_number, folder_path, filename)

    return {"statusCode": 200, "body": json.dumps({"aborted": True})}