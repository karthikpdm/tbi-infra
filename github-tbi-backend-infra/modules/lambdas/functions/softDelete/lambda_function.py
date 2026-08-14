import json
import boto3
import os
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from boto3.dynamodb.conditions import Key, Attr
from botocore.exceptions import ClientError
from utils import resolve_access


dynamodb = boto3.resource('dynamodb')
EVIDENCE_TABLE = os.environ['EVIDENCE_TABLE']
CASE_TABLE = dynamodb.Table(os.environ.get("CASE_TABLE", ""))  

table = dynamodb.Table(EVIDENCE_TABLE)
PROTECTED_FOLDER_NAMES = {'Transcribe','Translate'}
def build_response(status_code, body):
    return {
        'statusCode': status_code,
        'body': json.dumps(body)
    }

def get_children_prefix(folder_file_name_path: str) -> str | None:

    last_slash = folder_file_name_path.rfind('/')
    if last_slash == -1:
        return None

    base = folder_file_name_path[:last_slash + 1]       # "PARENT#2025-6710111/"
    node_part = folder_file_name_path[last_slash + 1:]  # "#NODE#Transcribe"

    if not node_part.startswith('#NODE#'):
        return None

    folder_name = node_part[len('#NODE#'):]             # "Transcribe"
    return f"{base}{folder_name}/"                      # "PARENT#2025-6710111/Transcribe/"


def get_all_children_in_folder(user_id: str, folder_file_name_path: str):
    """
    Query GSI by user_id, filter by children prefix derived from folder key.
    Does NOT include the folder record itself.
    """
    children_prefix = get_children_prefix(folder_file_name_path)
    if not children_prefix:
        print(f'Could not derive children prefix for folder: {folder_file_name_path}')
        return []

    print(f'Querying children with prefix: {children_prefix}')
    children = []
    last_key = None

    while True:
        kwargs = {
            'IndexName': 'gsi',
            'KeyConditionExpression': Key('user_id').eq(user_id),
            'FilterExpression': Attr('file_name_path').begins_with(children_prefix) & Attr('is_deleted').ne(True)
        }
        if last_key:
            kwargs['ExclusiveStartKey'] = last_key

        response = table.query(**kwargs)
        children.extend(response.get('Items', []))

        last_key = response.get('LastEvaluatedKey')
        if not last_key:
            break

    return children


def soft_delete_item(case_number: str, file_name_path: str, now: str, expiry_time: int):
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
    table.update_item(
        Key={
            'case_number': case_number,
            'file_name_path': file_name_path,
        },
        UpdateExpression='SET is_deleted = :t, deleted_at = :da, expiry_time = :exp, is_restored = :f',
        ExpressionAttributeValues={
            ':t': True,
            ':da': now,
            ':exp': Decimal(expiry_time),
            ':f': False,
        }
    )


