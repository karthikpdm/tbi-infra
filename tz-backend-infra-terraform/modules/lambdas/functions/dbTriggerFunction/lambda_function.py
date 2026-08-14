import os
import uuid
import boto3
import logging
import re
from datetime import datetime
from decimal import Decimal
from boto3.dynamodb.conditions import Key
from boto3.dynamodb.types import TypeDeserializer

logger = logging.getLogger()
logger.setLevel(logging.INFO)

LOG_TABLE_NAME = os.environ["LOG_TABLE"]
TBI_CASE_REPOSITORIES_TABLE_NAME = os.environ["TBI_CASE_REPOSITORIES_TABLE"]
CASE_EVIDENCE_INDEX_TABLE_NAME = os.environ["CASE_EVIDENCE_INDEX_TABLE"]
RECEIVED_CASES_TABLE_NAME = os.environ["RECEIVED_CASES_TABLE"]
EXTERNAL_SHARES_TABLE_NAME = os.environ["EXTERNAL_SHARES_TABLE"]
deserializer = TypeDeserializer()
dynamodb = boto3.resource("dynamodb")
log_table = dynamodb.Table(LOG_TABLE_NAME)
case_repositories_table = dynamodb.Table(TBI_CASE_REPOSITORIES_TABLE_NAME)
SAFE_STRING_RE = re.compile(r"[^\w\s@\.\-,:/#]")

def sanitize_ddb_value(v):
    """
    Strict DynamoDB-safe value sanitizer to prevent NoSQL injection flags.
    """
    if v is None:
        return None

    if isinstance(v, str):
        # Remove control chars + unsafe symbols
        v = re.sub(r"[\x00-\x1F\x7F]", "", v)
        v = SAFE_STRING_RE.sub("_", v)
        return v[:500]  # hard limit for logs

    if isinstance(v, (int, float, Decimal)):
        return v

    if isinstance(v, list):
        return [sanitize_ddb_value(x) for x in v if x is not None]

    if isinstance(v, dict):
        return {
            sanitize_ddb_value(k): sanitize_ddb_value(val)
            for k, val in v.items()
            if val is not None
        }

    # Fallback: stringify
    return str(v)[:500]

def deserialize(item):
    if not item:
        return {}
    return {k: deserializer.deserialize(v) for k, v in item.items()}

def get_table_name(stream_arn):
    return stream_arn.split(":table/")[1].split("/")[0]

def normalize_to_list(value):
    if value is None:
        return []
    if isinstance(value, list):
        return [str(v).strip() for v in value if str(v).strip()]
    if isinstance(value, str):
        return [p.strip() for p in re.split(r"[,;/|]", value) if p.strip()]
    text = str(value).strip()
    return [text] if text else []

def get_jurisdiction_str(data):
    raw = data.get("jurisdiction") or data.get("jurisdictions")
    items = normalize_to_list(raw)
    return ", ".join(items) if items else None

def get_file_type(name, item_type=None):
    if item_type and str(item_type).upper() == "FOLDER":
        return "folder"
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
    return ext or "file"

def get_case_details(case_number, user_name):
    """Primary lookup by (user_name, case_number) partition key."""
    try:
        
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")


        resp = case_repositories_table.get_item(
            Key={"user_name": user_name, "case_number": case_number}
        )
        return resp.get("Item", {})
    except Exception as e:
        logger.error(f"Error fetching case details: {e}")
        return {}

def get_case_details_by_case_number(case_number):
    """
    Fallback GSI lookup when user_name is unknown (e.g. evidence stream events).
    Uses AccessByCasenumber GSI (PK: case_number).
    Returns the first matching item — for evidence events there is typically
    one owner per case.
    """
    try:
        resp = case_repositories_table.query(
            IndexName="AccessByCasenumber",
            KeyConditionExpression=Key("case_number").eq(case_number),
            Limit=1
        )
        items = resp.get("Items", [])
        return items[0] if items else {}
    except Exception as e:
        logger.error(f"Error querying case by case_number via GSI: {e}")
        return {}

def resolve_case_details(case_number, user_name):
    """
    Try direct get_item first; fall back to GSI query if nothing is returned.
    This handles evidence table events where user_name may be missing or wrong.
    """
    if case_number in ("temp", "", None):
        return {}
    details = get_case_details(case_number, user_name) if user_name else {}
    if not details:
        details = get_case_details_by_case_number(case_number)
    return details

