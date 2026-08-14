import json
import boto3
from boto3.dynamodb.conditions import Key, Attr
import os
from decimal import Decimal
import base64

EVIDENCE_TABLE = os.environ['EVIDENCE_TABLE']
dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(EVIDENCE_TABLE)

class DecimalEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, Decimal):
            return int(obj) if obj % 1 == 0 else float(obj)
        return super().default(obj)

def build_response(status_code, body):
    return {
        'statusCode': status_code,
        'body': json.dumps(body, cls=DecimalEncoder)
    }

def lambda_handler(event, context):
    print('Event:', json.dumps(event))

    method = event.get('requestContext', {}).get('http', {}).get('method', '')
    if method == 'OPTIONS':
        return build_response(200, {})

    try:
        # Get user_id from Cognito authorizer
        claims = (
            event.get('requestContext', {})
                 .get('authorizer', {})
                 .get('jwt', {})
                 .get('claims', {})
        )
        user_id = claims.get('sub')

        if not user_id:
            # Fallback: decode JWT
            auth_header = event.get('headers', {}).get('authorization', '')
            token = auth_header.replace('Bearer ', '')
            payload = token.split('.')[1]
            padded = payload + '=' * (-len(payload) % 4)
            decoded = json.loads(base64.urlsafe_b64decode(padded))
            user_id = decoded.get('sub')

        if not user_id:
            return build_response(401, {'message': 'Unauthorized'})

        print('user_id:', user_id)

        # Query GSI by user_id, filter only deleted items
        response = table.query(
            IndexName='AccessByOwnerId',
            KeyConditionExpression=Key('owner_user').eq(user_id),
            FilterExpression=Attr('is_deleted').eq(True)
        )
         
        all_deleted_items = response.get('Items', [])
        deleted_paths = {item['file_name_path'] for item in all_deleted_items}
         
        def get_parent_folder_key(file_name_path):
            """Returns parent folder's file_name_path if item is inside a folder, else None."""
            if not file_name_path.startswith('PARENT#'):
                return None
            first_slash = file_name_path.find('/')
            if first_slash == -1:
                return None
            after_prefix = file_name_path[first_slash + 1:]
            parent_prefix = file_name_path[:first_slash + 1]
            if after_prefix.startswith('#NODE#'):
                return None  # file is at case root, no parent folder
            next_slash = after_prefix.find('/')
            if next_slash == -1:
                return None
            folder_name = after_prefix[:next_slash]
            return f"{parent_prefix}#NODE#{folder_name}"
         
        # Only show items whose parent folder is NOT in the deleted list
        visible_items = []
        for item in all_deleted_items:
            parent_key = get_parent_folder_key(item['file_name_path'])
            if parent_key and parent_key in deleted_paths:
                # Find the parent folder item
                parent_item = next((i for i in all_deleted_items if i['file_name_path'] == parent_key), None)
                
                if parent_item:
                    child_deleted_at = item.get('deleted_at', '')
                    parent_deleted_at = parent_item.get('deleted_at', '')
                    
                    if child_deleted_at and parent_deleted_at and child_deleted_at < parent_deleted_at:
                        # Child was deleted BEFORE folder — show it independently
                        visible_items.append(item)
                        continue
                
                # Parent folder was deleted first or same time — hide child, folder represents it
                continue
            
            visible_items.append(item)
         
        print('Total deleted:', len(all_deleted_items), '| Visible in recycle bin:', len(visible_items))
        return build_response(200, visible_items)

    except Exception as e:
        print('Exception occurred:', e)
        import traceback
        traceback.print_exc()
        return build_response(500, {'message': 'Something went wrong'})
