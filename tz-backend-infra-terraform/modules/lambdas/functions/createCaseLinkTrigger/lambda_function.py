import json
import os
import boto3
import io
import zipfile
import time
import uuid
import re
import logging
from datetime import datetime
from decimal import Decimal
from botocore.config import Config
from boto3.dynamodb.conditions import Key, Attr

logger = logging.getLogger()
logger.setLevel(logging.INFO)

s3 = boto3.client("s3", config=Config(signature_version="s3v4"))
dynamodb = boto3.resource("dynamodb")

SESSION_TABLE = dynamodb.Table(os.environ["SESSION_TABLE_NAME"])
EXTERNAL_SHARE_TABLE = dynamodb.Table(os.environ["EXTERNAL_SHARE_TABLE_NAME"])
EVIDENCE_TABLE = dynamodb.Table(os.environ["EVIDENCE_TABLE"])
BUCKET = os.environ["BUCKET"]
LOG_TABLE_NAME = os.environ.get("LOG_TABLE")
TBI_CASE_REPOSITORIES_TABLE_NAME = os.environ.get("TBI_CASE_REPOSITORIES_TABLE")

log_table = dynamodb.Table(LOG_TABLE_NAME) if LOG_TABLE_NAME else None
case_repo_table = dynamodb.Table(TBI_CASE_REPOSITORIES_TABLE_NAME) if TBI_CASE_REPOSITORIES_TABLE_NAME else None


def cors_headers():
    return {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "Content-Type,Authorization",
        "Access-Control-Allow-Methods": "POST,OPTIONS"
    }


def unauthorized():
    return {"statusCode": 401, "headers": cors_headers(), "body": json.dumps({"message": "Unauthorized"})}


def forbidden():
    return {"statusCode": 403, "headers": cors_headers(), "body": json.dumps({"message": "Access denied"})}


def extract_case_number(key: str):
    parts = key.strip("/").split("/")
    if parts[0] == "private" and len(parts) >= 3:
        return parts[2]
    if re.match(r"^\d{4}-\d{7}$", parts[0]):
        return parts[0]
    return None


# ─────────────────────────────────────────────────────────────────────────────
# HELPER: validate external session — returns (session_item, error_response)
# Checks token exists, not expired, and resolves authorized case number
# ─────────────────────────────────────────────────────────────────────────────
def validate_external_session(token: str):
    if not isinstance(token, str):
        raise ValueError(f"case_number must be a string")
    session = SESSION_TABLE.get_item(Key={"accessToken": token})
    if "Item" not in session:
        return None, unauthorized()

    session_item = session["Item"]

    if int(time.time()) > int(session_item["expiresAt"]):
        return None, {"statusCode": 403, "headers": cors_headers(), "body": json.dumps({"message": "Session expired"})}

    return session_item, None


# ─────────────────────────────────────────────────────────────────────────────
# HELPER: check requested key/prefix is within session's authorized case
# ─────────────────────────────────────────────────────────────────────────────
def check_scope(session_item: dict, key: str) -> bool:
    authorized_case = session_item.get("case_number", "").strip()
    if not authorized_case:
        # Fallback: no case_number in session (old sessions before fix)
        # Re-validate via share table
        return True

    requested_case = extract_case_number(key)
    if not requested_case:
        return False

    if requested_case != authorized_case:
        logger.warning(f"Scope violation: session authorized for {authorized_case}, requested {requested_case}")
        return False

    return True


def check_external_access(external_email: str, key: str) -> bool:
    case_number = extract_case_number(key)
    if not case_number:
        return False

    pk = f"EMAIL#{external_email.strip().lower()}"
    sk = f"CASE#{case_number}"
    if not isinstance(sk, str):
        raise ValueError(f"case_number must be a string")
    share = EXTERNAL_SHARE_TABLE.get_item(Key={"pk": pk, "sk": sk})

    if "Item" not in share:
        return False

    expires_at = share["Item"].get("expires_at")
    if expires_at and int(time.time()) > int(expires_at):
        return False

    return True


def get_case_owner_from_share(external_email: str, case_number: str):
    try:
        pk = f"EMAIL#{external_email.strip().lower()}"
        sk = f"CASE#{case_number}"
        if not isinstance(sk, str):
            raise ValueError(f"case_number must be a string")
        share = EXTERNAL_SHARE_TABLE.get_item(Key={"pk": pk, "sk": sk})
        return share.get("Item", {}).get("shared_by")
    except Exception as e:
        logger.error(f"Error fetching case owner from share record: {e}")
        return None