def lambda_handler(event, context):
    print('Event:', json.dumps(event))
    claims = event["requestContext"]["authorizer"]['jwt']["claims"]
    user_id = claims["sub"]
    
    method = event.get('requestContext', {}).get('http', {}).get('method', '')
    if method == 'OPTIONS':
        return build_response(200, {})

    try:
        body = json.loads(event.get('body', '{}'))
        items = body.get('items', [])

        if not items:
            return build_response(400, {'message': 'items are required'})
            
        case_number = items[0]['case_number']
        if case_number != 'temp':
            # case_number = f"temp_{user_id}"
            access = resolve_access(claims, user_id, case_number)
            print('access: ', access)
            if access["statusCode"] != 200:
                return {
                    "statusCode": access["statusCode"],
                    "body": json.dumps({"message": access["message"]})
                }
                
            user_id = access.get('owner_user_id')

        now = datetime.now(timezone.utc).isoformat()
        # TESTING: 20-second TTL — revert to days=30 for production
        expiry_time = int((datetime.now(timezone.utc) + timedelta(hours=12)).timestamp())
        # expiry_time = int((datetime.now(timezone.utc) + timedelta(days=30)).timestamp())


        updated = []
        failed = []
        case_size_to_reduce_by = 0
        case_num = ''
        for item in items:
            case_number = item.get('case_number')
            if case_number == "temp":
                case_number = f"temp_{user_id}"
            file_name_path = item.get('file_name_path')
            case_num = case_number

            if not case_number or not file_name_path:
                failed.append({'item': item, 'reason': 'missing case_number or file_name_path'})
                continue
            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")
            try:
                
                
                record = table.get_item(
                    Key={
                        'case_number': case_number,
                        'file_name_path': file_name_path,
                    }
                ).get('Item')
                print('record: ', record)
                if not record:
                    failed.append({'item': file_name_path, 'reason': 'record not found in DB'})
                    continue

                record_is_folder = record.get('type', '').upper() == 'FOLDER'
                if record_is_folder and record.get('name') in PROTECTED_FOLDER_NAMES:
                    print(f'Blocked delete of protected system folder: {file_name_path}')
                    failed.append({
                        'item': file_name_path,
                        'reason': f'"{record.get("name")}" is a system folder and cannot be deleted'
                    })
                    continue

                if record_is_folder:
                    user_id = record.get('user_id')
                    if not user_id:
                        failed.append({'item': file_name_path, 'reason': 'folder record missing user_id'})
                        continue

                    children = get_all_children_in_folder(user_id, file_name_path)
                    print('children: ', children)
                    all_items_to_delete = {child['file_name_path']: child for child in children}
                    all_items_to_delete[file_name_path] = record

                    for child_path, child_item in all_items_to_delete.items():
                        try:
                            soft_delete_item(
                                child_item['case_number'],
                                child_path,
                                now,
                                expiry_time
                            )
                            if "/Transcribe/" not in child_path and "/Translate/" not in child_path:
                                case_size_to_reduce_by = case_size_to_reduce_by + child_item.get('size', 0)
                            else:
                                print('Skipping case size updates for Transcribe/Translate items: ', child_path)

                            updated.append(child_path)
                            print(f'Soft deleted (folder/child): {child_item["case_number"]} / {child_path}')
                        except Exception as e:
                            print(f'Failed to soft delete {child_path}:', e)
                            failed.append({'item': child_path, 'reason': str(e)})

                else:
                    
                    soft_delete_item(case_number, file_name_path, now, expiry_time)
                    # case_size_to_reduce_by = case_size_to_reduce_by + record.get('size', 0)
                    if "/Transcribe/" not in file_name_path and "/Translate/" not in file_name_path:
                        case_size_to_reduce_by = case_size_to_reduce_by + record.get('size', 0)
                    else:
                        print('Skipping case size updates for Transcribe/Translate item: ', file_name_path)
                    updated.append(file_name_path)
                    print(f'Soft deleted: {case_number} / {file_name_path}')
                    print('case_size_to_reduce_by: ', case_size_to_reduce_by)
                    
                

            except Exception as e:
                print(f'Failed to soft delete {file_name_path}:', e)
                failed.append({'item': file_name_path, 'reason': str(e)})
                
               
        try:


            if case_size_to_reduce_by > 0:
                now = datetime.now(timezone.utc).isoformat()
                CASE_TABLE.update_item(
                    Key={"user_name": user_id, "case_number": case_num},
                    UpdateExpression="SET updated_at = :ts, #sz = if_not_exists(#sz, :zero) - :delta",
                    ExpressionAttributeNames={"#sz": "size"},
                    ExpressionAttributeValues={
                        ":delta": Decimal(int(case_size_to_reduce_by)),
                        ":zero": Decimal(0),
                        ":ts": now
                    },
                    ConditionExpression="attribute_exists(user_name) AND attribute_exists(case_number)",
                )
                print("Updated case size (-delta):", case_size_to_reduce_by)
        except ClientError as e:
            if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
                print(f"CASE_TABLE row not found for user_id={user_id} case_number={case_num}; skipping size update")
            else:
                print("[CASE_SIZE_UPDATE_ERROR]", e) 
        

        return build_response(200, {
            'message': f'{len(updated)} item(s) moved to recycle bin',
            'updated': updated,
            'failed': failed
        })

    except Exception as e:
        import traceback
        traceback.print_exc()
        return build_response(500, {'message': 'Something went '})
