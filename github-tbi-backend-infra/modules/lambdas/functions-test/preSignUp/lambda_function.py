import json
import boto3
import os
import logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

client = boto3.client('cognito-idp')

USER_POOL_ID = os.environ['USER_POOL_ID']
ALLOWED_EMAIL_DOMAINS = os.environ['ALLOWED_EMAIL_DOMAINS']
AZURE_AD_PROVIDER = os.environ['AZURE_AD_PROVIDER']

def lambda_handler(event, context):
    print('Event: ', json.dumps(event))
    logger.info(f"Event: {json.dumps(event)}")
    event['response']['autoConfirmUser'] = True
    event['response']['autoVerifyEmail'] = True
    email = event['request']['userAttributes']['email']
    
    if not email:
        raise Exception("Email is required")
    
    domain = email.split("@")[-1].lower()
    
    allowed_domains = get_allowed_domains()
    
    logger.info(f"Allowed domains: {allowed_domains}")
    logger.info(f"Current user domain: {domain}")

    
    if domain not in allowed_domains:
        raise Exception("Signup is restricted to company email accounts only")
        
        
    if event["triggerSource"] == "PreSignUp_ExternalProvider":
        response = client.list_users(
            UserPoolId=USER_POOL_ID,
            Filter=f'email = "{email}"'
        )

        if not response.get("Users"):
            raise Exception(
                '"Please register using email/password before logging in with SSO"'
            )

        existing_user = response["Users"][0]["Username"]

        try:
            client.admin_link_provider_for_user(
                UserPoolId=USER_POOL_ID,
                DestinationUser={
                    "ProviderName": "Cognito",
                    "ProviderAttributeValue": existing_user
                },
                SourceUser={
                    "ProviderName": AZURE_AD_PROVIDER,
                    "ProviderAttributeName": "Cognito_Subject",
                    "ProviderAttributeValue": event["request"]["userAttributes"]["custom:azure_sub"]
                }
            )

        except Exception:
            logger.exception("Error linking federated user")
            raise

    return event



def get_allowed_domains():
    raw = ALLOWED_EMAIL_DOMAINS
    if not raw:
        return set()

    return {d.lower().strip() for d in raw.split(",") if d.strip()}


