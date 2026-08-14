import json
import os
import boto3
from boto3.dynamodb.conditions import Key, Attr
from decimal import Decimal
import uuid
from datetime import datetime, timezone
from utils import resolve_access
import logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

db = boto3.resource("dynamodb")
s3 = boto3.client("s3")
CASE_TABLE = db.Table(os.environ.get("CASE_TABLE", ""))  

ADMIN_ROLE_NAME = os.environ['ADMIN_ROLE_NAME']

TABLE_NAME = os.environ.get("EVIDENCE_TABLE", )
BUCKET_NAME = os.environ.get("BUCKET")

table = db.Table(TABLE_NAME)

class DecimalEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, Decimal):
            return int(obj) if obj % 1 == 0 else float(obj)
        return super().default(obj)
    

def lambda_handler(event, context):
    logger.info(f"Event: {json.dumps(event)}")
    
    method = event.get("requestContext", {}).get("http", {}).get("method")
    logger.info(f"Method: {method}")
    
    claims = event["requestContext"]["authorizer"]['jwt']["claims"]
    user_id = claims["sub"]
    
    path_params = event.get("pathParameters") or {}
    case_number = path_params.get("caseNumber")
    
    print('case_numberrrrr: ', case_number)
    # Check for authorization
    access = resolve_access(claims, user_id, case_number)
    logger.info(f"access: {access}")
    if access["statusCode"] != 200:
        return {
            "statusCode": access["statusCode"],
            "body": json.dumps({"message": access["message"]})
        }
    user_id = access.get('owner_user_id')
    body = json.loads(event.get("body", "{}"))
    body = body.get("payload", body)
    
    
    # Update metadata
    if method == "POST":
        
        email = claims["email"]
        modified_by_role = access.get('role', '')
        name = access.get('name', '')
        
        logger.info(f"Modified by role: {modified_by_role}")
        logger.info(f"Modified by name: {name}")
        
        source_key = body.get("source_key")
        if not source_key:
            return response(400, {"message": "bad request"})
        
        
        evidence_number = body.get("evidence_number", "")
        evidence_type = body.get("evidence_type", "")
        description = body.get("description", "")
        now = datetime.now(timezone.utc).isoformat()
        
        if case_number == 'temp':
            case_number = f"temp_{user_id}"

        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")

        table.update_item(
            Key={"case_number": case_number, "file_name_path": source_key},
            UpdateExpression="SET evidence_number = :en, description = :d, last_modified =:lm, modified_by =:mb, modified_by_email =:mbe, modified_by_role =:mbr",
            ExpressionAttributeValues={
                ":en": evidence_number,
                ":d": description,
                ":lm": now,
                ":mb": name,
                ":mbe": email,
                ":mbr": modified_by_role
            }
        )
        
        if case_number and not case_number.startswith("temp"):
            CASE_TABLE.update_item(
                Key={"user_name": user_id, "case_number": case_number},
                UpdateExpression="SET updated_at = :ts",
                # ConditionExpression="attribute_exists(user_name) AND attribute_exists(case_number)",
                ExpressionAttributeValues={
                    ":ts": now
                }
            )
        
        return response(200, {"message": "Evidence metadata updated"})


def response(status_code, body):
    return {
        "statusCode": status_code,
        "body": json.dumps(body),
    }
