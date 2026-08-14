import json
import os
import html  # FIX (CWE-79): html.escape() for all user-input values reflected in responses
import boto3
from utils import resolve_access
from boto3.dynamodb.conditions import Key
from datetime import datetime, timezone
import logging
import re

logger = logging.getLogger()
logger.setLevel(logging.INFO)

BUCKET = os.environ["BUCKET"]
CASE_TABLE = os.environ["CASE_TABLE"]
RECEIVED_CASE_TABLE = os.environ["RECEIVED_CASE_TABLE"]
EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"]

dynamodb = boto3.resource("dynamodb")
evidence_table = dynamodb.Table(EVIDENCE_TABLE)

SYSTEM_FOLDERS = {"transcribe", "translate"}

SAFE_KEY_PATTERN = re.compile(r"^[A-Za-z0-9_.@\-:/ ]+$")



def validate_dynamo_string(value: str, field: str, max_len: int = 255) -> str:
    if not isinstance(value, str):
        raise ValueError(f"{field} must be a string")
    value = value.strip()
    if not value:
        raise ValueError(f"{field} cannot be empty")
    if len(value) > max_len:
        raise ValueError(f"{field} exceeds max length")
    if not SAFE_KEY_PATTERN.fullmatch(value):
        raise ValueError(f"{field} contains invalid characters")
    return value


def sanitize_display_string(value: str, field: str, max_len: int = 255) -> str:
    if not isinstance(value, str):
        raise ValueError(f"{field} must be a string")
    value = value.strip()
    if len(value) > max_len:
        raise ValueError(f"{field} too long")
    # FIX (CWE-79): escape HTML special chars in display strings before
    # they are reflected in any response body — prevents XSS
    return html.escape(value)


def is_system_folder(name: str) -> bool:
    return name.strip().lower() in SYSTEM_FOLDERS


def resolve_system_folder_name(folder_name: str, parent_path: str, case_number: str) -> str:
    case_number = validate_dynamo_string(case_number, "case_number")
    response = evidence_table.query(
        KeyConditionExpression=
            Key("case_number").eq(case_number) &
            Key("file_name_path").begins_with(
                f"PARENT#{parent_path}#NODE#"
            )
    )
    items = response.get("Items", [])

    base = folder_name.strip()
    expected_prefix = f"PARENT#{parent_path}#NODE#"

    existing = set()
    for item in items:
        fnp = item.get("file_name_path", "")
        name = item.get("name", "")
        if fnp.startswith(expected_prefix) and name.lower().startswith(base.lower()):
            existing.add(name)

    counter = 1
    while True:
        candidate = f"{base}_{counter}"
        if candidate not in existing:
            return html.escape(candidate)
        counter += 1


def resolve_unique_folder_name(folder_name: str, parent_path: str, case_number: str) -> str:
    case_number = validate_dynamo_string(case_number, "case_number")
    response = evidence_table.query(
        KeyConditionExpression=
            Key("case_number").eq(case_number) &
            Key("file_name_path").begins_with(
                f"PARENT#{parent_path}#NODE#"
            )
    )

    existing = {item["name"] for item in response.get("Items", [])}

    if folder_name not in existing:
        return html.escape(folder_name)

    counter = 1
    while f"{folder_name}_{counter}" in existing:
        counter += 1
    return html.escape(f"{folder_name}_{counter}")


def lambda_handler(event, context):
    # FIX (CWE-200): replaced print(json.dumps(event)) — avoid logging full
    # event which may contain JWT claims, tokens, or PII
    logger.info("createFolder invoked")
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
        user_id = claims["sub"]

        body = json.loads(event.get("body", "{}"))

        parent_path = validate_dynamo_string(
            body.get("parent_path", ""),
            "parent_path",
            max_len=1024
        )

        if "/Transcribe/" in parent_path:
            return {
                "statusCode": 400,
                "body": json.dumps({
                    "message": "Folder creation not allowed in the Transcribe folder. This folder is system-generated."
                })
            }

        if "/Translate/" in parent_path:
            return {
                "statusCode": 400,
                "body": json.dumps({
                    "message": "Folder creation not allowed in the Translate folder. This folder is system-generated."
                })
            }

        case_number = validate_dynamo_string(
            parent_path.split("/")[0],
            "case_number"
        )

        access = resolve_access(claims, user_id, case_number)
        if access["statusCode"] != 200:
            # FIX (CWE-79): never reflect access["message"] directly — it may
            # contain role names or case_number derived from user input.
            # Return a static safe message instead.
            return {
                "statusCode": access["statusCode"],
                "body": json.dumps({"message": "Access denied or bad request"}),
            }
        owner_user_id = access.get("owner_user_id")

        # Temp evidence is partitioned per-user ("temp_{user_id}") everywhere
        # else (uploads, listing, restore) — the literal "temp" is only used
        # for the access check above. Without this, folders created under
        # Temp were written to the wrong partition and never showed up.
        if case_number == "temp":
            case_number = f"temp_{user_id}"

        folder_name = validate_dynamo_string(
            body.get("folder_name", ""),
            "folder_name"
        )

        user_role = access.get("role", "")
        user_name = sanitize_display_string(body.get("user_name", ""), "user_name")
        email = sanitize_display_string(body.get("email", ""), "email")

        if is_system_folder(folder_name):
            resolved_name = resolve_system_folder_name(folder_name, parent_path, case_number)
        else:
            resolved_name = resolve_unique_folder_name(folder_name, parent_path, case_number)

        create_folder_entry(
            case_number=case_number,
            parent_path=parent_path,
            folder_name=resolved_name,
            email=email,
            user_name=user_name,
            user_id=user_id,
            user_role=user_role,
            owner_user_id=owner_user_id
        )

        return {
            "statusCode": 200,
            "body": json.dumps({
                "message": "Folder created",
                # FIX (CWE-79): resolved_name is already validated through
                # validate_dynamo_string (SAFE_KEY_PATTERN) so it's safe to
                # reflect — but escape defensively as an extra layer
                "resolvedName": html.escape(resolved_name),
            }),
        }

    except ValueError as ve:
        # Return static message — never echo ve (contains field names/values)
        logger.warning("Validation error in createFolder: %s", ve)
        return {
            "statusCode": 400,
            "body": json.dumps({"message": "Invalid input"}),
        }
    except Exception as e:
        logger.exception("Unexpected error in createFolder: %s", e)
        return {
            "statusCode": 500,
            "body": json.dumps({"message": "Something went wrong"}),
        }


def create_folder_entry(
    case_number,
    parent_path,
    folder_name,
    email,
    user_name,
    user_id,
    user_role,
    owner_user_id
):
    # Re-validate at persistence layer — defence in depth
    case_number = validate_dynamo_string(case_number, "case_number")
    parent_path = validate_dynamo_string(parent_path, "parent_path", 1024)
    folder_name = validate_dynamo_string(folder_name, "folder_name")

    now = datetime.now(timezone.utc).isoformat()
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
    evidence_table.put_item(
        Item={
            "case_number": case_number,
            "file_name_path": f"PARENT#{parent_path}#NODE#{folder_name}",
            "name": folder_name,
            "type": "FOLDER",
            "is_deleted": False,
            "email": email,
            "user_role": user_role,
            "user_name": user_name,
            "user_id": user_id,
            "created_at": now,
            "last_modified": now,
            "modified_by": user_name,
            "modified_by_email": email,
            "modified_by_role": user_role,
            "owner_user": owner_user_id
        }
    )
