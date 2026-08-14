import boto3
import json
import os
import time
import re
from decimal import Decimal
from boto3.dynamodb.conditions import Key, Attr

dynamodb = boto3.resource("dynamodb")
SESSION_TABLE = dynamodb.Table(os.environ["SESSION_TABLE_NAME"])
EXTERNAL_SHARE_TABLE = dynamodb.Table(os.environ["EXTERNAL_SHARE_TABLE_NAME"])
EVIDENCE_TABLE = dynamodb.Table(os.environ["EVIDENCE_TABLE"])


class DecimalEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, Decimal):
            return int(obj) if obj % 1 == 0 else float(obj)
        return super().default(obj)


def build_response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Headers": "*",
            "Access-Control-Allow-Methods": "GET,OPTIONS"
        },
        "body": json.dumps(body, cls=DecimalEncoder)
    }


def extract_case_number(prefix):
    parts = prefix.strip("/").split("/")
    if re.match(r'^\d{4}-\d{7}$', parts[0]):
        return parts[0]
    return None


def query_immediate_children(case_number, path):
    path_normalized = path.rstrip("/")
    begins_with_key = f"PARENT#{path_normalized}/#"
    print(f"Querying begins_with: {begins_with_key}")

    items = []
    exclusive_start_key = None
    while True:
        kwargs = {
            "KeyConditionExpression": Key("case_number").eq(case_number) &
            Key("file_name_path").begins_with(begins_with_key),
            "FilterExpression": Attr("is_deleted").ne(True),
        }
        if exclusive_start_key:
            kwargs["ExclusiveStartKey"] = exclusive_start_key
        resp = EVIDENCE_TABLE.query(**kwargs)
        items.extend(resp.get("Items", []))
        exclusive_start_key = resp.get("LastEvaluatedKey")
        if not exclusive_start_key:
            break
    return items


def normalize_items(items, case_number):
    result = []
    for item in items:
        size = item.get("size", 0)
        if isinstance(size, Decimal):
            size = int(size)

        item_type = (item.get("type") or "FILE").upper()
        name = item.get("name", "")

        if not name or "#NODE#" in name:
            file_name_path = item.get("file_name_path", "")
            if "#NODE#" in file_name_path:
                name = file_name_path.split("#NODE#")[-1]

        result.append({
            "name": name,
            "s3_key": item.get("s3_key", ""),
            "file_name_path": item.get("file_name_path", ""),
            "case_number": case_number,
            "size": size,
            "type": item_type,
            "last_modified": item.get("last_modified", ""),
            "created_at": item.get("created_at", ""),
            "evidence_number": item.get("evidence_number", ""),
            "description": item.get("description", ""),
            "user_name": item.get("user_name", ""),
            "user_id": item.get("user_id", ""),
            "modified_by": item.get("modified_by", ""),
            "modified_by_email": item.get("modified_by_email", ""),
            "email": item.get("email", ""),
            "user_role": item.get("user_role", ""),
        })

    folders = sorted([x for x in result if x["type"] == "FOLDER"], key=lambda x: x["name"])
    files = sorted([x for x in result if x["type"] == "FILE"], key=lambda x: x["name"])
    return folders + files


def lambda_handler(event, context):
    print("EVENT:", json.dumps(event))
    try:
        method = (
            event.get("requestContext", {}).get("http", {}).get("method")
            or event.get("httpMethod", "GET")
        )
        if method == "OPTIONS":
            return build_response(200, {})

        # ── Auth ─────────────────────────────────────────────────────────────
        headers = event.get("headers") or {}
        auth_header = headers.get("authorization") or headers.get("Authorization") or ""
        if not auth_header.startswith("Bearer "):
            return build_response(401, {"message": "Unauthorized"})

        token = auth_header[7:]
        session = SESSION_TABLE.get_item(Key={"accessToken": token})
        if "Item" not in session:
            return build_response(401, {"message": "Unauthorized"})

        session_item = session["Item"]

        # ── Token expiry ──────────────────────────────────────────────────────
        if int(time.time()) > int(session_item["expiresAt"]):
            return build_response(401, {"message": "Session expired"})

        external_email = session_item["email"].strip().lower()

        # ── Authorized case number from session ───────────────────────────────
        authorized_case_number = session_item.get("case_number", "").strip()

        # ── Params ────────────────────────────────────────────────────────────
        params = event.get("queryStringParameters") or {}
        prefix = (params.get("prefix") or params.get("path") or "").strip()

        print("Prefix received:", prefix)
        if not prefix:
            return build_response(400, {"message": "prefix is required"})

        case_number = extract_case_number(prefix)
        if not case_number:
            return build_response(403, {"message": "Invalid prefix"})

        print("Case number:", case_number)

        # ── Scope check: requested case must match session's authorized case ──
        if authorized_case_number and case_number != authorized_case_number:
            print(f"Scope violation: session authorized for {authorized_case_number}, requested {case_number}")
            return build_response(403, {"message": "Access denied — prefix out of scope"})
        # ─────────────────────────────────────────────────────────────────────

        # ── Validate external share access ────────────────────────────────────
        pk = f"EMAIL#{external_email}"
        sk = f"CASE#{case_number}"
        share = EXTERNAL_SHARE_TABLE.get_item(Key={"pk": pk, "sk": sk})
        if "Item" not in share:
            return build_response(403, {"message": "Access denied"})

        share_item = share["Item"]

        # ── Share expiry check ────────────────────────────────────────────────
        expires_at = share_item.get("expires_at")
        if expires_at and int(time.time()) > int(expires_at):
            print(f"Share expired for {external_email} on case {case_number}")
            return build_response(403, {"message": "Share link has expired"})
        # ─────────────────────────────────────────────────────────────────────

        items = query_immediate_children(case_number, prefix)
        print(f"Items fetched: {len(items)}")

        result = normalize_items(items, case_number)
        return build_response(200, result)

    except Exception as e:
        import traceback
        traceback.print_exc()
        return build_response(500, {"message": "Internal server error"})
