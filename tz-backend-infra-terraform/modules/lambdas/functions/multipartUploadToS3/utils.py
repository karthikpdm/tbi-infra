import json
import boto3
import os

import logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

CASE_TABLE = os.environ['CASE_TABLE']
RECEIVED_CASE_TABLE = os.environ['RECEIVED_CASE_TABLE']
ADMIN_ROLE_NAME = os.environ['ADMIN_ROLE_NAME']
AGENT_ROLE_NAME = os.environ['AGENT_ROLE_NAME']
UNAUTHORIZED_ROLE_NAME = os.environ['UNAUTHORIZED_ROLE_NAME']

ROLE_PRIORITY = [ADMIN_ROLE_NAME, AGENT_ROLE_NAME]

dynamodb = boto3.resource('dynamodb')
owner_table = dynamodb.Table(CASE_TABLE)
receiver_table = dynamodb.Table(RECEIVED_CASE_TABLE)

def resolve_access(claims, user_id, case_number):
    role = resolve_role_from_claims(claims)
        
    if role not in ROLE_PRIORITY: 
        # response(403, {"message": f"Access denied: role {UNAUTHORIZED_ROLE_NAME}"})
        return {
            "statusCode": 403,
            "message": f"Access denied: role {UNAUTHORIZED_ROLE_NAME}"
        }
    if not case_number or not user_id:
        return {
            "statusCode": 400,
            "message": "Bad request"
        }
        
    if role != ADMIN_ROLE_NAME and not isUserAllowed(user_id, case_number):
            # response(403, {"message": f"Access denied"})
            return {
                "statusCode": 403,
                "message": f"Access denied"
            }
    name = resolve_display_name_from_claims(claims)
            
    return {"statusCode": 200, "role": role, "name": name}
    
    


def isUserAllowed(user_name, case_number):
    
    if case_number == 'temp':
        return True

    owner_response = owner_table.get_item(
        Key={
            "user_name": user_name,
            "case_number": case_number
        }
    )
    if "Item" in owner_response:
        return True

    receiver_response = receiver_table.get_item(
        Key={
            "receiver_user_id": "RECEIVER#"+user_name,
            "case_number": case_number
        }
    )
    if "Item" in receiver_response:
        permissions = receiver_response["Item"].get("permissions", {})
        can_write = permissions.get("write", False)

        if can_write:
            return True
    return False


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
    
    
    