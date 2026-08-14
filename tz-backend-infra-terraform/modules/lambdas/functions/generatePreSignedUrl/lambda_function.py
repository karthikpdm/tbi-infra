import json
import os
import uuid
import logging
import boto3
import time
import re
from botocore.config import Config          # ← ADD THIS LINE — was missing
from botocore.exceptions import ClientError
from urllib.parse import quote
from datetime import datetime
from decimal import Decimal
from boto3.dynamodb.conditions import Key, Attr
import hashlib
from html import escape
from datetime import timezone, timedelta

logger = logging.getLogger()
logger.setLevel(logging.INFO)




# ─────────────────────────────────────────────────────────────────────────────
# SECURITY FIX: Force Signature Version 4 on S3 client
#
# WHY THIS IS NEEDED:
#   The S3 bucket uses KMS encryption (SSE-KMS via customer managed key).
#   AWS requires Signature Version 4 (SigV4) for ALL operations on
#   KMS-encrypted S3 objects — including generating pre-signed URLs.
#
# WHAT WAS HAPPENING:
#   boto3 by default may use SigV2 for pre-signed URL generation in some
#   regions or configurations. When the frontend tried to use the URL to
#   download a file, S3 rejected it with:
#   "Requests specifying Server Side Encryption with AWS KMS managed keys
#    require AWS Signature Version 4."
#
# THE FIX:
#   Explicitly pass Config(signature_version='s3v4') to the boto3 S3 client.
#   This forces ALL requests — including generate_presigned_url() calls —
#   to use SigV4 regardless of region or boto3 default behavior.
#
# REFERENCE:
#   https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html
#   "If you created a presigned URL using a temporary token, then the URL
#    expires when the token expires, even if the URL was created with a
#    later expiration time. SigV4 is required for KMS-encrypted objects."
# ─────────────────────────────────────────────────────────────────────────────

# OLD CODE — removed because it does not specify SigV4
# s3 = boto3.client("s3")

# NEW CODE — SigV4 explicitly enforced
s3 = boto3.client(
    "s3",
    config=Config(
        signature_version="s3v4",
        # region_name is read automatically from the Lambda execution environment
        # (AWS_REGION env var injected by Lambda runtime) — no need to hardcode
    )
)
dynamodb = boto3.resource("dynamodb")
lambda_client = boto3.client("lambda")

DEFAULT_BUCKET = os.environ["BUCKET"]
TRANSCRIBE_BUCKET = os.environ.get("TRANSCRIBE_BUCKET", "tbi-transcribe-output")
CASE_TABLE = os.environ["CASE_TABLE"]
RECEIVED_CASE_TABLE = os.environ["RECEIVED_CASE_TABLE"]
EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"]
ADMIN_ROLE_NAME = os.environ["ADMIN_ROLE_NAME"]
LOG_TABLE_NAME = os.environ.get("LOG_TABLE", "")

ZIP_JOBS_TABLE = os.environ.get("ZIP_JOBS_TABLE", "")
ZIP_WORKER_FN = os.environ.get("ZIP_WORKER_FN", "")

owner_table = dynamodb.Table(CASE_TABLE)
receiver_table = dynamodb.Table(RECEIVED_CASE_TABLE)
evidence_table = dynamodb.Table(EVIDENCE_TABLE)
log_table = dynamodb.Table(LOG_TABLE_NAME) if LOG_TABLE_NAME else None
jobs_table = dynamodb.Table(ZIP_JOBS_TABLE) if ZIP_JOBS_TABLE else None

SAFE_FILENAME_RE = re.compile(r"^[A-Za-z0-9._\- ()]+$")

def sanitize_filename(name: str, default: str = "download.pdf") -> str:
    """
    Prevent XSS / header injection via filenames.
    - strips path elements
    - removes control characters
    - allow-lists safe characters only
    """
    if not name or not isinstance(name, str):
        return default

    # basename only (prevents ../ or path tricks)
    name = os.path.basename(name)

    # strip control characters
    name = re.sub(r"[\x00-\x1F\x7F]", "", name)

    # allow-list
    if not SAFE_FILENAME_RE.fullmatch(name):
        return default

    return name
