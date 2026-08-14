import json
import boto3
import os
from decimal import Decimal
from boto3.dynamodb.conditions import Key, Attr
import re
from datetime import datetime, timezone, timedelta
from botocore.exceptions import ClientError
import logging


logger = logging.getLogger()
logger.setLevel(logging.INFO)

dynamodb_client = boto3.client("dynamodb")
dynamodb = boto3.resource("dynamodb")
ssm_client = boto3.client("ssm", region_name=os.environ.get("AWS_REGION", "us-east-1"))

ADMIN_ROLE_NAME = os.environ['ADMIN_ROLE_NAME']
AGENT_ROLE_NAME = os.environ['AGENT_ROLE_NAME']
CASE_TABLE = os.environ["CASE_TABLE"]
RECEIVED_CASE_TABLE = os.environ["RECEIVED_CASE_TABLE"]
CASE_REGISTRY_TABLE = os.environ["CASE_REGISTRY_TABLE"]
EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"]
SSM_PREFIX = os.environ.get("SSM_PREFIX", "/dems")

table = dynamodb.Table(CASE_TABLE)
received_table = dynamodb.Table(RECEIVED_CASE_TABLE)
case_registry_table = dynamodb.Table(CASE_REGISTRY_TABLE)
evidence_table = dynamodb.Table(EVIDENCE_TABLE)
s3 = boto3.client("s3")
BUCKET = os.environ["BUCKET"]
ROLE_PRIORITY = [ADMIN_ROLE_NAME, AGENT_ROLE_NAME]
UNAUTHORIZED_ROLE_NAME = os.environ['UNAUTHORIZED_ROLE_NAME']

GSI_NAME = "gsi1"
_ssm_cache = {}


class DecimalEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, Decimal):
            if obj % 1 == 0:
                return int(obj)
            return float(obj)
        return super().default(obj)


def build_response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body, cls=DecimalEncoder),
    }


# =============================================================================
# SSM helpers — cached per container lifetime
# =============================================================================

def ssm_get_json(param_name):
    if param_name in _ssm_cache:
        return _ssm_cache[param_name]
    try:
        result = ssm_client.get_parameter(Name=param_name, WithDecryption=False)
        parsed = json.loads(result["Parameter"]["Value"])
        _ssm_cache[param_name] = parsed
        return parsed
    except ssm_client.exceptions.ParameterNotFound:
        logger.warning("SSM parameter not found: %s", param_name)
        return None
    except Exception as e:
        logger.error("SSM fetch error for %s: %s", param_name, e)
        return None


def get_org_structure():
    if "_org_structure_" in _ssm_cache:
        return _ssm_cache["_org_structure_"]

    divisions = ssm_get_json(f"{SSM_PREFIX}/org/divisions")
    if not divisions:
        return None

    org = {}
    for division in divisions:
        safe_div = division.replace(" ", "").replace("/", "").lower()
        units_list = ssm_get_json(f"{SSM_PREFIX}/org/division/{safe_div}/units") or []

        org[division] = {"units": {}}
        for unit in units_list:
            safe_unit = unit.replace(" ", "").replace("/", "").lower()
            squads = ssm_get_json(f"{SSM_PREFIX}/org/unit/{safe_unit}/squads") or []
            org[division]["units"][unit] = {"squads": squads}

    _ssm_cache["_org_structure_"] = org
    return org


def get_file_categories():
    return ssm_get_json(f"{SSM_PREFIX}/evidence/file_categories") or []

def get_jurisdictions():
    return ssm_get_json(f"{SSM_PREFIX}/org/jurisdictions") or []

# =============================================================================
# SECURITY: Input Validation Functions
# =============================================================================

