import boto3
import urllib.parse
from decimal import Decimal
from botocore.exceptions import ClientError
import json
import os
import re
from datetime import datetime, timezone, timedelta
from boto3.dynamodb.conditions import Key, Attr

from urllib.parse import unquote_plus



s3 = boto3.client("s3")
dynamodb = boto3.resource("dynamodb")

CASE_TABLE = dynamodb.Table(os.environ.get("CASE_TABLE", ""))  
EVIDENCE_TABLE = dynamodb.Table(os.environ.get("EVIDENCE_TABLE", ""))
OBJECT_INDEX_TABLE = dynamodb.Table(os.environ.get("OBJECT_INDEX_TABLE", ""))  
RECEIVED_CASE_TABLE = dynamodb.Table(os.environ.get("RECEIVED_CASE_TABLE", ""))  



CHECKSUM_FIELDS = [
    "ChecksumCRC64NVME",
    "ChecksumCRC32",
    "ChecksumCRC32C",
    "ChecksumSHA1",
    "ChecksumSHA256",
]


def lambda_handler(event, context):
    print("S3 EVENT:", json.dumps(event))

    for record in event.get("Records", []):
        event_name = record["eventName"]
        print('event_name: ', event_name)
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])

        
        if "/Transcribe/" in key:
            print("[SKIP] Derived object — not evidence:", key)
            continue
        
        
        if key.endswith("/"):
            print("[SKIP] Folder marker:", key)
            continue


        bucket = record["s3"]["bucket"]["name"]
        if event_name.startswith("ObjectCreated"):
            size = record['s3']['object']['size']
            print("OBJECT:", key, "EVENT:", event_name)
            print('size: ', size)
            
            handle_evidence_event(bucket, key, size)
        elif event_name.startswith("ObjectRemoved"):
            handle_delete_evidence(key)
            print('delete event detected')
            
        
def check_if_object_exist_evidence_table(key):
    
    parts = key.split("/")
    file_name = parts[-1]
    folder_parts = parts[2:-1]
    folder_path = "/".join(folder_parts) + "/"
    file_name_path = f"PARENT#{folder_path}#NODE#{file_name}"
    case_number = parts[2]
    if case_number == "temp":
        case_number = f"temp_{parts[1]}"
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
    response = EVIDENCE_TABLE.get_item(
        Key={
            "case_number": case_number,
            "file_name_path": file_name_path
        }
    )
    print('existing in delete: ', response)

    item = response.get("Item")
    return bool(item), item, case_number, file_name_path

    
    
def handle_delete_evidence(key):
    
    is_object_exist, item, case_number, file_name_path = check_if_object_exist_evidence_table(key)
    
    print('is_object_exist: ', is_object_exist)
    
    
    if not is_object_exist:
        print("No evidence record found — ignoring delete")
        return
    
    
    evidence_type = item.get("type", "")
    is_already_deleted = item.get("is_deleted", False)
    
    
    # Ignore folder markers
    if evidence_type == "FOLDER":
        print("Folder delete — ignoring")
        return

    now = datetime.now(timezone.utc).isoformat()
    
    
    
    # DELETE TAMPERING (object removed but DB says it existed)
    if not is_already_deleted:
        print("DELETE TAMPERING DETECTED")
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")
        EVIDENCE_TABLE.update_item(
            Key={
                "case_number": case_number,
                "file_name_path": file_name_path
            },
            UpdateExpression="""
                SET is_tampered = :t,
                    tampered_at = :ts,
                    tamper_type = :tp
            """,
            ExpressionAttributeValues={
                ":t": True,
                ":ts": now,
                ":tp": "DELETE"
            }
        )

    return
    

