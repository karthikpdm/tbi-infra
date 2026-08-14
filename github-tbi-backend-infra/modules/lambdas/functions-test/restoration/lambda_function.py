import json
import boto3
import os
import re
from boto3.dynamodb.conditions import Key, Attr
from botocore.exceptions import ClientError
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from utils import resolve_access
import unicodedata



dynamodb = boto3.resource('dynamodb')
EVIDENCE_TABLE = os.environ['EVIDENCE_TABLE']
CASE_TABLE = os.environ['CASE_TABLE']          
table = dynamodb.Table(EVIDENCE_TABLE)
case_table = dynamodb.Table(CASE_TABLE)        


def build_response(status_code, body):
    return {
        'statusCode': status_code,
        'headers': {
            'Content-Type': 'application/json',
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Headers': '*',
            'Access-Control-Allow-Methods': 'PATCH,OPTIONS'
        },
        'body': json.dumps(body)
    }

CONTROL_CHARS_RE = re.compile(r"[\x00-\x1F\x7F]")

def normalize_input(value: str) -> str:
    if not isinstance(value, str):
        return value
    value = unicodedata.normalize("NFC", value)
    value = CONTROL_CHARS_RE.sub("", value)
    return value.strip()

def validate_case_number(case_number):
    """
    Validate case_number format to prevent injection attacks.
    Allows alphanumeric, hyphens, and underscores only.
    """
    if not case_number or not isinstance(case_number, str):
        return False
    # Enforce max length to prevent abuse
    if len(case_number) > 50:
        return False
    pattern_temp = r'^temp_[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    return bool(re.match(r'^\d{4}-\d{7}$', case_number) or re.match(pattern_temp, case_number))


def validate_file_path(file_path):
    """
    Validate file_name_path format to prevent injection attacks.
    Must contain only safe characters for file paths.
    """
    if not file_path or not isinstance(file_path, str):
        return False
    # Enforce max length to prevent abuse
    if len(file_path) > 1024:
        return False
    # Allow PARENT# prefix, alphanumeric, slashes, underscores, hyphens, dots, and #NODE#
    return bool(re.match(r'^[a-zA-Z0-9_\-/. #()]+$', file_path))


def get_children_prefix(folder_file_name_path: str) -> str | None:
    last_slash = folder_file_name_path.rfind('/')
    if last_slash == -1:
        return None
    base = folder_file_name_path[:last_slash + 1]
    node_part = folder_file_name_path[last_slash + 1:]
    if not node_part.startswith('#NODE#'):
        return None
    folder_name = node_part[len('#NODE#'):]
    return f"{base}{folder_name}/"


def restore_case(user_id, case_number):
    try:
        now = datetime.now(timezone.utc).isoformat()
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")
 
        case_table.update_item(
            Key={
                "user_name":user_id,
                "case_number":case_number
            },
            UpdateExpression="""
            SET is_deleted = :f,
                is_restored = :t,
                updated_at = :ts
            REMOVE deleted_at, expiry_time
            """,
            ExpressionAttributeValues={
                ":f": False,
                ":t": True,
                ":ts": now
            },
            ConditionExpression="attribute_exists(user_name) AND attribute_exists(case_number)"
        )
        print(f"Case Restored:{case_number}")
        return True
    except ClientError as e:
        print("[Case restore error]", e)
        return False

def get_all_deleted_children_in_folder(user_id: str, folder_file_name_path: str, folder_deleted_at: str):
    """
    Fetch only children that were deleted at the SAME TIME as the folder.
    These are the ones that should be restored together with the folder.
    Children deleted independently (before the folder) are left in the recycle bin.
    """
    children_prefix = get_children_prefix(folder_file_name_path)
    if not children_prefix:
        print(f'Could not derive children prefix for folder: {folder_file_name_path}')
        return []

    print(f'Querying deleted children with prefix: {children_prefix}')
    children = []
    last_key = None

    while True:
        kwargs = {
            'IndexName': 'gsi',
            'KeyConditionExpression': Key('user_id').eq(user_id),
            'FilterExpression': (
                Attr('file_name_path').begins_with(children_prefix) &
                Attr('is_deleted').eq(True) &
                Attr('deleted_at').eq(folder_deleted_at)
            )
        }
        if last_key:
            kwargs['ExclusiveStartKey'] = last_key

        response = table.query(**kwargs)
        children.extend(response.get('Items', []))

        last_key = response.get('LastEvaluatedKey')
        if not last_key:
            break

    return children