def validate_id(value, field_name):
    """Validate an ID field (user_name, case_number, etc).

    Ensures the value is a string with safe characters to prevent NoSQL injection.
    Raises ValueError if validation fails.
    """
    if not isinstance(value, str):
        raise ValueError(f"{field_name} must be a string")

    value = value.strip()
    if not value:
        raise ValueError(f"{field_name} cannot be empty")

    # Allow alphanumeric, underscore, hyphen, period (common in IDs)
    # This whitelist approach prevents injection of malicious operators
    if not all(c.isalnum() or c in '_-.' for c in value):
        raise ValueError(f"Invalid characters in {field_name}")

    if len(value) > 100:
        raise ValueError(f"{field_name} exceeds maximum length")

    return value


def validate_timestamp(value, field_name):
    """Validate a timestamp field (ISO 8601 string).

    Ensures the value is a valid ISO timestamp string.
    Raises ValueError if validation fails.
    """
    if not isinstance(value, str):
        raise ValueError(f"{field_name} must be a string")

    value = value.strip()
    if not value:
        raise ValueError(f"{field_name} cannot be empty")

    # Basic ISO 8601 validation (YYYY-MM-DDTHH:MM:SS)
    import re
    iso_pattern = r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}'
    if not re.match(iso_pattern, value):
        raise ValueError(f"{field_name} is not a valid ISO 8601 timestamp")

    if len(value) > 50:
        raise ValueError(f"{field_name} exceeds maximum length")

    return value

# =============================================================================
# Org validation
# =============================================================================

def validate_org_fields(division, unit, squad):
    org = get_org_structure()
    if not org:
        return "Org configuration unavailable, please try again"

    if division not in org:
        return f"Invalid division: {division}"

    units_obj = org[division].get("units", {})
    division_has_units = bool(units_obj)

    if not division_has_units:
        if unit:
            return f"Unit is not applicable for division '{division}'"
        if squad:
            return f"Squad is not applicable for division '{division}'"
        return None

    if not unit:
        return f"Unit is required for division '{division}'"

    if unit not in units_obj:
        return f"Invalid unit '{unit}' for division '{division}'"

    squads = units_obj[unit].get("squads", [])

    if squads and not squad:
        return f"Squad is required for unit '{unit}'"

    if squad and squads and squad not in squads:
        return f"Invalid squad '{squad}' for unit '{unit}'"

    if squad and not squads:
        return f"Unit '{unit}' does not have squads"

    return None


# =============================================================================
# Router
# =============================================================================

def lambda_handler(event, context):
    logger.info("event=%s", json.dumps(event))
    http_method = event.get("requestContext", {}).get("http", {}).get("method")
    raw_path = event.get("rawPath", "")

    try:
        if http_method == "PUT" and raw_path.endswith("/cases"):
            return put_item(event)

        elif http_method == "DELETE" and raw_path.endswith("/cases"):
            return delete_item(event)

        elif http_method == "GET" and raw_path.endswith("/cases"):
            return get_item(event)

        elif http_method == "PATCH" and raw_path.endswith("/cases/metadata"):
            return update_case_metadata(event)

        elif http_method == "PATCH" and raw_path.endswith("/cases/soft-delete"):
            return soft_delete_cases(event)

        elif http_method == "GET" and raw_path.endswith("/cases/recycle-bin"):
            return get_deleted_cases(event)

        elif http_method == "PATCH" and raw_path.endswith("/cases/restore"):
            return restore_cases(event)

        elif http_method == "GET" and raw_path.endswith("/metrics/org"):
            return get_org_metrics(event)

        elif http_method == "GET" and raw_path.endswith("/config"):
            return get_config(event)

        else:
            return build_response(405, {"message": "Method Not Allowed"})

    except Exception as e:
        logger.error("Unhandled error: %s", e)
        return build_response(500, {"error": str(e)})


# =============================================================================
# GET /cases
# ✅ UPDATED — filters out soft-deleted cases
# =============================================================================