def split_event(action_type):
    if not action_type:
        return None, None
    parts = action_type.lower().split("_", 1)
    event_type = parts[0]
    event_status = parts[1] if len(parts) > 1 else None
    return event_type, event_status

def determine_action(operation, table_name, new_data, old_data):
    is_temp = (
        new_data.get("case_number") == "temp"
        or old_data.get("case_number") == "temp"
    )

    if table_name == CASE_EVIDENCE_INDEX_TABLE_NAME:
        if operation == "INSERT":
            return "TEMP_FILE_UPLOADED" if is_temp else "EVIDENCE_UPLOADED"

        if operation == "MODIFY":
            if (
                old_data.get("translateStatus") != "COMPLETED"
                and new_data.get("translateStatus") == "COMPLETED"
            ):
                return "EVIDENCE_TRANSLATED"

            if (
                old_data.get("transcribeStatus") != "COMPLETED"
                and new_data.get("transcribeStatus") == "COMPLETED"
            ):
                return "EVIDENCE_TRANSCRIBED"

            if (
                not old_data.get("is_tampered", False)
                and new_data.get("is_tampered", False)
            ):
                return "TEMP_FILE_ALTERED" if is_temp else "EVIDENCE_FILE_ALTERED"

            old_deleted = old_data.get("is_deleted", False)
            new_deleted = new_data.get("is_deleted", False)
            new_restored = new_data.get("is_restored", False)
            old_restored = old_data.get("is_restored", False)

            if not old_deleted and new_deleted:
                return "TEMP_FILE_DELETED" if is_temp else "EVIDENCE_DELETED"

            if not new_deleted and new_restored and not old_restored:
                return "TEMP_FILE_RESTORED" if is_temp else "EVIDENCE_RESTORED"

            if (
                old_data.get("evidence_number") != new_data.get("evidence_number")
                or old_data.get("description") != new_data.get("description")
            ):
                return (
                    "TEMP_FILE_METADATA_UPDATED"
                    if is_temp
                    else "EVIDENCE_METADATA_UPDATED"
                )

        if operation == "REMOVE":
            return "EVIDENCE_PERMANENTLY_DELETED"

    if table_name == TBI_CASE_REPOSITORIES_TABLE_NAME:
        if operation == "INSERT":
            return "CASE_CREATED"
        if operation == "MODIFY":
            old_deleted = old_data.get("is_deleted", False)
            new_deleted = new_data.get("is_deleted", False)
            new_restored = new_data.get("is_restored", False)
            old_restored = old_data.get("is_restored", False)
            logger.info("case modify debug- old deleted = %s new_deleted=%s new_restored = %s old_restored=%s",old_deleted,new_deleted,new_restored,old_restored)
            # if old_deleted and not new_deleted and new_restored and not old_restored:
            #     return "CASE_RESTORED"
            if not old_deleted and new_deleted:
                return "CASE_DELETED"
            if old_deleted and not new_deleted:
                return "CASE_RESTORED"
            return "CASE_UPDATED"
        if operation == "REMOVE":
            return "CASE_DELETED"

    if table_name == RECEIVED_CASES_TABLE_NAME and operation == "INSERT":
        return "CASE_SHARED_INTERNAL"

    if table_name == EXTERNAL_SHARES_TABLE_NAME and operation == "INSERT":
        return "CASE_SHARED_EXTERNAL"

    return None

