import json
import boto3
import os
import random
import time
import secrets
import re
from decimal import Decimal
from boto3.dynamodb.conditions import Key, Attr

dynamodb = boto3.resource('dynamodb')
ses = boto3.client('ses')

OTP_TABLE = os.environ.get('OTP_TABLE_NAME')
SESSION_TABLE = os.environ.get('SESSION_TABLE_NAME')
SENDER_EMAIL = os.environ.get('SENDER_EMAIL')

EMAIL_PK_PREFIX = "EMAIL#"
CASE_SK_PREFIX = "CASE#"

def build_share_pk(email: str) -> str:
    return EMAIL_PK_PREFIX + email

def build_share_sk(case_number: str) -> str:
    return CASE_SK_PREFIX + case_number

EXTERNAL_SHARE_TABLE = dynamodb.Table(os.environ["EXTERNAL_SHARE_TABLE"])

OTP_EXPIRY_MINUTES = 10
SESSION_EXPIRY_MINUTES = 30

CORS_HEADERS = {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type,Authorization',
    'Access-Control-Allow-Methods': 'POST, OPTIONS'
}

SAFE_KEY_RE  = re.compile(r"^[A-Za-z0-9@._+-]{1,254}$")
SAFE_CASE_RE = re.compile(r"^\d{4}-\d{7}$")

def sanitize_email(value) -> str | None:
    if not isinstance(value, str):
        return None
    value = value.strip().lower()
    return value if SAFE_KEY_RE.fullmatch(value) else None

def sanitize_case_number(value) -> str | None:
    if not isinstance(value, str):
        return None
    value = value.strip()
    return value if SAFE_CASE_RE.fullmatch(value) else None


def lambda_handler(event, context):
    print("Event:", json.dumps(event))

    if event.get('requestContext', {}).get('http', {}).get('method') == 'OPTIONS':
        return {'statusCode': 200, 'headers': CORS_HEADERS, 'body': ''}

    path = event.get('rawPath') or event.get('requestContext', {}).get('http', {}).get('path', '')
    print(f"Path: {path}")

    try:
        if path.endswith('/send-otp'):
            return handle_send_otp(event)
        elif path.endswith('/verify-otp'):
            return handle_verify_otp(event)
        else:
            return {'statusCode': 404, 'headers': CORS_HEADERS, 'body': json.dumps({'message': 'Not found'})}
    except Exception as e:
        print("Error:", str(e))
        import traceback
        traceback.print_exc()
        return {'statusCode': 500, 'headers': CORS_HEADERS, 'body': json.dumps({'message': 'Internal server error'})}


# ─────────────────────────────────────────────────────────────────────────────
# HELPER: extract case number from prefix
# ─────────────────────────────────────────────────────────────────────────────
def extract_case_number_from_prefix(prefix: str):
    match = re.search(r'(\d{4}-\d{7})', prefix)
    return match.group(1) if match else None


# ─────────────────────────────────────────────────────────────────────────────
# HELPER: validate share exists and not expired
# ─────────────────────────────────────────────────────────────────────────────
def validate_share(email: str, prefix: str):
    case_number = extract_case_number_from_prefix(prefix)
    case_number = sanitize_case_number(case_number)
    safe_email  = sanitize_email(email)
    if not case_number or not safe_email:
        return None, {
            'statusCode': 400,
            'headers': CORS_HEADERS,
            'body': json.dumps({'message': 'Invalid or missing case number in prefix'})
        }

    # nosec python-no-sql-injection-ide
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
    share = EXTERNAL_SHARE_TABLE.get_item(
        Key={
            "pk": build_share_pk(safe_email),
            "sk": build_share_sk(case_number)
        }
    )

    if "Item" not in share:
        return None, {
            'statusCode': 403,
            'headers': CORS_HEADERS,
            'body': json.dumps({'message': 'Access denied — no share record found'})
        }

    share_item = share["Item"]
    expires_at = share_item.get("expires_at")

    if expires_at and int(time.time()) > int(expires_at):
        print(f"Share expired for {email} on case {case_number}")
        return None, {
            'statusCode': 403,
            'headers': CORS_HEADERS,
            'body': json.dumps({'message': 'Share link has expired. Please request a new link from the case owner.'})
        }

    return share_item, None