def get_item(event):
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    except KeyError:
        logger.error("JWT claims missing in request context")
        return build_response(401, {"message": "Unauthorized"})

    user_name = claims["sub"]
    user_role = resolve_role_from_claims(claims)

    logger.info(f"user_role: {user_role}")

    if user_role == ADMIN_ROLE_NAME:
        agent_id = event.get("queryStringParameters", {}).get("user_id")
        if agent_id:
            logger.info(f"Admin {user_name} querying data for user {agent_id}")
            user_name = agent_id

    logger.info(f"Final user_name used for query: {user_name}")

    # ✅ Exclude soft-deleted cases from main view
    result = table.query(
        KeyConditionExpression=Key("user_name").eq(user_name),
        FilterExpression=Attr("is_deleted").ne(True)
    )

    logger.info(f"Fetched {len(result['Items'])} cases for user {user_name}")
    return build_response(200, result.get("Items", []))


# =============================================================================
# PUT /cases
# =============================================================================

def put_item(event):
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    except KeyError:
        logger.error("JWT claims missing in request context")
        return build_response(401, {"message": "Unauthorized"})

    try:
        body = json.loads(event.get("body", "{}"))
    except json.JSONDecodeError:
        return build_response(400, {"message": "Invalid JSON body"})

    logger.info(f'body: {body}')

    case_number = body.get("case_number", "")
    CASE_NUMBER_REGEX = r"^\d{4}-\d{7}$"

    if not re.match(CASE_NUMBER_REGEX, case_number):
        return build_response(
            400,
            {"message": "case_number must be in format yyyy-xxxxxxx (e.g., 2025-0001234)"}
        )

    user_id = claims["sub"]
    name = resolve_display_name_from_claims(claims)
    role = resolve_role_from_claims(claims)

    jurisdiction = body.get("jurisdiction", [])
    if isinstance(jurisdiction, str):
        try:
            jurisdiction = json.loads(jurisdiction)
        except Exception:
            jurisdiction = []

    if not isinstance(jurisdiction, list) or len(jurisdiction) == 0:
        return build_response(400, {"message": "jurisdiction must be a non-empty list"})

    required_fields = [
        "user_name", "email", "case_number", "case_title",
        "jurisdiction", "case_agents", "source_key", "division",
    ]

    for field in required_fields:
        if not body.get(field) and body.get(field) != 0:
            return build_response(400, {"message": f"Missing field: {field}"})

    division = (body.get("division") or "").strip()
    unit = (body.get("unit") or "").strip()
    squad = (body.get("squad") or "").strip()

    org_error = validate_org_fields(division, unit, squad)
    if org_error:
        return build_response(400, {"message": org_error})

    now = datetime.now(timezone.utc).isoformat()

    owner_id = ''
    if role == ADMIN_ROLE_NAME:
        owner_id = body.get('owner_id', '')

    if owner_id:
        user_id = owner_id

    logger.info(f'role: {role}')

    case_item = {
        "user_name": {"S": user_id},
        "case_number": {"S": body["case_number"]},
        "email": {"S": body["email"]},
        "case_title": {"S": body["case_title"]},
        "jurisdiction": {"L": [{"S": x} for x in jurisdiction]},
        "case_agents": {"S": body["case_agents"]},
        "source_key": {"S": body["source_key"]},
        "division": {"S": division},
        "unit": {"S": unit},
        "updated_at": {"S": now},
        "created_at": {"S": now},
        "created_by": {"S": name},
        "created_by_role": {"S": role}
    }

    if squad:
        case_item["squad"] = {"S": squad}

    try:
        dynamodb_client.transact_write_items(
            TransactItems=[
                {
                    "Put": {
                        "TableName": CASE_REGISTRY_TABLE,
                        "Item": {"case_number": {"S": body["case_number"]}},
                        "ConditionExpression": "attribute_not_exists(case_number)",
                    }
                },
                {
                    "Put": {
                        "TableName": CASE_TABLE,
                        "Item": case_item,
                    }
                },
            ]
        )

        return build_response(200, {
            "message": "Case created successfully",
            "case_number": body["case_number"],
        })

    except ClientError as e:
        if e.response["Error"]["Code"] == "TransactionCanceledException":
            reasons = e.response.get("CancellationReasons", [])
            if reasons and reasons[0].get("Code") == "ConditionalCheckFailed":
                return build_response(409, {"message": "Case number already exists"})
        logger.error("ClientError: %s", e)
        return build_response(500, {"message": "Internal server error"})

