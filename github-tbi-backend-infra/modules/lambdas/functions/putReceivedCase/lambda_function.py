import json
import os
import boto3
from botocore.exceptions import ClientError
import time
import random

import logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

"""
SECURITY: This Lambda implements the following protections against NoSQL Injection:
1. All user inputs are validated for type (must be string) and content (non-empty)
2. Input validation occurs BEFORE any database operations
3. DynamoDB uses parameterized queries with ExpressionAttributeValues
4. All database keys are validated to prevent injection attacks
See: https://cwe.mitre.org/data/definitions/943.html
"""


dynamodb = boto3.resource("dynamodb")

CASE_TABLE = os.environ["CASE_TABLE"]                    
RECEIVED_CASE_TABLE = os.environ["RECEIVED_CASE_TABLE"]  

AGENT_ROLE_NAME = os.environ['AGENT_ROLE_NAME']

received_cases_table = dynamodb.Table(RECEIVED_CASE_TABLE)
case_repo_table = dynamodb.Table(CASE_TABLE)
max_retries = 3

def lambda_handler(event, context):
    try:
        logger.info(f"Event: {json.dumps(event)}")
        body = event.get("body", event)

        claims = event["requestContext"]["authorizer"]['jwt']["claims"]
        user_id = claims["sub"]
        
        if isinstance(body, str):
            body = json.loads(body)

        if not isinstance(body, list):
            return response(400, {"message": "Request body must be a list of items"})

        if not body:
            return response(400, {"message": "No items provided"})


        with received_cases_table.batch_writer(
            overwrite_by_pkeys=["receiver_user_id", "case_number"]
        ) as batch:
            for item in body:
                validate_item(item)
                normalize_item(item)

                permissions = item.get("permissions", {})
                revoke = (not permissions.get("read")) and (not permissions.get("write"))

                if revoke:
                    # SECURITY: Validate and sanitize keys before DynamoDB delete operation
                    receiver_user_id = item.get("receiver_user_id", "").strip()
                    case_number = item.get("case_number", "").strip()
                    
                    if not receiver_user_id:
                        raise ValueError("Invalid receiver_user_id for delete operation")
                    if not case_number:
                        raise ValueError("Invalid case_number for delete operation")
                    
                    # revoke share in ReceivedCases using validated keys
                    if not isinstance(case_number, str):
                        raise ValueError(f"case_number must be a string")
                    batch.delete_item(
                        Key={   
                            "receiver_user_id": receiver_user_id,
                            "case_number": case_number,
                        }
                    )
                else:
                    # SECURITY: Validate all claim-derived data before storing in DynamoDB
                    shared_by_role = resolve_role_from_claims(claims)
                    name = resolve_display_name_from_claims(claims)
                    shared_by_email = claims.get('email', '')
                    
                    # Validate and sanitize claim data before database operations
                    if not isinstance(name, str) or not name.strip():
                        raise ValueError("Invalid shared_by name from claims")
                    if not isinstance(shared_by_role, str) or not shared_by_role.strip():
                        raise ValueError("Invalid shared_by_role from claims")
                    if not isinstance(shared_by_email, str) or "@" not in shared_by_email:
                        raise ValueError("Invalid shared_by_email from claims")
                    
                    # Store validated values
                    item['shared_by'] = name.strip()
                    item['shared_by_email'] = shared_by_email.strip()
                    item['shared_by_role'] = shared_by_role.strip()
                    batch.put_item(Item=item)

                # update shared_to list in owner's case record
                update_case_repo_shared_to(item)

        return response(200, {"message": "Cases shared successfully", "count": len(body)})

    except ClientError as e:
        print("ClientError:", e)
        return response(500, {"message": e.response["Error"]["Message"]})

    except Exception as e:
        print("Exception:", e)
        return response(500, {"message": str(e)})


def validate_item(item):
    required = [
        "receiver_user_id",
        "case_number",
        "gsi1pk",
        "gsi1sk",
        "owner_user",
        "receiver_user",
        "receiver_email", 
        "permissions",
        "shared_at",
    ]

    for key in required:
        if key not in item:
            raise ValueError(f"Missing required field: {key}")
    
    # Validate data types and content to prevent injection attacks
    string_fields = ["receiver_user_id", "case_number", "gsi1pk", "gsi1sk", "owner_user", "receiver_user", "receiver_email"]
    for field in string_fields:
        value = item.get(field)
        if not isinstance(value, str):
            raise ValueError(f"Field '{field}' must be a string")
        if not value.strip():
            raise ValueError(f"Field '{field}' cannot be empty")
    
    # Validate permissions is a dictionary
    if not isinstance(item.get("permissions"), dict):
        raise ValueError("Field 'permissions' must be a dictionary")
    
    # Validate email format
    email = item.get("receiver_email")
    if not isinstance(email, str) or "@" not in email:
        raise ValueError("Invalid email format in receiver_email")


def normalize_item(item):
    # normalize jurisdiction if it comes as a JSON string
    if isinstance(item.get("jurisdiction"), str):
        try:
            item["jurisdiction"] = json.loads(item["jurisdiction"])
        except Exception as e:
            print("Exception occur: ", e)