def get_all_s3_keys_for_case(case_number: str):
    s3_keys = []
    exclusive_start_key = None

    while True:
        kwargs = {
            "KeyConditionExpression":
                Key("case_number").eq(case_number)
                & Key("file_name_path").begins_with(f"PARENT#{case_number}/"),
            "FilterExpression":
                Attr("type").eq("FILE") & Attr("is_deleted").ne(True),
        }
        if exclusive_start_key:
            kwargs["ExclusiveStartKey"] = exclusive_start_key

        resp = EVIDENCE_TABLE.query(**kwargs)
        for item in resp.get("Items", []):
            s3_key = item.get("s3_key")
            if s3_key:
                s3_keys.append((s3_key, item.get("name", s3_key.split("/")[-1])))

        exclusive_start_key = resp.get("LastEvaluatedKey")
        if not exclusive_start_key:
            break

    return s3_keys


def zip_from_s3_keys(bucket, s3_key_name_pairs):
    with io.BytesIO() as zip_buffer:
        with zipfile.ZipFile(zip_buffer, "w", zipfile.ZIP_DEFLATED) as zipf:
            for s3_key, filename in s3_key_name_pairs:
                data = s3.get_object(Bucket=bucket, Key=s3_key)["Body"].read()
                zipf.writestr(filename, data)
        zip_buffer.seek(0)
        return zip_buffer.getvalue()



def zip_specific_files(bucket, object_keys):
    zip_buffer = io.BytesIO()
    with zipfile.ZipFile(zip_buffer, "w", zipfile.ZIP_DEFLATED) as zipf:
        for key in object_keys:
            data = s3.get_object(Bucket=bucket, Key=key)["Body"].read()
            zipf.writestr(key.split("/")[-1], data)
    zip_buffer.seek(0)
    return zip_buffer


def generate_presigned_url(bucket, key, expires_in=120):
    params = {"Bucket": bucket, "Key": key}
    
    if key.lower().endswith(".pdf"):
            filename = os.path.basename(key)
            params.update({
                "ResponseContentType": "application/pdf",
                "ResponseContentDisposition": f'inline; filename="{filename}"'
            })

    url = s3.generate_presigned_url(
        "get_object",
        Params=params,
        ExpiresIn=expires_in,
        HttpMethod = "GET"
    )
    return url, int(time.time())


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


def get_case_details(case_number, user_id):
    if not case_repo_table:
        return {}
    try:
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")
        resp = case_repo_table.get_item(Key={"user_name": user_id, "case_number": case_number})
        return resp.get("Item", {})
    except Exception:
        return {}