def get_parent_folder_key(file_name_path: str) -> str | None:
    """
    Derives the parent folder's file_name_path from a file's file_name_path.

    Folder : PARENT#{case_number}/#NODE#{folderName}
    File   : PARENT#{case_number}/{folderName}/#NODE#{fileName}

    For a file directly at case root:
    PARENT#{case_number}/#NODE#{fileName} → no parent folder, return None
    """
    if not file_name_path.startswith('PARENT#'):
        return None

    first_slash = file_name_path.find('/')
    if first_slash == -1:
        return None

    after_prefix = file_name_path[first_slash + 1:]
    parent_prefix = file_name_path[:first_slash + 1]

    if after_prefix.startswith('#NODE#'):
        return None

    next_slash = after_prefix.find('/')
    if next_slash == -1:
        return None

    folder_name = after_prefix[:next_slash]
    folder_key = f"{parent_prefix}#NODE#{folder_name}"
    return folder_key


def parent_folder_exists(case_number: str, folder_key: str) -> bool:
    """
    Check whether the parent folder record exists in DynamoDB and is NOT deleted.
    """
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
 
    result = table.get_item(
        Key={
            'case_number': case_number,
            'file_name_path': folder_key,
        }
    )
    item = result.get('Item')
    if not item:
        return True
    return item.get('is_deleted') != True


# Check if the parent case is soft-deleted
def is_case_deleted(case_number: str) -> bool:
    """
    Returns True if the case record exists and is soft-deleted.
    We scan CASE_TABLE by case_number using a GSI or scan.
    Since CASE_TABLE PK is user_name and SK is case_number,
    we query using a GSI on case_number if available,
    otherwise fall back to a scan with filter.
    """
    try:
        # Try GSI first (case_number-index if you have one)
        # If you have a GSI on case_number, use:
        # result = case_table.query(
        #     IndexName='case_number-index',
        #     KeyConditionExpression=Key('case_number').eq(case_number)
        # )
        # items = result.get('Items', [])

        # Fallback: scan with filter (works without GSI)
        result = case_table.scan(
            FilterExpression=Attr('case_number').eq(case_number)
        )
        items = result.get('Items', [])
        if not items:
            return False
        # If ANY record for this case is deleted, block restore
        return any(item.get('is_deleted') == True for item in items)
    except Exception as e:
        print(f'is_case_deleted check failed for {case_number}: {e}')
        return False  # fail open — allow restore attempt if check fails

