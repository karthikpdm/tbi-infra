import json
import boto3
import os
import logging
logger = logging.getLogger()

cognito = boto3.client("cognito-idp")


USER_POOL_ID = os.environ["USER_POOL_ID"]
DEFAULT_GROUP = os.environ.get("DEFAULT_SELF_SIGNUP_GROUP", "USER")


def lambda_handler(event, context):
    logger.info(f"Post SignUp Event: {event}")
    username = event["userName"]
    trigger = event["triggerSource"]

    if trigger == "PostConfirmation_ConfirmSignUp":
        cognito.admin_add_user_to_group(
            UserPoolId=USER_POOL_ID,
            Username=username,
            GroupName=DEFAULT_GROUP,
        )
    return event
    