# ─────────────────────────────────────────────────────────────────────────────
# SEND OTP
# ─────────────────────────────────────────────────────────────────────────────
def handle_send_otp(event):
    try:
        body = json.loads(event.get('body', '{}'))
        raw_email = body.get('email', '')
        email = sanitize_email(raw_email)

        if not email:
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'Invalid email'})
            }

        prefix = body.get('prefix', '').strip()


        # ── Block OTP if share is expired or not found ─────────────────────
        if prefix:
            _, err = validate_share(email, prefix)
            if err:
                return err
        # ──────────────────────────────────────────────────────────────────

        # ── Rate limit: max 3 OTPs per 15 minutes per email ───────────────
        table = dynamodb.Table(OTP_TABLE)
        window_start = Decimal(str(time.time() - 900))

        recent = table.scan(
            FilterExpression=Attr('email').eq(email) & Attr('createdAt').gt(window_start)
        )
        if recent['Count'] >= 3:
            return {
                'statusCode': 429,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'Too many attempts. Please wait 15 minutes.'})
            }
        # ──────────────────────────────────────────────────────────────────

        otp = str(random.randint(100000, 999999))
        session_id = secrets.token_urlsafe(32)
        expiry_timestamp = int(time.time()) + (OTP_EXPIRY_MINUTES * 60)

        if not isinstance(session_id, str):
            raise ValueError(f"session_id must be a string")
        table.put_item(Item={
            'sessionId': session_id,
            'email': email,
            'otp': otp,
            'attempts': Decimal('0'),
            'createdAt': Decimal(str(time.time())),
            'expiresAt': Decimal(str(expiry_timestamp)),
            'verified': False
        })

        ses.send_email(
            Source=SENDER_EMAIL,
            Destination={'ToAddresses': [email]},
            Message={
                'Subject': {'Data': 'Your Secure Access Verification Code', 'Charset': 'UTF-8'},
                'Body': {
                    'Text': {
                        'Data': f'Your verification code is: {otp}\n\nThis code will expire in {OTP_EXPIRY_MINUTES} minutes.\n\nDo not share this code with anyone.',
                        'Charset': 'UTF-8'
                    },
                    'Html': {
                        'Data': f'''<!DOCTYPE html>
<html>
<head>
  <style>
    body {{ font-family: Arial, sans-serif; line-height: 1.6; color: #333; }}
    .container {{ max-width: 600px; margin: 0 auto; padding: 20px; }}
    .otp-box {{ background: #f3f4f6; border-radius: 8px; padding: 20px; text-align: center; margin: 20px 0; }}
    .otp-code {{ font-size: 32px; font-weight: bold; letter-spacing: 8px; color: #2563eb; }}
    .footer {{ color: #6b7280; font-size: 12px; margin-top: 20px; }}
  </style>
</head>
<body>
  <div class="container">
    <h2>Secure Access Verification</h2>
    <p>Your verification code is:</p>
    <div class="otp-box"><div class="otp-code">{otp}</div></div>
    <p>This code will expire in <strong>{OTP_EXPIRY_MINUTES} minutes</strong>.</p>
    <p>If you did not request this code, please ignore this email.</p>
    <div class="footer"><p><strong>Security Notice:</strong> Do not share this code with anyone.</p></div>
  </div>
</body>
</html>''',
                        'Charset': 'UTF-8'
                    }
                }
            }
        )

        return {
            'statusCode': 200,
            'headers': CORS_HEADERS,
            'body': json.dumps({'sessionId': session_id, 'message': f'Verification code sent to {email}'})
        }

    except Exception as e:
        print("Error in send_otp:", str(e))
        import traceback
        traceback.print_exc()
        return {
            'statusCode': 500,
            'headers': CORS_HEADERS,
            'body': json.dumps({'message': 'Failed to send OTP'})
        }