# =============================================================================
# PATCH /cases/metadata  ✅ NEW — edit case folder metadata
# =============================================================================

def update_case_metadata(event):
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    except KeyError:
        return build_response(401, {"message": "Unauthorized"})

    try:
        body = json.loads(event.get("body", "{}"))
    except json.JSONDecodeError:
        return build_response(400, {"message": "Invalid JSON body"})

    case_number = (body.get("case_number") or "").strip()
    if not re.match(r"^\d{4}-\d{7}$", case_number):
        return build_response(400, {"message": "case_number must be in format yyyy-xxxxxxx"})

    role = resolve_role_from_claims(claims)
    user_name = claims["sub"]

    # Admins may edit another agent's case → resolve the real owner
    if role == ADMIN_ROLE_NAME:
        owner = get_owner_by_case_number(case_number)
        if owner:
            user_name = owner

    # --- Validate editable fields (same rules as create) ---
    case_title = (body.get("case_title") or "").strip()
    if not case_title:
        return build_response(400, {"message": "case_title is required"})

    jurisdiction = body.get("jurisdiction", [])
    if isinstance(jurisdiction, str):
        try:
            jurisdiction = json.loads(jurisdiction)
        except Exception:
            jurisdiction = []
    if not isinstance(jurisdiction, list) or len(jurisdiction) == 0:
        return build_response(400, {"message": "jurisdiction must be a non-empty list"})

    case_agents = (body.get("case_agents") or "").strip()
    if not case_agents:
        return build_response(400, {"message": "case_agents is required"})

    division = (body.get("division") or "").strip()
    unit = (body.get("unit") or "").strip()
    squad = (body.get("squad") or "").strip()

    org_error = validate_org_fields(division, unit, squad)
    if org_error:
        return build_response(400, {"message": org_error})

    now = datetime.now(timezone.utc).isoformat()

    # NOTE: division/unit/squad are DynamoDB reserved words → use ExpressionAttributeNames
    expr_names = {
        "#ct": "case_title",
        "#jur": "jurisdiction",
        "#ca": "case_agents",
        "#dv": "division",
        "#un": "unit",
        "#ua": "updated_at",
        "#sq": "squad",
    }
    expr_values = {
        ":ct": case_title,
        ":jur": jurisdiction,
        ":ca": case_agents,
        ":dv": division,
        ":un": unit,
        ":ua": now,
    }

    update_expression = "SET #ct = :ct, #jur = :jur, #ca = :ca, #dv = :dv, #un = :un, #ua = :ua"

    # squad only when applicable, else remove it
    if squad:
        update_expression += ", #sq = :sq"
        expr_values[":sq"] = squad
    else:
        update_expression += " REMOVE #sq"

    try:
        table.update_item(
            Key={"user_name": user_name, "case_number": case_number},
            UpdateExpression=update_expression,
            ExpressionAttributeNames=expr_names,
            ExpressionAttributeValues=expr_values,
            ConditionExpression="attribute_exists(case_number)",
        )
        return build_response(200, {
            "message": "Case metadata updated successfully",
            "case_number": case_number,
        })
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return build_response(404, {"message": "Case not found"})
        logger.error("update_case_metadata error: %s", e)
        return build_response(500, {"message": "Internal server error"})


# =============================================================================
# DELETE /cases  (kept for backward compatibility — hard delete if needed)
# =============================================================================

