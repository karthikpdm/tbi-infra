import json
import boto3
from boto3.dynamodb.conditions import Key , Attr
import os
from decimal import Decimal
import base64
import logging
import re
import html

SAFE_PATH_REGEX = re.compile(r'^[a-zA-Z0-9_\-\/#]+$')

def sanitize_path(path):
    if not path or not SAFE_PATH_REGEX.match(path):
        raise ValueError("Invalid path parameter")
    return path


def sanitize_item(item):
    sanitized = {}
    for key, value in item.items():
        if isinstance(value, str):
            sanitized[key] = html.escape(value, quote=True)
        else:
            sanitized[key] = value
    return sanitized


logger = logging.getLogger()

EVIDENCE_TABLE = os.environ['EVIDENCE_TABLE']
dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(EVIDENCE_TABLE)

ADMIN_ROLE_NAME = os.environ['ADMIN_ROLE_NAME']
AGENT_ROLE_NAME = os.environ['AGENT_ROLE_NAME']
UNAUTHORIZED_ROLE_NAME = os.environ['UNAUTHORIZED_ROLE_NAME']

CASE_TABLE = os.environ['CASE_TABLE']
RECEIVED_CASE_TABLE = os.environ['RECEIVED_CASE_TABLE']

owner_table = dynamodb.Table(CASE_TABLE)
receiver_table = dynamodb.Table(RECEIVED_CASE_TABLE)

class DecimalEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, Decimal):
            return int(obj) if obj % 1 == 0 else float(obj)
        return super().default(obj)


def lambda_handler(event, context):
    logger.info(f"Event: {json.dumps(event)}")
    path = event.get('queryStringParameters', {}).get('path', '')
    logger.info(f"Path: {path}")

    case_number = path.split('/')[0]
    logger.info(f"Case number: {case_number}")

    try:
        claims = (
                event.get('requestContext', {})
                     .get('authorizer', {})
                     .get('jwt', {})
                     .get('claims', {})
            )
        role = resolve_role_from_claims(claims)
        
        if role not in [ADMIN_ROLE_NAME, AGENT_ROLE_NAME]:
            response(403, {"message": f"Access denied: role {UNAUTHORIZED_ROLE_NAME}"})
        
        user_id = claims.get('sub')
        logger.info(f"user_id from claims:{user_id}")
        logger.info(f"quering for case_number: temp_{user_id}")
        
        # if not isUserAllowedToGet(user_id, case_number) and not ADMIN_ROLE_NAME:
        if role != ADMIN_ROLE_NAME and not isUserAllowedToGet(user_id, case_number):
            response(403, {"message": f"Access denied"})
        
        if case_number == 'temp':

            res = table.query(
                KeyConditionExpression=Key('case_number').eq(f'temp_{user_id}') &
                Key('file_name_path').begins_with(f'PARENT#{path}#'),
                FilterExpression=Attr('is_deleted').eq(False)
            )
        else:
            res = table.query(
                KeyConditionExpression=Key('case_number').eq(f'{case_number}') &
                                      Key('file_name_path').begins_with(f'PARENT#{path}#'),
                FilterExpression=Attr('is_deleted').eq(False) 

            )

        # items = res.get('Items', [])
        items = [sanitize_item(i) for i in res.get('Items', [])]
        if case_number == 'temp':
            for item in items:
                item['case_number'] = 'temp'
        return {
            'statusCode': 200,
            'body': json.dumps(items, cls=DecimalEncoder)
        }

    except Exception as e:
        logger.error(f"Exception occurred: {e}")
        return {
            'statusCode': 500,
            'body': json.dumps('Something went wrong')
        }
        
        
def resolve_role_from_claims(claims):
    roles_raw = claims.get("custom:roles")
    if roles_raw:
        try:
            roles = json.loads(roles_raw)
            if isinstance(roles, list) and roles:
                return roles[0]
        except Exception as e:
            print("Exception occur: ", e)
            

    groups = claims.get("cognito:groups", [])
    if isinstance(groups, list) and groups:
        group = groups[0]
        return group

    return UNAUTHORIZED_ROLE_NAME
    
def response(status_code, body):
    return {
        "statusCode": status_code,
        "body": json.dumps(body),
    }
    
def isUserAllowedToGet(user_name, case_number):
    
    if case_number == 'temp':
        return True
    
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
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
