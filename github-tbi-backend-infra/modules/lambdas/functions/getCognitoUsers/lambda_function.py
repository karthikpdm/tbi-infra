import json
import boto3
import os

cognito = boto3.client("cognito-idp")
user_pool_id = os.environ['USER_POOL_ID']
ADMIN_ROLE_NAME = os.environ['ADMIN_ROLE_NAME']
AGENT_ROLE_NAME = os.environ['AGENT_ROLE_NAME']

def lambda_handler(event, context):
    print('event: ', json.dumps(event))
    response = cognito.list_users(
        UserPoolId=user_pool_id
    )
    
    final_users = []
    
    users = response["Users"]
    print('users: ', users)
    print('length of final_users: ', len(users))

    for user in users:
        attributes = {attr["Name"]: attr["Value"] for attr in user.get("Attributes", [])}
        print('attributes: ', attributes)
        email = attributes.get("email")
        user_id = attributes.get("sub")
        email_verified = attributes.get("email_verified") == "true"
        identities = attributes.get("identities")
        user_status = user.get("UserStatus")
        # if user_status == 'EXTERNAL_PROVIDER':
            
        user_role = attributes.get('custom:roles', '')
        # user_name = attributes.get('given_name', '') + ' ' + attributes.get('family_name', '')
        user_name = attributes.get('name', '')
        print('user_name: ', user_name)
        print('user_role: ', user_role)
        # if user_role:
        #     user_role = json.loads(user_role)[0]
        
        if user_role:
            # role from custom attribute
            user_role = json.loads(user_role)[0]
        else:
            user_role = resolve_role_from_groups(user["Username"])

        print('user_role: ', user_role)
        # user_name = user.get('Username', '')
        
        # for obj in user.get('Attributes', []):
        #     if obj.get('Name') == 'email':
        #         email = obj.get('Value')
                
        #     if obj.get('Name') == 'email_verified':
        #         if obj.get('Value') == 'true':
        #             final_users.append({'user_name': user_name, 'email': email})
        #             break;
        
        
        if email and (
            email_verified or
            user_status == "EXTERNAL_PROVIDER" or
            identities is not None
        ):
        # if user_status == "EXTERNAL_PROVIDER" and (user_role == ADMIN_ROLE_NAME or user_role == AGENT_ROLE_NAME):
            final_users.append({
                "name": user_name,               
                "email": email,
                # "provider": "AZURE_AD" if identities else "COGNITO",
                "user_role": user_role,
                "user_name": user_id
            })

        
                    
    print('length of final_users: ', len(final_users))
    print('final_users: ', json.dumps(final_users))

    return {
        "statusCode": 200,
        "body": json.dumps(final_users)
    }


def resolve_role_from_groups(username):
    try:
        resp = cognito.admin_list_groups_for_user(
            UserPoolId=user_pool_id,
            Username=username
        )
        groups = [g["GroupName"] for g in resp.get("Groups", [])]

        if ADMIN_ROLE_NAME in groups:
            return ADMIN_ROLE_NAME
        if AGENT_ROLE_NAME in groups:
            return AGENT_ROLE_NAME

        return ""  # no role
    except Exception as e:
        print("Error fetching groups:", str(e))
        return ""



