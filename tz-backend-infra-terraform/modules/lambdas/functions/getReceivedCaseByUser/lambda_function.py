import json
import os
import time
import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError
from decimal import Decimal

dynamodb = boto3.resource("dynamodb")
ddb_client = boto3.client("dynamodb")


RECEIVED_CASE_TABLE = os.environ.get("RECEIVED_CASE_TABLE")
CASE_TABLE_NAME = os.environ.get("CASE_TABLE")

received_table = dynamodb.Table(RECEIVED_CASE_TABLE)


def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
        },
        "body": json.dumps(body),
    }


def decimal_to_native(obj):
    """Convert DynamoDB Decimals into int/float recursively (used for resource API results)."""
    if isinstance(obj, list):
        return [decimal_to_native(i) for i in obj]
    if isinstance(obj, dict):
        return {k: decimal_to_native(v) for k, v in obj.items()}
    if isinstance(obj, Decimal):
        return int(obj) if obj % 1 == 0 else float(obj)
    return obj


def get_user_id(event):
    """
    Preferred: Cognito authorizer sub.
    Fallback: query string param 'user_id' (less secure, but supported).
    """
    params = event.get("queryStringParameters") or {}
    user_id = params.get("user_id") or params.get("userId")

    if user_id:
        return user_id

    claims = (
        event.get("requestContext", {})
        .get("authorizer", {})
        .get("jwt", {})
        .get("claims", {})
    )
    return claims.get("sub")


def chunked(lst, n):
    for i in range(0, len(lst), n):
        yield lst[i : i + n]


def batch_get_case_meta(case_keys):
    """
    Fetch 'size' and 'updated_at' from CASE_TABLE in batches (max 100 keys per BatchGetItem).

    case_keys: list[tuple[str, str]] -> (owner_user, raw_case_number)

    returns:
      dict[(owner_user, raw_case_number)] = {
        "size": int,
        "updated_at": str | None  # EXACTLY as stored in DynamoDB:
                                  #   - if S: the exact string
                                  #   - if N: the numeric string (e.g., "1710245234123")
      }
    """
    if not case_keys:
        return {}

    meta = {}
    unique = list({(ou, cn) for ou, cn in case_keys})  # de-dupe

    for chunk in chunked(unique, 100):
        request_items = {
            CASE_TABLE_NAME: {
                "Keys": [
                    {
                        "user_name": {"S": owner_user},
                        "case_number": {"S": case_number},
                    }
                    for owner_user, case_number in chunk
                ],
                # Fetch only what we need
                "ProjectionExpression": "user_name, case_number, #sz, #ua, #del",
                "ExpressionAttributeNames": {
                    "#sz": "size",
                    "#ua": "updated_at",
                    "#del": "is_deleted",
                },
            }
        }

        # Retry unprocessed keys with exponential backoff
        for attempt in range(5):
            resp = ddb_client.batch_get_item(RequestItems=request_items)

            rows = resp.get("Responses", {}).get(CASE_TABLE_NAME, [])
            for r in rows:
                owner = r["user_name"]["S"]
                case_no = r["case_number"]["S"]
                
                is_deleted_val = False
                if "is_deleted" in r:
                    d = r["is_deleted"]
                    if "BOOL" in d:
                        is_deleted_val = d["BOOL"]
                    elif "N" in d:
                        is_deleted_val = bool(int(d["N"]))


                # size -> convert to integer
                size_val = 0
                if "size" in r and "N" in r["size"]:
                    try:
                        size_val = int(Decimal(r["size"]["N"]))
                    except Exception:
                        size_val = 0

                # updated_at -> return EXACTLY as stored (S or N string)
                updated_at_val = None
                if "updated_at" in r:
                    ua = r["updated_at"]
                    if "S" in ua:
                        updated_at_val = ua["S"]          # exact string from DB
                    elif "N" in ua:
                        updated_at_val = ua["N"]          # numeric string from DB

                meta[(owner, case_no)] = {
                    "size": size_val,
                    "updated_at": updated_at_val,
                    "is_deleted": is_deleted_val,
                }

            unprocessed = resp.get("UnprocessedKeys", {})
            if not unprocessed:
                break

            request_items = unprocessed
            time.sleep(0.1 * (2 ** attempt))

    return meta


def lambda_handler(event, context):
    try:
        print("event:", json.dumps(event))

        user_id = get_user_id(event)
        if not user_id:
            return response(400, {"message": "Missing user_id (or Cognito sub)"})

        # 1) Query ReceivedCases for this receiver
        #    (Consider adding pagination if you expect many items.)
        result = received_table.query(
            KeyConditionExpression=Key("receiver_user_id").eq(f"RECEIVER#{user_id}")
        )

        items = result.get("Items", [])
        items = decimal_to_native(items)

        # 2) Build CASE_TABLE keys to fetch sizes and updated_at (owner_user + raw case_number)
        keys = []
        for it in items:
            owner_user = it.get("owner_user")
            raw_case = it.get("case_number")

            if owner_user and raw_case:
                keys.append((owner_user, raw_case))

        # 3) Batch-get metadata (size, updated_at) from TbiCaseRepositories
        meta_map = batch_get_case_meta(keys)

        filtered_items = []
        # 4) Attach meta to each received case item
        for it in items:
            owner_user = it.get("owner_user")
            raw_case = it.get("case_number")


            meta = meta_map.get((owner_user, raw_case), {})
            
            if not meta:
                continue

            if meta.get("is_deleted") is True:
                continue

            it["size"] = meta.get("size", 0)
            it["updated_at"] = meta.get("updated_at")  # EXACTLY as stored in DB (S or N string)
            filtered_items.append(it)
        items = filtered_items
        return response(
            200,
            {
                "userId": user_id,
                "count": len(items),
                "cases": items,
            },
        )

    except ClientError as e:
        print("ClientError:", e)
        return response(500, {"message": "DynamoDB error", "details": str(e)})

    except Exception as e:
        print("Exception:", e)
        return response(500, {"message": "Internal error", "details": str(e)})