def handle_evidence_event(bucket, key, size):
    
    checksum_value = None
    checksum_algorithm = None
    now = datetime.now(timezone.utc).isoformat()

    try:
        head = s3.head_object(Bucket=bucket, Key=key, ChecksumMode="ENABLED")
        print('head: ', (head))
    except ClientError as e:
        print("[EVIDENCE_HEAD_ERROR]", e)
        return
    
    
    for field in CHECKSUM_FIELDS:
        if field in head:
            checksum_value = head[field]
            checksum_algorithm = field.replace("Checksum", "")
            break

    metadata = head.get("Metadata", {})
    checksum = head.get('ChecksumSHA256', '')
    s3_object_version_id = head.get('VersionId', '')
    case_number = metadata.get("case_number")
    evidence_number = metadata.get("evidencenumber")
    description = metadata.get("description", "")
    user_name = metadata.get("user_name")
    user_id = metadata.get("user_id")
    email = metadata.get("email")
    user_role = metadata.get("user_role")
    
    
    parts = key.split("/")
    file_name = parts[-1]
    folder_parts = parts[2:-1]
    folder_path = "/".join(folder_parts) + "/"
    file_name_path = f"PARENT#{folder_path}#NODE#{file_name}"
    # if not case_number:
    case_number = parts[2]
    
    if case_number == "temp":
        case_number = f"temp_{parts[1]}"
    existing = EVIDENCE_TABLE.get_item(
        Key={
            "case_number": case_number,
            "file_name_path": file_name_path
        }
    )

    if existing.get("Item"):
        print('itemss: ', existing.get('Item', ''))
        item = existing.get('Item','')
        type = item.get('type', '')
        
        old_version = item.get('s3_object_version_id', '')
        print('old_version: ', old_version)
        if type != 'FOLDER' and old_version and old_version != s3_object_version_id:
            print("EVIDENCE OVERWRITTEN")

            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")

            EVIDENCE_TABLE.update_item(
                Key={
                    "case_number": case_number,
                    "file_name_path": file_name_path
                },
                UpdateExpression="""
                    SET is_tampered = :t,
                        tampered_at = :ts,
                        tampered_version_id = :vid,
                        tampered_checksum = :chk,
                        tampered_checksum_algorithm = :chktp,
                        tamper_type = :tp
                """,
                ExpressionAttributeValues={
                    ":t": True,
                    ":ts": now,
                    ":vid": s3_object_version_id,
                    ":chk": checksum_value,
                    ":chktp": checksum_algorithm,
                    ":tp": "REPLACE"
                    
                }
            )


        return
        

    
    decoded_key = unquote_plus(key)
    filename = decoded_key.split("/")[-1]
    
    _, ext = os.path.splitext(filename)
    extension = ext.lower().lstrip(".")
    print('extension: ', extension)
    
    owner_user_id = key.split('/')[1]
    
    item = {
        "case_number": f"{case_number}",
        "file_name_path": f"PARENT#{folder_path}#NODE#{file_name}",
        "s3_key": key,
        "evidence_number": evidence_number or "",
        "description": (description or "").lower(),
        "user_name": user_name,
        "user_id": user_id,
        "email": email,
        "user_role": user_role,
        "owner_user": owner_user_id,
        "type": "FILE",
        "file_type": extension or "unknown",
        "size": Decimal(int(size)),
        "name": file_name,
        "created_at": now,
        "last_modified": now,
        "modified_by": user_name,
        "modified_by_email": email,
        "modified_by_role": user_role,
        "checksum": checksum_value,
        "checksum_algorithm": checksum_algorithm,
        "s3_object_version_id": s3_object_version_id,
        "is_deleted": False
    }

    print("WRITING EVIDENCE:", item)

    try:
        # Prevent duplicate inserts
        EVIDENCE_TABLE.put_item(
            Item=item,
            ConditionExpression="attribute_not_exists(case_number) AND attribute_not_exists(file_name_path)"
        )
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            print("Evidence already indexed (duplicate S3 event).")
        else:
            print("[EVIDENCE_PUT_ERROR]", e)
            return

    # Safe case size update
    if case_number and case_number.startswith("temp"):
        print("Temp upload — skipping CASE_TABLE size update")
        return
    
    # update case size for this user id and case number
    user_id = key.split('/')[1]
    try:
        
        now = datetime.now(timezone.utc).isoformat()
        CASE_TABLE.update_item(
            Key={"user_name": user_id, "case_number": case_number},
            UpdateExpression="SET updated_at = :ts, #sz = if_not_exists(#sz, :zero) + :delta",
            ExpressionAttributeNames={"#sz": "size"},
            ExpressionAttributeValues={
                ":delta": Decimal(int(size)),
                ":zero": Decimal(0),
                ":ts": now
            },
            ConditionExpression="attribute_exists(user_name) AND attribute_exists(case_number)",
        )
        print("Updated case size (+delta):", size)
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            print(f"CASE_TABLE row not found for user_id={user_id} case_number={case_number}; skipping size update")
        else:
            print("[CASE_SIZE_UPDATE_ERROR]", e)