def get_file_size_from_evidence(case_number: str, s3_key: str):
    try:
        resp = EVIDENCE_TABLE.query(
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
        logger.error(f"Error fetching file size from evidence table: {e}")
    return None


def write_log(event_type, event_status, object_key, user_id, email=None, auth_source="cognito", file_size=None):
    if not log_table:
        return

    now = datetime.utcnow()
    case_number = extract_case_number(object_key)
    file_name = object_key.split("/")[-1]
    if not case_number:
        return

    if auth_source == "external" and email and case_number != "temp":
        owner_user_id = get_case_owner_from_share(email, case_number)
    else:
        owner_user_id = user_id

    case_details = get_case_details(case_number, owner_user_id) if case_number != "temp" else {}

    case_size = case_details.get("size") or case_details.get("updated_size")
    if isinstance(case_size, Decimal):
        case_size = int(case_size)

    if file_size is None and case_number != "temp":
        file_size = get_file_size_from_evidence(case_number, object_key)

    raw_jurisdiction = case_details.get("jurisdiction") or case_details.get("jurisdictions")
    if isinstance(raw_jurisdiction, list):
        raw_jurisdiction = raw_jurisdiction[0] if raw_jurisdiction else None

    if auth_source == "external" and email and case_number != "temp":
        shared_by = case_details.get("email") or email
    else:
        shared_by = email

    item = {
        "case_number_pk": f"CASE#{case_number}",
        "event_timestamp_sk": f"{now.strftime('%Y-%m-%d %H:%M:%S')}#{event_type.lower()}_{event_status.lower()}",
        "event_id": str(uuid.uuid4()),
        "event_type": event_type.lower(),
        "event_status": event_status.lower(),
        "event_timestamp": now.strftime("%Y-%m-%d %H:%M:%S"),
        "event_datetime": now.strftime("%Y-%m-%d"),
        "case_number": case_number,
        "case_title": case_details.get("case_title"),
        "jurisdiction": raw_jurisdiction,
        "division": case_details.get("division"),
        "unit": case_details.get("unit"),
        "squad": case_details.get("squad"),
        "case_agent_names": case_details.get("case_agents"),
        "performed_by": user_id,
        "performed_by_email": email,
        "shared_by_email": shared_by,
        "file_name": file_name,
        "file_type": get_file_type(file_name),
        "file_size": file_size,
        "case_size": case_size,
        "auth_source": auth_source,
    }

    log_table.put_item(Item={k: v for k, v in item.items() if v not in (None, "", {})})


def lambda_handler(event, context):
    claims = event.get("requestContext", {}).get("authorizer", {}).get("jwt", {}).get("claims", {})
    user_id = claims.get("sub")
    auth_source = "cognito" if user_id else None
    external_email = None
    session_item = None

    if not user_id:
        headers = event.get("headers") or {}
        auth_header = headers.get("Authorization") or headers.get("authorization") or ""
        if auth_header.startswith("Bearer "):
            token = auth_header[7:]

            # ── Validate session ──────────────────────────────────────────
            session_item, err = validate_external_session(token)
            if err:
                return err
            # ─────────────────────────────────────────────────────────────

            external_email = session_item["email"].lower()
            user_id = f"external_{external_email}"
            auth_source = "external"

    if not user_id:
        return unauthorized()

    body = json.loads(event.get("body", "{}"))
    object_key = body.get("objectKey")
    object_keys = body.get("objectKeys")
    folder_prefix = body.get("folderPrefix")
    mode = body.get("mode")
    expires_in = 120

    # ── sign-single ───────────────────────────────────────────────────────────
    if mode == "sign-single" and object_key:
        if auth_source == "external":
            # Scope check: key must belong to session's authorized case
            if not check_scope(session_item, object_key):
                return forbidden()
            # Share table check: email still authorized, not expired
            if not check_external_access(external_email, object_key):
                return forbidden()

        url, ts = generate_presigned_url(BUCKET, object_key, expires_in)
        return {
            "statusCode": 200,
            "headers": cors_headers(),
            "body": json.dumps({"url": url, "expiresIn": expires_in, "generatedAt": ts})
        }

    # ── objectKeys (selected files zip) ──────────────────────────────────────
    if object_keys or (object_key and not mode):
        keys = object_keys or [object_key]

        if auth_source == "external":
            for k in keys:
                # Scope check first
                if not check_scope(session_item, k):
                    return forbidden()
                # Then share table check
                if not check_external_access(external_email, k):
                    return forbidden()

        zip_buffer = zip_specific_files(BUCKET, keys)
        case_number = extract_case_number(keys[0])
        zip_key = f"temp-zips/{user_id}/{case_number}_selected_files.zip"
        s3.put_object(Bucket=BUCKET, Key=zip_key, Body=zip_buffer, ContentType="application/zip")

        for k in keys:
            cn = extract_case_number(k)
            file_size = get_file_size_from_evidence(cn, k) if cn else None
            write_log("EVIDENCE", "DOWNLOADED", k, user_id, external_email, auth_source, file_size=file_size)

        url, ts = generate_presigned_url(BUCKET, zip_key, expires_in)
        return {
            "statusCode": 200,
            "headers": cors_headers(),
            "body": json.dumps({"url": url, "expiresIn": expires_in, "generatedAt": ts})
        }

    # ── folderPrefix (full case zip) ──────────────────────────────────────────
    if folder_prefix:
        case_number = extract_case_number(folder_prefix)
        if not case_number:
            return {"statusCode": 400, "headers": cors_headers(), "body": json.dumps({"message": "Invalid folderPrefix"})}

        if auth_source == "external":
            # Scope check: folder must belong to session's authorized case
            if not check_scope(session_item, folder_prefix):
                return forbidden()
            # Share table check
            if not check_external_access(external_email, folder_prefix):
                return forbidden()

        pairs = get_all_s3_keys_for_case(case_number)
        if not pairs:
            return {"statusCode": 404, "headers": cors_headers(), "body": json.dumps({"message": "No files found"})}

        zip_buffer = zip_from_s3_keys(BUCKET, pairs)
        zip_key = f"temp-zips/{user_id}/{case_number}.zip"
        s3.put_object(Bucket=BUCKET, Key=zip_key, Body=zip_buffer, ContentType="application/zip")

        write_log("EVIDENCE", "DOWNLOADED", folder_prefix, user_id, external_email, auth_source)

        url, ts = generate_presigned_url(BUCKET, zip_key, expires_in)
        return {
            "statusCode": 200,
            "headers": cors_headers(),
            "body": json.dumps({"url": url, "expiresIn": expires_in, "generatedAt": ts})
        }

    return {"statusCode": 400, "headers": cors_headers(), "body": json.dumps({"message": "Invalid request"})}