def delete_item(event):
    authorizer = event.get("requestContext", {}).get("authorizer", {})
    claims = (
        authorizer.get("jwt", {}).get("claims")
        or authorizer.get("claims")
        or {}
    )
    owner_id = claims.get("sub")

    if not owner_id:
        return build_response(401, {"message": "Unauthorized"})

    body = json.loads(event.get("body", "{}"))
    selected_paths = body.get("selectedPaths", [])
    user_name = body.get("user_name")

    if not selected_paths:
        return build_response(400, {"message": "selectedPaths is required"})

    if not user_name:
        return build_response(400, {"message": "user_name is required"})

    # SECURITY: Validate user_name from request body
    try:
        user_name = validate_id(user_name, "user_name")
    except ValueError as e:
        return build_response(400, {"message": str(e)})

    errors = []

    for path in selected_paths:
        parts = path.split("/")
        if len(parts) < 3:
            errors.append(f"Invalid path format: {path}")
            continue

        case_number = parts[2]

        # SECURITY: Validate case_number extracted from path
        try:
            case_number = validate_id(case_number, "case_number")
        except ValueError as e:
            errors.append(f"Invalid case_number in path {path}: {str(e)}")
            continue

        try:
            result = received_table.query(
                IndexName=GSI_NAME,
                KeyConditionExpression=(
                    Key("gsi1pk").eq(f"OWNER#{owner_id}") &
                    Key("gsi1sk").begins_with(f"CASE#{case_number}")
                )
            )
            shared_items = result.get("Items", [])

            if shared_items:
                with received_table.batch_writer() as batch:
                    for item in shared_items:
                        batch.delete_item(
                            Key={
                                "receiver_user_id": item["receiver_user_id"],
                                "case_number": item["case_number"],
                            }
                        )

            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")

            case_registry_table.delete_item(Key={"case_number": case_number})
            table.delete_item(Key={"user_name": user_name, "case_number": case_number})

        except Exception as e:
            logger.error("Error deleting case %s: %s", case_number, e)
            errors.append(f"Failed to delete case {case_number}: {str(e)}")

    if errors:
        return build_response(207, {"message": "Some deletions failed", "errors": errors})

    return build_response(200, {"message": "Cases deleted successfully"})

def get_owner_by_case_number(case_number):
    """
    Resolve the owner (agent user_id) for a case_number.
    Used by ADMIN users.
    """
    try:
        response = table.query(
            IndexName="AccessByCasenumber",
            KeyConditionExpression=Key("case_number").eq(case_number),
            Limit=1
        )

        items = response.get("Items", [])
        if items:
            return items[0].get("user_name")

    except Exception as e:
        logger.error("Failed to resolve owner for case %s: %s", case_number, e)

    return None

# =============================================================================
# PATCH /cases/soft-delete  ✅ NEW
# Moves cases to recycle bin — soft-deletes case + all its evidence
# =============================================================================

