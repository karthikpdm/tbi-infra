# import boto3
# import json
# import os

# def lambda_handler(event, context):

#     try:
#         aws_account_id = os.environ['AWS_ACCOUNT_ID']
#         dashboard_id = os.environ['QUICKSIGHT_DASHBOARD_ID']
#         user_arn = os.environ['QUICKSIGHT_USER_ARN']
#         session_lifetime = int(os.environ.get('SESSION_LIFETIME_MINUTES', 60))
#         # region = os.environ['AWS_REGION']
#         # AFTER — uses QuickSight home region us-east-1
#         # region = os.environ.get('QUICKSIGHT_REGION', os.environ['AWS_REGION'])
#         region = os.environ.get('QUICKSIGHT_REGION', 'us-east-1')

#         quicksight = boto3.client(
#             'quicksight',
#             region_name=region
#         )

#         response = quicksight.generate_embed_url_for_registered_user(
#             AwsAccountId=aws_account_id,
#             SessionLifetimeInMinutes=session_lifetime,
#             UserArn=user_arn,
#             ExperienceConfiguration={
#                 'Dashboard': {
#                     'InitialDashboardId': dashboard_id,
#                     'FeatureConfigurations': {
#                         'StatePersistence': {'Enabled': False},
#                         'Bookmarks': {'Enabled': False},
#                         'SharedView': {'Enabled': False}
#                     }
#                 }
#             }
#         )

#         return {
#             'statusCode': 200,
#             'headers': {
#                 'Access-Control-Allow-Origin': '*',
#                 'Content-Type': 'application/json'
#             },
#             'body': json.dumps({
#                 'embed_url': response['EmbedUrl']
#             })
#         }

#     except Exception as e:
#         return {
#             'statusCode': 500,
#             'headers': {
#                 'Access-Control-Allow-Origin': '*',
#                 'Content-Type': 'application/json'
#             },
#             'body': json.dumps({
#                 'error': str(e)
#             })
#         }







import boto3
import json
import os

def lambda_handler(event, context):

    try:
        aws_account_id = os.environ['AWS_ACCOUNT_ID']
        dashboard_id = os.environ['QUICKSIGHT_DASHBOARD_ID']
        user_arn = os.environ['QUICKSIGHT_USER_ARN']
        session_lifetime = int(os.environ.get('SESSION_LIFETIME_MINUTES', 60))
        region = os.environ['AWS_REGION']

        quicksight = boto3.client(
            'quicksight',
            region_name=region
        )

        response = quicksight.generate_embed_url_for_registered_user(
            AwsAccountId=aws_account_id,
            SessionLifetimeInMinutes=session_lifetime,
            UserArn=user_arn,
            ExperienceConfiguration={
                'Dashboard': {
                    'InitialDashboardId': dashboard_id,
                    'FeatureConfigurations': {
                        'StatePersistence': {'Enabled': False},
                        'Bookmarks': {'Enabled': False},
                        'SharedView': {'Enabled': False}
                    }
                }
            }
        )

        return {
            'statusCode': 200,
            'headers': {
                'Access-Control-Allow-Origin': '*',
                'Content-Type': 'application/json'
            },
            'body': json.dumps({
                'embed_url': response['EmbedUrl']
            })
        }

    except Exception as e:
        return {
            'statusCode': 500,
            'headers': {
                'Access-Control-Allow-Origin': '*',
                'Content-Type': 'application/json'
            },
            'body': json.dumps({
                'error': str(e)
            })
        }
