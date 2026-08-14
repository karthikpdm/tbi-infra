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
#added
from botocore.config import Config
# s3 = boto3.client("s3")

# added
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
KMS_KEY_ARN = os.environ.get("KMS_KEY_ARN", "")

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

        # BUG FIX 1 & 3: Only override user_id when the caller is actually an admin
        # AND the body provides a non-empty user_id. The old code ran unconditionally,
        # so a regular user uploading to "temp" would get user_id = "" (body has no
        # user_id field), causing the GSI query to crash with ValidationException.
        if access.get('role', '') == ADMIN_ROLE_NAME:
            body_user_id = body.get('user_id', '').strip()
            if body_user_id:
                user_id = body_user_id

        file_name_path = f"PARENT#{'/'.join(parts[1:-1])}#NODE#{parts[-1]}"
        logging.info(f"file_name_path: {file_name_path}")

        if proxy == "initiate":
            return initiate_upload(body, user_id)
        elif proxy == "presign":
            return generate_presigned_urls(body, user_id)
        elif proxy == "complete":
            return complete_upload(body, user_id)
        elif proxy == "list-parts":
            return list_uploaded_parts(body)
        elif proxy == "abort":
            return abort_upload(body)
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


def _resolve_unique_name(original_name: str, folder_path: str, case_number: str, user_id="") -> str:
    """
    Query DynamoDB for existing names under folder_path and return a suffixed
    name if original_name already exists e.g. "report.pdf" -> "report_1.pdf".
    Returns original_name unchanged when no conflict is found.

    folder_path must include a trailing slash, e.g. "case_number/subfolder/".
    The expected DynamoDB key format is: PARENT#{folder_path}#NODE#{filename}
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

    # DynamoDB stores keys as PARENT#case_number/subfolder/#NODE#filename
    # folder_path already has a trailing slash (e.g. "2025-6710111/" or "2025-6710111/Transcribe/")
    # so this prefix correctly matches the stored format.
    expected_prefix = f"PARENT#{folder_path}#NODE#"

    logger.info(f"dedup-case_number={case_number} and user_id={user_id}")
    logger.info(f"folder_path={folder_path} expected_prefix={expected_prefix}")
    logger.info(f"items_returned={len(items)}")

    existing_names = set()
    for item in items:
        fnp = item.get("file_name_path", "")
        name = item.get("name", "")
        if fnp.startswith(expected_prefix) and name:
            existing_names.add(name)

    logger.info(f"existing_names in folder: {existing_names}")

    if original_name not in existing_names:
        return original_name

    counter = 1
    while f"{base}_{counter}{ext}" in existing_names:
        counter += 1
    return sanitize_filename(f"{base}_{counter}{ext}")


# Initiate — dedup resolution happens here before creating multipart upload
def initiate_upload(body, user_id):
    file_name = body["fileName"]
    content_type = body.get("contentType", "application/octet-stream")
    metadata = body.get("metadata", {})
    parts = file_name.split('/')
    original_basename = parts[-1]                     # "report.pdf"
    case_number = parts[1] if len(parts) > 1 else ''  # "2018-0146732"
    folder_parts = parts[1:-1]                        # ["2018-0146732", "subfolder"]

    folder_path = "/".join(folder_parts) + "/"        # "2025-6710111/" or "2025-6710111/Transcribe/"

    try:
        print('original_basename: ', original_basename)
        print('folder_path: ', folder_path)
        print('case_number: ', case_number)
        print('user_id: ', user_id)
        resolved_basename = _resolve_unique_name(original_basename, folder_path, case_number, user_id)
        print('resolved_basename: ', resolved_basename)
        resolved_basename = sanitize_filename(resolved_basename)
        print('resolved_basename new: ', resolved_basename)
    except Exception as e:
        logger.exception(f"initiate_upload: dedup failed, using original. {e}")
        resolved_basename = original_basename

    # key stays without "private/" — presign/complete/abort all do f"private/{key}"
    key_without_prefix = '/'.join(parts[:-1] + [resolved_basename])  # "{userId}/{case_number}/.../report_1.pdf"
    full_s3_key = f"private/{key_without_prefix}"                     # "private/{userId}/{case_number}/.../report_1.pdf"

    logger.info(f"Upload initiated: original={file_name} resolved={full_s3_key}")
    # added
    response = s3.create_multipart_upload(
        Bucket=BUCKET,
        Key=full_s3_key,
        ContentType=content_type,
        Metadata=metadata,
        # ServerSideEncryption="AES256",
        ServerSideEncryption="aws:kms",
        SSEKMSKeyId=KMS_KEY_ARN,
        ChecksumAlgorithm='SHA256'
    )
    logger.info(f'UploadId generated: {response["UploadId"]}')
    return {
        "statusCode": 200,
        "body": json.dumps({
            "uploadId": response["UploadId"],
            "key": key_without_prefix,          # WITHOUT "private/" — presign/complete add it back
            "resolvedName": resolved_basename,   # frontend shows rename toast if differs from original
        })
    }

# Presigned URLs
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

# Complete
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

# Abort
def abort_upload(body):
    upload_id = body["uploadId"]
    key = body["key"]

    prefix = f"private/{key}"
    s3.abort_multipart_upload(Bucket=BUCKET, Key=prefix, UploadId=upload_id)

    return {"statusCode": 200, "body": json.dumps({"aborted": True})}
 