def soft_delete_cases(event):
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    except KeyError:
        return build_response(401, {"message": "Unauthorized"})

    user_name = claims["sub"]

    try:
        body = json.loads(event.get("body", "{}"))
    except Exception:
        return build_response(400, {"message": "Invalid JSON"})

    case_numbers = body.get("case_numbers", [])
    if not case_numbers:
        return build_response(400, {"message": "case_numbers is required"})

    if not isinstance(case_numbers, list):
        return build_response(400, {"message": "case_numbers must be a list"})

    if len(case_numbers) > 0:
        user_name = get_owner_by_case_number(case_numbers[0])

    # SECURITY: Validate user_name from claims/lookup before using in database operations
    try:
        user_name = validate_id(user_name, "user_name")
    except ValueError as e:
        return build_response(400, {"message": str(e)})

    now = datetime.now(timezone.utc).isoformat()
    expiry_time = int((datetime.now(timezone.utc) + timedelta(days=30)).timestamp())

    updated = []
    failed = []

    for case_number in case_numbers:
        try:
            # SECURITY: Validate case_number before using in queries
            case_number = validate_id(case_number, "case_number")
            if not case_number:
                raise ValueError("Invalid case_numbere_number for delete operation")

            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")

            # 1. Soft-delete the case record
            table.update_item(
                Key={"user_name": user_name, "case_number": case_number},
                UpdateExpression="SET is_deleted = :t, deleted_at = :da, expiry_time = :exp",
                ExpressionAttributeValues={
                    ":t": True,
                    ":da": now,
                    ":exp": Decimal(expiry_time),
                }
            )

            # 2. Soft-delete all evidence/folders belonging to this case
 # SECURITY: Uses parameterized Key()/Attr() conditions to prevent NoSQL injection
            # The case_number is already validated above
            last_key = None
            while True:
                kwargs = {
                    "KeyConditionExpression": (
                        Key("case_number").eq(case_number) &
                        Key("file_name_path").begins_with(f"PARENT#{case_number}/")
                    ),
                    "FilterExpression": Attr("is_deleted").ne(True),
                }
                if last_key:
                    kwargs["ExclusiveStartKey"] = last_key

                resp = evidence_table.query(**kwargs)
                for ev_item in resp.get("Items", []):
                    try:
                        # SECURITY: Validate evidence keys before update
                        ev_case_number = validate_id(ev_item.get("case_number", ""), "evidence.case_number")
                        ev_file_path = ev_item.get("file_name_path", "")
                        if not ev_file_path:
                            raise ValueError("evidence.file_name_path is required")

                        evidence_table.update_item(
                            Key={
                                "case_number": ev_case_number,
                                "file_name_path": ev_file_path,
                            },
                            UpdateExpression="SET is_deleted = :t, deleted_at = :da, expiry_time = :exp, is_restored = :f",
                            ExpressionAttributeValues={
                                ":t": True,
                                ":da": now,
                                ":exp": Decimal(expiry_time),
                                ":f": False,
                            }
                        )
                    except Exception as e:
                        logger.error(f"Failed to soft-delete evidence {ev_item.get('file_name_path', 'unknown')}: {e}")

                last_key = resp.get("LastEvaluatedKey")
                if not last_key:
                    break

            updated.append(case_number)
            logger.info(f"Soft-deleted case: {case_number}")

        except ValueError as e:
            logger.error(f"Validation error for case {case_number}: {e}")
            failed.append({"item": case_number, "reason": str(e)})
        except Exception as e:
            logger.error(f"Failed to soft-delete case {case_number}: {e}")
            failed.append({"item": case_number, "reason": str(e)})

    return build_response(200, {
        "message": f"{len(updated)} case(s) moved to recycle bin",
        "updated": updated,
        "failed": failed,
    })


# =============================================================================
# GET /cases/recycle-bin  ✅ NEW
# Returns soft-deleted cases for the current user
# =============================================================================

def get_deleted_cases(event):
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    except KeyError:
        return build_response(401, {"message": "Unauthorized"})

    user_name = claims["sub"]

    try:
        result = table.query(
            KeyConditionExpression=Key("user_name").eq(user_name),
            FilterExpression=Attr("is_deleted").eq(True)
        )
        return build_response(200, result.get("Items", []))
    except Exception as e:
        logger.error(f"get_deleted_cases error: {e}")
        return build_response(500, {"message": "Internal server error"})


# =============================================================================
# PATCH /cases/restore  ✅ NEW
# Restores soft-deleted cases + all evidence deleted at the same time
# =============================================================================

