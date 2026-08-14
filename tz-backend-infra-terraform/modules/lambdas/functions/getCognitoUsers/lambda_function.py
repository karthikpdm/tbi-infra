import json
import boto3
import os

cognito = boto3.client("cognito-idp")
user_pool_id = os.environ['USER_POOL_ID']
ADMIN_ROLE_NAME = os.environ['ADMIN_ROLE_NAME']
AGENT_ROLE_NAME = os.environ['AGENT_ROLE_NAME']


def lambda_handler(event, context):
    print('event: ', json.dumps(event))

    # --- Security fix (AUTHZ-01 / F-2): only DEM-Administrator may list all users ---
    caller_role = get_caller_role(event)
    print('caller_role: ', caller_role)
    if caller_role != ADMIN_ROLE_NAME:
        return {
            "statusCode": 403,
            "body": json.dumps({"message": "Access denied"})
        }
    # --- end security fix ---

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


def get_caller_role(event):
    """Reads the ROLE OF THE PERSON CALLING this API (from their JWT claims,
    already verified by the Cognito authorizer) -- NOT the role of any user
    being listed from the user pool. This is the check that was missing."""
    try:
        print('-----------before')
        claims = event["requestContext"]["authorizer"]['jwt']["claims"]
        raw_role = claims.get("custom:roles", "")
        print('raw_role: ', raw_role)
        if not raw_role:
            return ""
        try:
            parsed = json.loads(raw_role)
            return parsed[0] if isinstance(parsed, list) else parsed
        except (json.JSONDecodeError, TypeError):
            return raw_role
    except (KeyError, TypeError):
        print("Could not read caller claims from event")
        return ""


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