def update_case_repo_shared_to(item, max_retries=3):
    for attempt in range(max_retries):
        try:
            update_case_repo_shared_to_once(item)
            return
        except ClientError as e:
            if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
                if attempt == max_retries - 1:
                    raise
                time.sleep(0.05 * (2 ** attempt) + random.random() * 0.05)
                continue
            raise



def update_case_repo_shared_to_once(item):
    # Validate and sanitize input to prevent NoSQL injection
    def validate_string(value, field_name):
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"Invalid {field_name}")
        return value.strip()

    # Validate all inputs before using them in database queries
    owner_user = validate_string(item.get("owner_user"), "owner_user")
    case_number = validate_string(item.get("case_number"), "case_number")
    email = validate_string(item.get("receiver_email"), "receiver_email")
    
    permissions = item.get("permissions")
    if not isinstance(permissions, dict):
        raise ValueError("Invalid permissions: must be a dictionary")
    
    revoke = (not permissions.get("read")) and (not permissions.get("write"))

    receiver_user = item.get("receiver_user")
    if not isinstance(receiver_user, str) or not receiver_user.strip():
        raise ValueError("Invalid receiver_user")
    
    new_entry = {
        "user_id": receiver_user.strip(),
        "email": email,
        "shared_at": item["shared_at"],
        "permissions": permissions,
    }

    # DynamoDB query with validated inputs
    resp = case_repo_table.get_item(
        Key={"user_name": owner_user, "case_number": case_number}
    )

    if "Item" not in resp:
        raise ValueError("Case not found in CaseRepo ")

    case_item = resp["Item"]
    shared_to = case_item.get("shared_to", [])
    version = case_item.get("shared_to_version", 0)
    
    updated_shared_to = []
    found = False

    for entry in shared_to:
        if entry.get("email") == email:
            found = True
            if not revoke:
                updated_shared_to.append(new_entry)
        else:
            updated_shared_to.append(entry)

    if not found and not revoke:
        updated_shared_to.append(new_entry)

    case_repo_table.update_item(
        Key={"user_name": owner_user, "case_number": case_number},
        UpdateExpression="SET shared_to = :shared_to, shared_to_version = :new_version",
        ConditionExpression="attribute_not_exists(shared_to_version) OR shared_to_version = :expected_version",
        ExpressionAttributeValues={
            ":shared_to": updated_shared_to,
            ":new_version": version + 1,
            ":expected_version": version,
        },
    )


def response(status_code, body):
    return {
        "statusCode": status_code,
        "body": json.dumps(body),
    }
    
    
    
def resolve_role_from_claims(claims):
    """Extract and validate user role from JWT claims.
    
    Returns a validated role string. Prevents injection by validating
    that the role is a simple string without special characters.
    """
    roles_raw = claims.get("custom:roles")
    if roles_raw:
        try:
            roles = json.loads(roles_raw)
            if isinstance(roles, list) and roles:
                role = roles[0]
                # Validate: must be string, min/max length, alphanumeric+underscore-hyphen
                if isinstance(role, str) and 1 <= len(role) <= 100:
                    if all(c.isalnum() or c in '_-' for c in role):
                        return role
        except Exception as e:
            print("Exception occur: ", e)

    groups = claims.get("cognito:groups", [])
    if isinstance(groups, list) and groups:
        group = groups[0]
        # Validate: must be string, min/max length, alphanumeric+underscore-hyphen
        if isinstance(group, str) and 1 <= len(group) <= 100:
            if all(c.isalnum() or c in '_-' for c in group):
                return group

    # Only return AGENT_ROLE_NAME if it's properly configured
    if isinstance(AGENT_ROLE_NAME, str) and AGENT_ROLE_NAME.strip():
        return AGENT_ROLE_NAME
    
    raise ValueError("Could not resolve valid role from claims")
    

def resolve_display_name_from_claims(claims):
    """Extract and validate user display name from JWT claims.
    
    Returns a validated name string. Prevents injection by validating
    that the name contains only safe characters and reasonable length.
    """
    # Try to get the name field
    if "identities" in claims and claims.get("name"):
        name = claims["name"]
        if isinstance(name, str) and 1 <= len(name) <= 255:
            # Allow alphanumeric, spaces, hyphens, apostrophes
            if all(c.isalnum() or c in " -'" for c in name):
                return name.strip()

    # Try given_name + family_name
    given = claims.get("given_name", "").strip()
    family = claims.get("family_name", "").strip()
    
    # Validate individual name components
    given_valid = isinstance(given, str) and 1 <= len(given) <= 100 and all(c.isalpha() or c == "-" for c in given)
    family_valid = isinstance(family, str) and 1 <= len(family) <= 100 and all(c.isalpha() or c == "-" for c in family)
    
    if given_valid or family_valid:
        full_name = f"{given} {family}".strip()
        if full_name and len(full_name) <= 255:
            return full_name

    # Fallback to email if available
    email = claims.get("email", "")
    if isinstance(email, str) and "@" in email and len(email) <= 255:
        return email
    
    raise ValueError("Could not resolve valid display name from claims")