def restore_cases(event):
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    except KeyError:
        return build_response(401, {"message": "Unauthorized"})

    # SECURITY: Validate user_name from claims before using in database operations
    try:
        user_name = validate_id(claims.get("sub", ""), "user_name")
    except ValueError as e:
        return build_response(400, {"message": str(e)})

    try:
        body = json.loads(event.get("body", "{}"))
    except Exception:
        return build_response(400, {"message": "Invalid JSON"})

    case_numbers = body.get("case_numbers", [])
    if not case_numbers:
        return build_response(400, {"message": "case_numbers is required"})

    if not isinstance(case_numbers, list):
        return build_response(400, {"message": "case_numbers must be a list"})

    restored = []
    failed = []

    for case_number in case_numbers:
        try:
            # SECURITY: Validate case_number from request before using in queries
            case_number = validate_id(case_number, "case_number")

            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")

            # Fetch case record to get deleted_at timestamp
            record = table.get_item(
                Key={"user_name": user_name, "case_number": case_number}
            ).get("Item")

            if not record:
                failed.append({"item": case_number, "reason": "Case not found"})
                continue

            case_deleted_at = record.get("deleted_at", "")

            # SECURITY: Validate case_deleted_at before using in filter expressions
            if case_deleted_at:
                try:
                    case_deleted_at = validate_timestamp(case_deleted_at, "case_deleted_at")
                except ValueError as e:
                    failed.append({"item": case_number, "reason": f"Invalid deleted_at timestamp: {str(e)}"})
                    continue

            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")
            # 1. Restore the case record (DynamoDB uses parameterized queries)
            table.update_item(
                Key={"user_name": user_name, "case_number": case_number},
                UpdateExpression="SET is_deleted = :f REMOVE deleted_at, expiry_time",
                ExpressionAttributeValues={":f": False}
            )

            # 2. Restore all evidence deleted at the same time as the case
            if case_deleted_at:
                last_key = None
                while True:
                    kwargs = {
                        "KeyConditionExpression": (
                            Key("case_number").eq(case_number) &
                            Key("file_name_path").begins_with(f"PARENT#{case_number}/")
                        ),
                        "FilterExpression": (
                            Attr("is_deleted").eq(True) &
                            Attr("deleted_at").eq(case_deleted_at)
                        ),
                    }
                    if last_key:
                        kwargs["ExclusiveStartKey"] = last_key

                    resp = evidence_table.query(**kwargs)
                    for ev_item in resp.get("Items", []):
                        try:
                            # SECURITY: Validate evidence keys before update
                            ev_case_number = validate_id(ev_item.get("case_number", ""), "evidence.case_number")
                            ev_file_path = ev_item.get("file_name_path", "")
                            if not ev_file_path:
                                raise ValueError("evidence.file_name_path is required")

                            evidence_table.update_item(
                                Key={
                                    "case_number": ev_case_number,
                                    "file_name_path": ev_file_path,
                                },
                                UpdateExpression="SET is_deleted = :f, is_restored = :t REMOVE expiry_time, deleted_at",
                                ExpressionAttributeValues={":f": False, ":t": True}
                            )
                        except Exception as e:
                            logger.error(f"Failed to restore evidence {ev_item.get('file_name_path', 'unknown')}: {e}")

                    last_key = resp.get("LastEvaluatedKey")
                    if not last_key:
                        break

            restored.append(case_number)
            logger.info(f"Restored case: {case_number}")

        except ValueError as e:
            logger.error(f"Validation error for case {case_number}: {e}")
            failed.append({"item": case_number, "reason": str(e)})
        except Exception as e:
            logger.error(f"Failed to restore case {case_number}: {e}")
            failed.append({"item": case_number, "reason": str(e)})

    return build_response(200, {
        "restored": restored,
        "failed": failed,
    })


# =============================================================================
# GET /metrics/org
# ✅ UPDATED — admin-only (fixes AUTHZ-04: previously any authenticated
#    caller, including a non-admin Agent, could fetch org-wide or another
#    user's case metrics/records by supplying a division/unit/squad/user_id
#    filter -- no role check existed before this fix).
# =============================================================================