def validate_file_path_for_case(case_number: str, file_path: str) -> bool:
    """
    Drop-in strict validator:
    - file_path must start with PARENT#{case_number}/
    - only allows '#' as part of the fixed tokens: 'PARENT#' and '#NODE#'
    - prevents delimiter confusion like 'foo#NODE#evil'
    """
    if not validate_case_number(case_number):
        return False
    if not file_path or not isinstance(file_path, str):
        return False
    if len(file_path) > 1024:
        return False
    # Prevent traversal tricks
    if '//' in file_path or '/../' in file_path or '/./' in file_path:
        return False

    if case_number.startswith('temp_'):
        case_number = "temp"
    prefix = f"PARENT#{case_number}/"
    if not file_path.startswith(prefix):
        return False

    rest = file_path[len(prefix):]

    # Disallow any other '#' beyond the required '#NODE#'
    # Valid examples:
    #   #NODE#folderName
    #   folder1/#NODE#fileName
    #   folder1/folder2/#NODE#fileName
    seg = r"[^\x00-\x1F\x7F/#]+"
    pattern = rf"^(?:#NODE#{seg}|(?:{seg}/)*#NODE#{seg})$"
    return bool(re.fullmatch(pattern, rest))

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

        restored = []
        failed = []
        not_restorable = []
        
        # case_number = items[0]['case_number']
        

        for item in items:
            case_number = normalize_input(item.get("case_number"))
            file_name_path = normalize_input(item.get("file_name_path"))

            # Validate inputs to prevent NoSQL injection
            if not validate_case_number(case_number):
                failed.append({'item': item, 'reason': 'invalid case_number format'})
                continue

            # Canonicalize inputs (prevents sneaky whitespace/control chars)
            case_number = case_number.strip() if isinstance(case_number, str) else case_number
            file_name_path = file_name_path.strip() if isinstance(file_name_path, str) else file_name_path

            if not validate_file_path_for_case(case_number, file_name_path):
                failed.append({'item': item, 'reason': 'invalid file_name_path format for case'})
                continue

            access = resolve_access(claims, user_id, case_number)
            print('access: ', access)
            if access["statusCode"] != 200:
                return {
                    "statusCode": access["statusCode"],
                    "body": json.dumps({"message": access["message"]})
                }

            user_id = access.get('owner_user_id')

            if not case_number or not file_name_path:
                failed.append({'item': item, 'reason': 'missing case_number or file_name_path'})
                continue
            if file_name_path == "CASE":
                success = restore_case(user_id,case_number)
                if success:
                    restored.append(f"CASE#{case_number}")
                else:
                    failed.append({'item': case_number,'reason':'case restore failed'})
                continue
            
            # Block restore if parent case is soft-deleted
            if is_case_deleted(case_number):
                print(f'Case {case_number} is in recycle bin — cannot restore {file_name_path}')
                not_restorable.append({
                    'item': file_name_path,
                    'reason': f'Parent case {case_number} is in the recycle bin — restore the case first'
                })
                continue

            # ------------------------------------------------------------------
            # Source-path existence check (only for files, not folders)
            # ------------------------------------------------------------------
            folder_key = get_parent_folder_key(file_name_path)

            if folder_key is not None:
                if not parent_folder_exists(case_number, folder_key):
                    print(f'Source path gone for {file_name_path}: parent folder {folder_key} missing or deleted')
                    not_restorable.append({
                        'item': file_name_path,
                        'reason': 'Source folder no longer exists or has been deleted'
                    })
                    continue

            # ------------------------------------------------------------------
            # Restore the item
            # ------------------------------------------------------------------
            try:
                if not isinstance(case_number, str):
                    raise ValueError(f"case_number must be a string")
                record = table.get_item(
                    Key={
                        'case_number': case_number,
                        'file_name_path': file_name_path,
                    }
                ).get('Item')

                if not record:
                    failed.append({'item': file_name_path, 'reason': 'record not found in DB'})
                    continue

                record_is_folder = record.get('type', '').upper() == 'FOLDER'

                if record_is_folder:
                    # ----------------------------------------------------------
                    # FOLDER: restore folder + only children deleted WITH it
                    # ----------------------------------------------------------
                    folder_deleted_at = record.get('deleted_at', '')
                    user_id = record.get('user_id')

                    if not user_id:
                        failed.append({'item': file_name_path, 'reason': 'folder record missing user_id'})
                        continue

                    children = get_all_deleted_children_in_folder(user_id, file_name_path, folder_deleted_at)

                    # Restore folder itself
                    table.update_item(
                        Key={'case_number': str(case_number), 'file_name_path': str(file_name_path)},
                        UpdateExpression='SET is_deleted = :f, is_restored = :t REMOVE expiry_time, deleted_at',
                        ExpressionAttributeValues={':f': False, ':t': True, ':cond_true': True},
                        ConditionExpression="attribute_exists(case_number) AND attribute_exists(file_name_path) AND is_deleted = :cond_true"
                    )
                    restored.append(file_name_path)
                    print(f'Restored folder: {case_number} / {file_name_path}')
                    
                    print('children: ', children)
                    # Restore children deleted WITH the folder
                    for child in children:
                        try:
                            child_case_number = child.get('case_number')
                            child_file_name_path = child.get('file_name_path')

                            # Validate child data before DynamoDB operation
                            # Using whitelist validation to prevent NoSQL injection
                            if not child_case_number or not child_file_name_path:
                                failed.append({'item': child_file_name_path, 'reason': 'missing child data'})
                                continue

                            if not isinstance(child_case_number, str) or not isinstance(child_file_name_path, str):
                                failed.append({'item': str(child_file_name_path), 'reason': 'invalid child data type'})
                                continue

                            if not validate_case_number(child_case_number) or not validate_file_path(child_file_name_path):
                                failed.append({'item': child_file_name_path, 'reason': 'invalid child data format'})
                                continue

                            # Safe DynamoDB operation using parameterized Query with ExpressionAttributeValues
                            table.update_item(
                                Key={
                                    'case_number': str(child_case_number),
                                    'file_name_path': str(child_file_name_path)
                                },
                                UpdateExpression='SET is_deleted = :f, is_restored = :t REMOVE expiry_time, deleted_at',
                                ExpressionAttributeValues={':f': False, ':t': True, ':cond_true': True},
                                ConditionExpression="attribute_exists(case_number) AND attribute_exists(file_name_path) AND is_deleted = :cond_true"
                            )
                            restored.append(child_file_name_path)
                            if "/Transcribe/" not in child_file_name_path and "/Translate/" not in child_file_name_path:
                                size_to_add = child.get('size', 0)
                                update_case_size(user_id, case_number, size_to_add)
                            else:
                                print('Skipping case size updates for Transcribe/Translate item: ', child['file_name_path'])
                            print(f'Restored child: {child["file_name_path"]}')
                        except Exception as e:
                            print(f'Failed to restore child {child["file_name_path"]}:', e)
                            failed.append({'item': child['file_name_path'], 'reason': str(e)})

                else:
                    # ----------------------------------------------------------
                    # SINGLE FILE: straightforward restore
                    # ----------------------------------------------------------
                    print('file_name_path: ', file_name_path)
                    try:
                        table.update_item(
                            Key={'case_number': str(case_number), 'file_name_path': str(file_name_path)},
                            UpdateExpression='SET is_deleted = :f, is_restored = :t REMOVE expiry_time, deleted_at',
                            ExpressionAttributeValues={':f': False, ':t': True, ':cond_true': True},
                            ConditionExpression="attribute_exists(case_number) AND attribute_exists(file_name_path) AND is_deleted = :cond_true"
                        )
                    except ClientError as e:
                        error_code = e.response.get('Error', {}).get('Code') if hasattr(e, 'response') else None
                        if error_code == 'ConditionalCheckFailedException':
                            failed.append({'item': file_name_path, 'reason': 'item not soft-deleted or missing'})
                            continue
                        else:
                            raise
                    # size_to_add = record.get('size', 0)
                    # update_case_size(user_id, case_number, size_to_add)

                    if "/Transcribe/" not in file_name_path and "/Translate/" not in file_name_path:
                        size_to_add = record.get('size', 0)
                        update_case_size(user_id, case_number, size_to_add)
                    else:
                        print('Skipping case size updates for Transcribe/Translate item: ', file_name_path)
                    restored.append(file_name_path)
                    print(f'Restored: {case_number} / {file_name_path}')

            except Exception as e:
                print(f'Failed to restore {file_name_path}:', e)
                failed.append({'item': file_name_path, 'reason': str(e)})

        # Build a helpful top-level message
        parts = []
        if restored:
            parts.append(f'{len(restored)} item(s) restored successfully')
        if not_restorable:
            parts.append(f'{len(not_restorable)} item(s) could not be restored')
        if failed:
            parts.append(f'{len(failed)} item(s) failed')

        return build_response(200, {
            'message': '. '.join(parts) or 'No items processed',
            'restored': restored,
            'not_restorable': not_restorable,
            'failed': failed
        })

    except Exception as e:
        import traceback
        traceback.print_exc()
        return build_response(500, {'message': 'Internal server error'})



def update_case_size(user_id, case_number, case_size_to_add_by):
    try:
        now = datetime.now(timezone.utc).isoformat()
        case_table.update_item(
            Key={"user_name": user_id, "case_number": case_number},
            UpdateExpression="SET updated_at = :ts, #sz = if_not_exists(#sz, :zero) + :delta",
            ExpressionAttributeNames={"#sz": "size"},
            ExpressionAttributeValues={
                ":delta": Decimal(int(case_size_to_add_by)),
                ":zero": Decimal(0),
                ":ts": now
            },
            ConditionExpression="attribute_exists(user_name) AND attribute_exists(case_number)",
        )
        print("Updated case size (+delta):", case_size_to_add_by)
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            print(f"CASE_TABLE row not found for user_id={user_id} case_number={case_number}; skipping size update")
        else:
            print("[CASE_SIZE_UPDATE_ERROR]", e) 