def cors_headers():
    return {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "Authorization,Content-Type",
        "Access-Control-Allow-Methods": "POST,OPTIONS",
    }

def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": cors_headers(),
        "body": json.dumps(body),
    }

def validate_user_name(user_name):
    """
    Validate user_name format to prevent injection attacks.
    Allows alphanumeric, hyphens, underscores, and @ symbols for email-like identifiers.
    """
    if not user_name or not isinstance(user_name, str):
        return False
    return bool(re.match(r'^[a-zA-Z0-9_@.\-]+$', user_name))

def validate_case_number(case_number):
    """
    Validate case_number format to prevent injection attacks.
    Allows alphanumeric, hyphens, underscores, and 'temp' keyword.
    """
    if not case_number or not isinstance(case_number, str):
        return False
    return bool(re.match(r'^[a-zA-Z0-9_-]+$', case_number))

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
    return claims or {}

def normalize_key(k):
    if isinstance(k, str) and k.startswith("s3://"):
        parts = k.split("/", 3)
        if len(parts) == 4:
            return parts[3]
    if isinstance(k, str) and k.startswith("/"):
        return k[1:]
    return k

def choose_bucket_for_key(key):
    if isinstance(key, str) and key.startswith("derived/"):
        return TRANSCRIBE_BUCKET
    return DEFAULT_BUCKET

def extract_case_number_from_key(key):
    if not isinstance(key, str):
        return None
    parts = key.split("/")
    if key.startswith("derived/"):
        return parts[1] if len(parts) > 1 else None
    if key.startswith("private/"):
        return parts[2] if len(parts) > 2 else None
    return None

def isUserAllowedToGetUrl(user_sub, case_number):
    # Validate inputs to prevent NoSQL injection
    if not validate_user_name(user_sub):
        logger.warning("Invalid user_sub format: %s", safe_log(user_sub))
        return False

    if not validate_case_number(case_number):
        logger.warning("Invalid case_number format: %s", safe_log(case_number))
        return False

    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
    owner_resp = owner_table.get_item(
        Key={"user_name": user_sub, "case_number": case_number}
    )
    if "Item" in owner_resp:
        return True

    receiver_resp = receiver_table.get_item(
        Key={
            "receiver_user_id": f"RECEIVER#{user_sub}",
            "case_number": case_number,
        }
    )
    if "Item" in receiver_resp:
        permissions = receiver_resp["Item"].get("permissions", {})
        return bool(permissions.get("read", False))

    return False

def make_download_filename(s3_key):
    print('sssss: ', s3_key)
    if not isinstance(s3_key, str):
        return "download.pdf"
    
    parts = s3_key.split("/")
    if s3_key.startswith("derived/") and len(parts) >= 3:
        evidence_number = sanitize_filename(parts[2], "evidence")
        return f"{evidence_number}-english.pdf"
    base = sanitize_filename(parts[-1] if parts else "download.pdf")
    print('bbbbbbbbbbb: ', base)
    if base.lower() == "en.pdf":
        return "english.pdf"
    return base


def resolve_s3_key_from_evidence_index(file_name_path, user_sub=None):
    if not isinstance(file_name_path, str) or not file_name_path.startswith("PARENT#"):
        return file_name_path

    remainder = file_name_path[len("PARENT#"):]
    logical_case = remainder.split("/", 1)[0]

    if logical_case == "temp":
        if not user_sub:
            raise ValueError("user_sub required to resolve temp PARENT key")

        case_number = f"temp_{user_sub}"
    else:
        case_number = logical_case

    resp = evidence_table.get_item(
        Key={
            "case_number": case_number, "file_name_path": file_name_path,
        }
    )

    item = resp.get("Item")
    if not item or not item.get("s3_key"):
        raise KeyError(f"s3_key not found for {file_name_path}")

    return item["s3_key"]