def build_log_item(action_type, data, table_name):
    now = datetime.utcnow()
    event_timestamp = now.strftime("%Y-%m-%d %H:%M:%S")
    event_date = now.strftime("%Y-%m-%d")

    case_number = data.get("case_number", "")
    if case_number.startswith("CASE#"):
        case_number = case_number[5:]

    
    if table_name == EXTERNAL_SHARES_TABLE_NAME:
        sk = data.get("sk", "")
        if sk.startswith("CASE#"):
            case_number = sk[5:]

    performed_by_email = None
    shared_by_email = None
    shared_to_email = None
    performed_by = None
    case_details = {}

    if table_name == RECEIVED_CASES_TABLE_NAME:
        performed_by = data.get("shared_by") or data.get("owner_user") or "system"
        performed_by_email = data.get("owner_email") or data.get("shared_by_email")
        shared_by_email = data.get("shared_by_email") or data.get("owner_email")
        shared_to_email = data.get("receiver_email")

        case_details = resolve_case_details(case_number, data.get("owner_user", ""))

    elif table_name == EXTERNAL_SHARES_TABLE_NAME:
        shared_by_uuid = data.get("shared_by")
        performed_by = shared_by_uuid or "system"

        pk = data.get("pk", "")
        if pk.startswith("EMAIL#"):
            shared_to_email = pk[6:]

        case_details = resolve_case_details(case_number, shared_by_uuid)
        sharer_email = case_details.get("email")
        performed_by_email = sharer_email
        shared_by_email = sharer_email

    elif table_name == TBI_CASE_REPOSITORIES_TABLE_NAME:

        user_name = data.get("user_name") or data.get("owner_user") or "system"
        performed_by = user_name
        performed_by_email = data.get("email") or data.get("owner_email")
        shared_by_email = performed_by_email
        shared_to_email = None
        case_details = data

    else:
        user_name = (
            data.get("owner_user")
            or data.get("user_id")
            or data.get("user_name")
            or "system"
        )
        performed_by = user_name

        case_details = resolve_case_details(case_number, user_name)

        performed_by_email = (
            data.get("email")
            or data.get("owner_email")
            or data.get("shared_by_email")
            or data.get("user_email")
            or case_details.get("email")
        )

        shared_by_email = (
            data.get("owner_email")
            or data.get("email")
            or case_details.get("email")
        )
        shared_to_email = data.get("receiver_email")

    file_name = data.get("name") or data.get("file_name")
    item_type = data.get("type")
    file_size = int(data["size"]) if isinstance(data.get("size"), Decimal) else data.get("size")

    case_size = case_details.get("size") or case_details.get("updated_size")
    if isinstance(case_size, Decimal):
        case_size = int(case_size)

    permissions = data.get("permissions")
    access_type = None
    if isinstance(permissions, dict):
        if permissions.get("write"):
            access_type = "write"
        elif permissions.get("read"):
            access_type = "read"
    elif table_name == EXTERNAL_SHARES_TABLE_NAME:
        access_type = "read"

    jurisdiction = get_jurisdiction_str(data) or get_jurisdiction_str(case_details)
    event_type, event_status = split_event(action_type)

    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
    item = {
        "case_number_pk": f"CASE#{case_number}",
        "event_timestamp_sk": f"{event_timestamp}#{action_type}",
        "event_id": str(uuid.uuid4()),
        "event_type": event_type,
        "event_status": event_status,
        "event_timestamp": event_timestamp,
        "event_datetime": event_date,
        "case_number": case_number,
        "case_title": data.get("case_title") or case_details.get("case_title"),
        "jurisdiction": jurisdiction,
        "division": data.get("division") or case_details.get("division"),
        "unit": data.get("unit") or case_details.get("unit"),
        "squad": data.get("squad") or case_details.get("squad"),
        "case_agent_names": data.get("case_agents") or case_details.get("case_agents"),
        "performed_by": performed_by,
        "performed_by_email": performed_by_email,
        "shared_by_email": shared_by_email,
        "shared_to_email": shared_to_email,
        "access_type": access_type,
        "file_name": file_name,
        "file_type": get_file_type(file_name, item_type),
        "file_size": file_size,
        "case_size": case_size,
        "evidence_number": data.get("evidence_number"),
        "description": data.get("description"),
        "table_source": table_name,
    }

    return {k: v for k, v in item.items() if v not in (None, "", {})}

def lambda_handler(event, context):
    logger.info("Received %d record(s)", len(event.get("Records", [])))

    for record in event.get("Records", []):
        try:
            operation = record["eventName"]
            table_name = get_table_name(record["eventSourceARN"])

            new_data = deserialize(record["dynamodb"].get("NewImage"))
            old_data = deserialize(record["dynamodb"].get("OldImage"))

            data = new_data or old_data

            action_type = determine_action(operation, table_name, new_data, old_data)
            if not action_type:
                continue

            log_item = build_log_item(action_type, data, table_name)
            if not log_item:
                continue
            
            safe_log_item = {
                k: sanitize_ddb_value(v)
                for k, v in log_item.items()
            }

            log_table.put_item(Item=safe_log_item)

            logger.info(
                "Logged %s / %s for case %s",
                log_item.get("event_type"),
                log_item.get("event_status"),
                log_item.get("case_number"),
            )

        except Exception as e:
            logger.error(f"Error processing record: {e}", exc_info=True)

    return {"status": "processed"}
