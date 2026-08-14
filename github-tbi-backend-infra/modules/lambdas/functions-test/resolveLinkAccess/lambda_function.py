import json
import boto3
import os

dynamodb = boto3.resource('dynamodb')

CASE_TABLE = os.environ['CASE_TABLE']
RECEIVED_CASE_TABLE = os.environ['RECEIVED_CASE_TABLE']

owner_table = dynamodb.Table(CASE_TABLE)
receiver_table = dynamodb.Table(RECEIVED_CASE_TABLE)


def lambda_handler(event, context):
    print('event: ', json.dumps(event))
    try:
        case_number = event.get("queryStringParameters", {}).get("caseId")
        claims = event["requestContext"]["authorizer"]['jwt']["claims"]
        user_name = claims["sub"]
        response = isUserAllowedToAccess(user_name, case_number)
        return response
    except Exception as e:
        print("ERROR:", str(e))
        return {
            "statusCode": 500,
            "body": json.dumps({"error": "Internal error"})
        }
    
    
def isUserAllowedToAccess(user_name, case_number):
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
 
    owner_response = owner_table.get_item(
        Key={
            "user_name": user_name,
            "case_number": case_number
        }
    )
    
    if "Item" in owner_response:
        print("User is OWNER of case")
        return {
            "statusCode": 200,
            "body": json.dumps({
                "access": "owner",
                "case_number": case_number
            })
        }
    
    receiver_response = receiver_table.get_item(
        Key={
            "receiver_user_id": "RECEIVER#"+user_name,
            "case_number": case_number
        }
    )
    print('receiver_response: ', receiver_response)
    if "Item" in receiver_response:
        return {
            "statusCode": 200,
            "body": json.dumps({
                "access": "shared",
                "case_number": case_number
            })
        }
    return {
            "statusCode": 200,
            "body": json.dumps({"Message": "You dont have access to this case.", "case_number": case_number})
    }

