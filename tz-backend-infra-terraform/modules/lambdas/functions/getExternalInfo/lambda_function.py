import json
import os
import boto3
import re
import time
from urllib.parse import unquote

dynamodb = boto3.resource("dynamodb")
SESSION_TABLE        = dynamodb.Table(os.environ["SESSION_TABLE_NAME"])
EXTERNAL_SHARE_TABLE = dynamodb.Table(os.environ["EXTERNAL_SHARES_TABLE"])
CASES_TABLE          = dynamodb.Table(os.environ["CASES_TABLE"])


def lambda_handler(event, context):
    print("EVENT:", json.dumps(event))
    try:
        headers     = event.get("headers") or {}
        auth_header = headers.get("authorization") or headers.get("Authorization") or ""
        if not auth_header.startswith("Bearer "):
            return response(401, {"error": "Unauthorized"})

        token   = auth_header[7:]
        session = SESSION_TABLE.get_item(Key={"accessToken": token})
        if "Item" not in session:
            return response(401, {"error": "Unauthorized"})

        session_item = session["Item"]
        if int(time.time()) > int(session_item["expiresAt"]):
            return response(401, {"error": "Session expired"})

        email = session_item["email"].strip().lower()
        print("Authenticated email:", email)

        params = event.get("queryStringParameters") or {}
        prefix = params.get("prefix")
        if not prefix:
            return response(400, {"error": "prefix is required"})

        prefix      = unquote(prefix)
        case_number = extract_case_number(prefix)
        if not case_number:
            return response(400, {"error": "Invalid prefix — could not extract case number"})

        print(f"Validating access for {email} → case {case_number}")

        share = EXTERNAL_SHARE_TABLE.get_item(
            Key={"pk": f"EMAIL#{email}", "sk": f"CASE#{case_number}"}
        )
        if "Item" not in share:
            return response(403, {"error": "Access denied"})

        share_item = share["Item"]

        # ── Share expiry check ─────────────────────────────────────────────
        expires_at = share_item.get("expires_at")
        if expires_at and int(time.time()) > int(expires_at):
            print(f"Share expired for {email} on case {case_number}")
            return response(403, {"error": "Share link has expired"})
        # ──────────────────────────────────────────────────────────────────

        owner_user_name = share_item.get("shared_by")
        if not owner_user_name:
            return response(500, {"error": "Share record missing owner"})

        case_result = CASES_TABLE.get_item(
            Key={"user_name": owner_user_name, "case_number": case_number}
        )
        if "Item" not in case_result:
            return response(404, {"error": "Case not found"})

        case_data = case_result["Item"]
        return response(200, {
            "case_number":  case_data.get("case_number"),
            "case_title":   case_data.get("case_title"),
            "case_agents":  case_data.get("case_agents"),
            "jurisdiction": case_data.get("jurisdiction"),
            "owner":        case_data.get("user_name"),
            "owner_email":  case_data.get("email"),
            "file":         prefix,
            "division":     case_data.get("division"),
            "squad":        case_data.get("squad"),
            "unit":         case_data.get("unit"),
            "source_key":   case_data.get("source_key"),
            "updated_at":   case_data.get("updated_at"),
        })

    except Exception as e:
        import traceback
        traceback.print_exc()
        return response(500, {"error": "Internal server error"})


def extract_case_number(prefix):
    match = re.search(r'(\d{4}-\d{7})', prefix)
    return match.group(1) if match else None


def response(status, body):
    return {
        "statusCode": status,
        "headers": {
            "Access-Control-Allow-Origin":  "*",
            "Access-Control-Allow-Headers": "Content-Type,Authorization",
            "Access-Control-Allow-Methods": "GET,OPTIONS",
            "Content-Type": "application/json"
        },
        "body": json.dumps(body)
    }