# ─────────────────────────────────────────────────────────────────────────────
# VERIFY OTP
# ─────────────────────────────────────────────────────────────────────────────
def handle_verify_otp(event):
    try:
        body = json.loads(event.get('body', '{}'))
        raw_email = body.get('email', '')
        email = sanitize_email(raw_email)

        if not email:
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'Invalid email'})
            }

        otp = body.get('otp', '').strip()
        session_id = body.get('sessionId', '').strip()
        prefix = body.get('prefix', '').strip()

        if not all([email, otp, session_id]):
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'Email, OTP, and session ID are required'})
            }

        # ── Re-check share expiry at verify time ──────────────────────────
        if prefix:
            _, err = validate_share(email, prefix)
            if err:
                return err
        # ──────────────────────────────────────────────────────────────────

        table = dynamodb.Table(OTP_TABLE)
        if not isinstance(session_id, str):
            raise ValueError(f"case_number must be a string")
        response = table.get_item(Key={'sessionId': session_id})

        if 'Item' not in response:
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'Invalid session'})
            }

        item = response['Item']

        if item.get('verified'):
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'OTP already used'})
            }

        if int(time.time()) > int(item['expiresAt']):
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'OTP expired'})
            }

        if item['email'] != email:
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'Email mismatch'})
            }

        # ── Attempt limit check ───────────────────────────────────────────
        attempts = int(item.get('attempts', 0))
        if attempts >= 3:
            return {
                'statusCode': 429,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': 'Too many failed attempts. Request a new code.'})
            }

        if item['otp'] != otp:
            table.update_item(
                Key={'sessionId': session_id},
                UpdateExpression='SET attempts = if_not_exists(attempts, :zero) + :inc',
                ExpressionAttributeValues={':zero': Decimal('0'), ':inc': Decimal('1')}
            )
            remaining = 2 - attempts
            return {
                'statusCode': 400,
                'headers': CORS_HEADERS,
                'body': json.dumps({'message': f'Invalid OTP. {remaining} attempts remaining.'})
            }
        # ─────────────────────────────────────────────────────────────────

        # ── Mark OTP as verified ──────────────────────────────────────────
        table.update_item(
            Key={'sessionId': session_id},
            UpdateExpression='SET verified = :v',
            ExpressionAttributeValues={':v': True}
        )

        # ── Create session token — store prefix for scope binding ─────────
        access_token = secrets.token_urlsafe(32)
        session_expiry = int(time.time()) + (SESSION_EXPIRY_MINUTES * 60)
        raw_case_number = extract_case_number_from_prefix(prefix) if prefix else None
        case_number = sanitize_case_number(raw_case_number) or ''

        session_table = dynamodb.Table(SESSION_TABLE)
        session_table.put_item(Item={
            'accessToken': access_token,
            'email': email,
            'prefix': prefix,                          # ← authorized prefix
            'case_number': case_number or '',          # ← authorized case number
            'createdAt': Decimal(str(time.time())),
            'expiresAt': Decimal(str(session_expiry)),
            'userType': 'external'
        })
        # ─────────────────────────────────────────────────────────────────

        print(f"OTP verified for {email}, session created for case {case_number}")
        return {
            'statusCode': 200,
            'headers': CORS_HEADERS,
            'body': json.dumps({
                'accessToken': access_token,
                'expiresIn': SESSION_EXPIRY_MINUTES * 60,
                'email': email,
                'message': 'OTP verified successfully'
            })
        }

    except Exception as e:
        print("Error in verify_otp:", str(e))
        import traceback
        traceback.print_exc()
        return {
            'statusCode': 500,
            'headers': CORS_HEADERS,
            'body': json.dumps({'message': 'Failed to verify OTP'})
        }