def get_file_type(name):
    if not name:
        return None
    ext = name.split(".")[-1].lower()
    if ext in ("jpg", "jpeg", "png", "gif", "webp", "bmp", "svg"):
        return "image"
    if ext in ("mp4", "webm", "avi", "mov", "ogg"):
        return "video"
    if ext in ("mp3", "wav", "aac", "flac", "m4a"):
        return "audio"
    if ext in ("pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "csv"):
        return "document"
    return "unknown"

def resolve_case_owner(user_sub, case_number):
    # Validate inputs to prevent NoSQL injection
    if not validate_user_name(user_sub):
        logger.warning(f"Invalid user_sub format: {user_sub}")
        return None

    if not validate_case_number(case_number):
        logger.warning(f"Invalid case_number format: {case_number}")
        return None
    
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")

    owner_resp = owner_table.get_item(
        Key={"user_name": user_sub, "case_number": case_number}
    )
    if "Item" in owner_resp:
        return user_sub

    receiver_resp = receiver_table.get_item(
        Key={
            "receiver_user_id": f"RECEIVER#{user_sub}",
            "case_number": case_number,
        }
    )
    if "Item" in receiver_resp:
        return receiver_resp["Item"].get("owner_user_name")

    return None

def get_case_details(owner_user_name, case_number):
    """
    Fetch case details from DynamoDB.
    IMPORTANT: This function assumes inputs are already validated.
    Callers MUST validate with validate_user_name() and validate_case_number() before calling.
    """
    if not owner_user_name or not case_number:
        return {}

    # Additional safety check - validate before DynamoDB query
    if not isinstance(owner_user_name, str) or not isinstance(case_number, str):
        return {}

    if not validate_user_name(owner_user_name) or not validate_case_number(case_number):
        return {}

    try:
        # Use parameterized query with validated inputs
        resp = owner_table.get_item(
            Key={"user_name": owner_user_name, "case_number": case_number}
        )
        return resp.get("Item", {})
    except Exception as e:
        return {}

def get_file_size_from_evidence(case_number, s3_key):
    """
    Query evidence table for file size.
    IMPORTANT: case_number must be pre-validated with validate_case_number() before calling.
    """
    if not case_number or not s3_key:
        return None

    # Additional safety check - validate before DynamoDB query
    if not isinstance(case_number, str) or not isinstance(s3_key, str):
        return None

    if not validate_case_number(case_number):
        return None

    try:
        # Use parameterized query with validated inputs
        resp = evidence_table.query(
            KeyConditionExpression=Key("case_number").eq(case_number),
            FilterExpression=Attr("s3_key").eq(s3_key),
        )
        items = resp.get("Items", [])
        if items:
            size = items[0].get("size")
            if isinstance(size, Decimal):
                return int(size)
            if size is not None:
                return size
    except Exception as e:
        print("Exception occur: ", e)
    return None

def write_log(event_type, event_status, s3_key, user_id, email=None):
    if not log_table:
        return

    try:
        now = datetime.utcnow()
        event_timestamp = now.strftime("%Y-%m-%d %H:%M:%S")

        case_number = extract_case_number_from_key(s3_key)
        if not case_number:
            return None
        file_name = s3_key.split("/")[-1] if s3_key else None

        owner_user = resolve_case_owner(user_id, case_number)

        # Validate before passing to get_case_details to prevent NoSQL injection
        case_details = {}
        if owner_user and validate_user_name(owner_user) and validate_case_number(case_number):
            case_details = get_case_details(owner_user, case_number)

        case_size = case_details.get("size") or case_details.get("updated_size")
        if isinstance(case_size, Decimal):
            case_size = int(case_size)

        file_size = None
        if case_number and case_number != "temp" and validate_case_number(case_number):
            file_size = get_file_size_from_evidence(case_number, s3_key)

        item = {
            "case_number_pk": f"CASE#{case_number}",
            "event_timestamp_sk": f"{event_timestamp}#{event_type}_{event_status}",
            "event_id": str(uuid.uuid4()),
            "event_type": event_type,
            "event_status": event_status,
            "event_timestamp": event_timestamp,
            "event_datetime": now.strftime("%Y-%m-%d"),
            "case_number": case_number,
            "case_title": case_details.get("case_title"),
            "division": case_details.get("division"),
            "unit": case_details.get("unit"),
            "squad": case_details.get("squad"),
            "case_agent_names": case_details.get("case_agents"),
            "jurisdiction": (
                ", ".join(case_details.get("jurisdiction", []))
                if isinstance(case_details.get("jurisdiction"), list)
                else case_details.get("jurisdiction")
            ),
            "case_size": case_size,
            "performed_by": user_id,
            "performed_by_email": email,
            "shared_by_email": email,
            "access_type": "read",
            "file_name": file_name,
            "file_type": get_file_type(file_name),
            "file_size": file_size,
        }

        item = {k: v for k, v in item.items() if v not in (None, "", {})}
        log_table.put_item(Item=item)

    except Exception as e:
        logger.error(f"Failed to write log: {e}", exc_info=True)

def safe_log(value):
    return re.sub(r"[\r\n\t]", " ", str(value)) if value is not None else ""
def lambda_handler(event, context):
    print('event: ', event)
    try:
        if get_method(event) == "OPTIONS":
            return {"statusCode": 200, "headers": cors_headers(), "body": ""}

        claims = get_claims(event)
        if not claims:
            return response(401, {"message": "Unauthorized"})

        user_sub = claims.get("sub")
        email = claims.get("email", "")
        if not user_sub:
            return response(401, {"message": "Unauthorized"})

        body = json.loads(event.get("body", "{}"))
        keys = body.get("key")
        mode = body.get("mode", "view")

        # Validate mode to prevent XSS and log injection attacks
        if mode not in (
            "view",
            "download",
            "download-folder",
            "download-folder-status"
        ):
            return response(
                400,
                {
                    "message": (
                        "Invalid mode. Must be "
                        "'view', 'download', "
                        "'download-folder' or "
                        "'download-folder-status'"
                    )
                },
            )


        role = ""
        try:
            role = json.loads(claims.get("custom:roles", "[]"))[0]
        except Exception as e:
            print("Exception occur: ", e)

        if role == ADMIN_ROLE_NAME and body.get("owner_id"):
            user_sub = body["owner_id"]
            # Validate owner_id format to prevent injection
            if not validate_user_name(user_sub):
                return response(400, {"message": "Invalid owner_id format"})
        
        # ============================================================
        # START DOWNLOAD FOLDER JOB
        # ============================================================
        if mode == "download-folder":

            folder_key = body.get("folder_key")

            if (
                not folder_key
                or not isinstance(folder_key, str)
                or not folder_key.startswith("PARENT#")
            ):
                return response(
                    400,
                    {"message": "Valid folder_key is required"}
                )

            # derive logical case
            remainder = folder_key[len("PARENT#"):]
            logical_case = remainder.split("/", 1)[0]

            # existing authorization check
            if logical_case != "temp":
                if not isUserAllowedToGetUrl(
                    user_sub,
                    logical_case
                ):
                    return response(
                        403,
                        {"message": "Access Denied"}
                    )

            children_prefix = (
                folder_key.replace("/#NODE#", "/")
                + "/"
            )

            case_number = (
                f"temp_{user_sub}"
                if logical_case == "temp"
                else logical_case
            )

            # get one child file
            sample = evidence_table.query(
                KeyConditionExpression=
                    Key("case_number").eq(case_number)
                    &
                    Key("file_name_path").begins_with(
                        children_prefix
                    ),
                Limit=1,
            ).get("Items", [])

            if (
                not sample
                or not sample[0].get("s3_key")
            ):
                return response(
                    200,
                    {"status": "EMPTY"}
                )

            folder_name = folder_key.split("#NODE#")[-1]

            child_s3 = sample[0]["s3_key"]

            root_prefix = (
                child_s3.split(
                    f"/{folder_name}/"
                )[0]
                + f"/{folder_name}/"
            )

            job_id = str(uuid.uuid4())

            zip_key = (
                f"zips/"
                f"{logical_case}/"
                f"{folder_name}-"
                f"{job_id}.zip"
            )

            jobs_table.put_item(
                Item={
                    "job_id": job_id,
                    "status": "PENDING",
                    "case_number": logical_case,
                    "root_prefix": root_prefix,
                    "zip_key": zip_key,

                    "requested_by": user_sub,

                    "created_at":
                        datetime.utcnow().isoformat(),

                    "expiry_time":
                        int(
                            (
                                datetime.now(
                                    timezone.utc
                                )
                                + timedelta(days=1)
                            ).timestamp()
                        )
                }
            )

            lambda_client.invoke(
                FunctionName=ZIP_WORKER_FN,
                InvocationType="Event",
                Payload=json.dumps(
                    {
                        "job_id": job_id,
                        "root_prefix": root_prefix,
                        "zip_key": zip_key,
                        "case_number": case_number,         
                        "children_prefix": children_prefix, 
                    }
                ),
            )

            return response(
                202,
                {
                    "job_id": job_id,
                    "status": "PENDING",
                },
            )

        # ============================================================
        # CHECK DOWNLOAD FOLDER STATUS
        # ============================================================
        if mode == "download-folder-status":

            job_id = body.get("job_id")

            if not job_id:
                return response(
                    400,
                    {"message": "job_id is required"}
                )

            item = jobs_table.get_item(
                Key={"job_id": job_id}
            ).get("Item")

            if not item:
                return response(
                    404,
                    {"message": "Job not found"}
                )

            status = item.get("status")

            if status == "READY":

                zip_key = item["zip_key"]

                
                #clean filename: remove the "-{job_id}" suffix → "TestFolder.zip"
                job_id = item["job_id"]
                filename = (
                    zip_key.split("/")[-1].replace(f"-{job_id}", "")
                )


                url = s3.generate_presigned_url(
                    "get_object",
                    Params={
                        "Bucket":
                            DEFAULT_BUCKET,

                        "Key":
                            zip_key,

                        "ResponseContentDisposition":
                            f'attachment; filename="{filename}"',
                    },
                    ExpiresIn=900,
                )

                return response(
                    200,
                    {
                        "status": "READY",
                        "url": url,
                    },
                )

            return response(
                200,
                {
                    "status": status,
                    "err": item.get("err"),
                },
            )




        if not keys or not isinstance(keys, list):
            return response(400, {"message": "key must be a list"})

        urls = []

        for raw_key in keys:
            k = normalize_key(raw_key)

            if isinstance(k, str) and k.startswith("PARENT#"):
                k = resolve_s3_key_from_evidence_index(k, user_sub)

            case_number = extract_case_number_from_key(k)
            if case_number and case_number != "temp":
                if not isUserAllowedToGetUrl(user_sub, case_number):
                    return response(403, {"message": "Access Denied"})

            bucket = choose_bucket_for_key(k)

            if mode == "download":
                filename = make_download_filename(k)
                # Sanitize filename to prevent header injection
                filename = filename.replace('"', '\\"').replace('\n', '').replace('\r', '')
                disposition = f'attachment; filename="{quote(filename)}"'
            else:
                disposition = "inline"
                
            # computed = recompute_checksum(bucket, k)
            # print('started: ', datetime.datetime())
            # print('computed: ', computed)
            # print('ended: ', datetime.datetime())

            url = s3.generate_presigned_url(
                "get_object",
                Params={
                    "Bucket": bucket,
                    "Key": k,
                    "ResponseContentDisposition": disposition,
                },
                ExpiresIn=300,
            )
            urls.append(url)

            is_temp = "/temp/" in k
            event_type = "temp_file" if is_temp else "evidence"
            event_status = "downloaded" if mode == "download" else "viewed"
            
            
            write_log(event_type, event_status, k, user_sub, email)

        return response(200, {"url": urls})

    except ClientError as e:
        return response(500, {"message": str(e)})
    except Exception as e:
        logger.error("Unhandled error: %s", safe_log(e), exc_info=True)
        return response(500, {"message": str(e)})



def recompute_checksum(bucket, key):
    start = time.perf_counter()
    hasher = hashlib.sha256()

    obj = s3.get_object(Bucket=bucket, Key=key)
    
    bytes_read = 0
    for chunk in obj["Body"].iter_chunks(chunk_size=8 * 1024 * 1024):
        hasher.update(chunk)
        bytes_read += len(chunk)
        
    duration_ms = round((time.perf_counter() - start) * 1000, 2)
    
    print('duration_ms: ', duration_ms)

    return hasher.hexdigest()