def get_org_metrics(event):
    # --- Security fix (AUTHZ-04): org-wide / other-user case metrics are admin-only ---
    try:
        claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    except KeyError:
        logger.error("JWT claims missing in request context")
        return build_response(401, {"message": "Unauthorized"})

    user_role = resolve_role_from_claims(claims)
    if user_role != ADMIN_ROLE_NAME:
        logger.warning("Non-admin role '%s' attempted to access org metrics", user_role)
        return build_response(403, {"message": "Access denied"})
    # --- end security fix ---

    query_params = event.get("queryStringParameters") or {}

    division = query_params.get("division")
    unit = query_params.get("unit")
    squad = query_params.get("squad")
    user_id = query_params.get("user_id")

    if not any([division, unit, squad, user_id]):
        return build_response(400, {"message": "At least one filter is required"})

    filter_parts = []
    expression_values = {}
    expression_names = {}

    if division:
        filter_parts.append("#division = :division")
        expression_names["#division"] = "division"
        expression_values[":division"] = division

    if unit:
        filter_parts.append("#unit = :unit")
        expression_names["#unit"] = "unit"
        expression_values[":unit"] = unit

    if squad:
        filter_parts.append("#squad = :squad")
        expression_names["#squad"] = "squad"
        expression_values[":squad"] = squad

    if user_id:
        filter_parts.append("user_name = :user_id")
        expression_values[":user_id"] = user_id

    scan_kwargs = {
        "FilterExpression": " AND ".join(filter_parts),
        "ExpressionAttributeValues": expression_values,
    }
    if expression_names:
        scan_kwargs["ExpressionAttributeNames"] = expression_names

    items = []
    last_key = None

    while True:
        if last_key:
            scan_kwargs["ExclusiveStartKey"] = last_key
        result = table.scan(**scan_kwargs)
        items.extend(result.get("Items", []))
        last_key = result.get("LastEvaluatedKey")
        if not last_key:
            break

    return build_response(200, {
        "total_cases": len(items),
        "total_size_bytes": sum(int(i.get("size", 0)) for i in items),
        "filters_applied": {
            "division": division,
            "unit": unit,
            "squad": squad,
            "user_id": user_id,
        },
        "items": items,
    })


# =============================================================================
# GET /config
# =============================================================================

def get_config(event):
    org = get_org_structure()
    if not org:
        return build_response(503, {"message": "Org configuration unavailable, please try again"})

    return build_response(200, {
        "divisions": list(org.keys()),
        "jurisdictions": get_jurisdictions(),
        "org_structure": org,
        "file_categories": get_file_categories(),
    })

# =============================================================================
# Role / name helpers
# =============================================================================

def resolve_role_from_claims(claims):
    roles = []

    roles_raw = claims.get("custom:roles")
    if roles_raw:
        try:
            parsed = json.loads(roles_raw)
            if isinstance(parsed, list):
                roles.extend(parsed)
            else:
                roles.append(parsed)
        except Exception:
            roles.append(roles_raw)

    groups_raw = claims.get("cognito:groups")
    if groups_raw:
        if isinstance(groups_raw, list):
            roles.extend(groups_raw)
        elif isinstance(groups_raw, str):
            cleaned = groups_raw.strip()
            if cleaned.startswith("[") and cleaned.endswith("]"):
                cleaned = cleaned[1:-1].strip()
            if "," in cleaned:
                roles.extend([r.strip() for r in cleaned.split(",") if r.strip()])
            else:
                roles.append(cleaned)

    logger.info("Normalized roles: %s", roles)

    for role in ROLE_PRIORITY:
        if role in roles:
            logger.info("Resolved role: %s", role)
            return role

    return UNAUTHORIZED_ROLE_NAME


def resolve_display_name_from_claims(claims):
    if "identities" in claims and claims.get("name"):
        return claims["name"]

    given = claims.get("given_name", "").strip()
    family = claims.get("family_name", "").strip()

    full_name = f"{given} {family}".strip()
    if full_name:
        return full_name

    return claims.get("email", "")
