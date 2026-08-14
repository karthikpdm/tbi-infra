import json
import os
import boto3
import time
import traceback
import re
# ============================
# AWS CLIENTS
# ============================
ses = boto3.client("ses")
dynamodb = boto3.resource("dynamodb")


SAFE_EMAIL_RE = re.compile(r"^[A-Za-z0-9@._+-]{3,254}$")
SAFE_CASE_RE  = re.compile(r"^\d{4}-\d{7}$")
# SAFE_URL_RE   = re.compile(r"^https://[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+$")
SAFE_URL_RE = re.compile(
  r"^https://[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+$"
)

EMAIL_PK_PREFIX = "EMAIL#"
CASE_SK_PREFIX  = "CASE#"

def strip_controls(s: str) -> str:
    return re.sub(r"[\x00-\x1F\x7F]", "", s)

def safe_email(value: str) -> str | None:
    if not value:
        return None
    s = strip_controls(value.strip().lower())
    return s if SAFE_EMAIL_RE.fullmatch(s) else None

def safe_case_number(value: str) -> str | None:
    if not value:
        return None
    s = strip_controls(value.strip())
    return s if SAFE_CASE_RE.fullmatch(s) else None

def safe_url(value: str) -> str | None:
    if not value:
        return None
    s = strip_controls(value.strip())
    return s if SAFE_URL_RE.fullmatch(s) else None

def safe_name(value: str, max_len: int = 128) -> str | None:
    if not value:
        return None
    return strip_controls(value.strip())[:max_len]

def build_share_pk(email: str) -> str:
    return EMAIL_PK_PREFIX + email


def build_share_sk(case_number: str) -> str:
    return CASE_SK_PREFIX + case_number


# ============================
# ENVIRONMENT VARIABLES
# ============================
SENDER_EMAIL         = os.environ["SENDER_EMAIL"]
EXTERNAL_SHARE_TABLE = dynamodb.Table(os.environ["EXTERNAL_SHARE_TABLE"])

# How long the share is valid — change this env var anytime (in minutes)
# Default: 5 minutes for testing. Set to e.g. 10080 for 7 days.
SHARE_EXPIRY_MINUTES = int(os.environ.get("SHARE_EXPIRY_MINUTES"))


def get_claims(event):
    authorizer = event.get("requestContext", {}).get("authorizer", {})
    claims = authorizer.get("jwt", {}).get("claims")
    if not claims:
        claims = authorizer.get("claims")
    return claims or {}


def resolve_display_name_from_claims(claims: dict) -> str:
    if not claims:
        return "Unknown"
    name = claims.get("name")
    if name:
        return name.strip()
    given  = claims.get("given_name", "").strip()
    family = claims.get("family_name", "").strip()
    full_name = f"{given} {family}".strip()
    if full_name:
        return full_name
    return claims.get("email", "Unknown")


def lambda_handler(event, context):
    print("event", event)
    try:
        body = json.loads(event.get("body", "{}"))

        case_number  = body.get("case_number")
        email        = body.get("email")
        wrapped_url  = body.get("wrapped_url")
        case_title   = body.get("case_title", "")
        case_agents  = body.get("case_agents", "")
        jurisdiction = body.get("jurisdiction", [])
        owner        = body.get("owner", "Unknown")

        if not all([case_number, email, wrapped_url]):
            return response(400, {"error": "Missing required fields"})

        email       = safe_email(email)
        case_number = safe_case_number(case_number)
        wrapped_url = safe_url(wrapped_url)
        owner       = safe_name(owner)

        if not all([email, case_number, wrapped_url]):
            return response(400, {"error": "Invalid email, case number, or URL"})

        claims     = get_claims(event)
        owner_name = safe_name(resolve_display_name_from_claims(claims))
        print(f"Sharing case {case_number} with {email} by {owner_name}")

        # =====================================================
        # 🔐 STORE AUTHORIZATION RECORD WITH EXPIRY
        # =====================================================
        now        = int(time.time())
        expires_at = now + (SHARE_EXPIRY_MINUTES * 60)
        user_id = claims.get("sub") or claims.get("cognito:username")
        share_item = {
            "pk":          build_share_pk(email),
            "sk":          build_share_sk(case_number),
            "case_number": case_number,
            "shared_by":   user_id,
            "wrapped_url": wrapped_url,
            "created_at":  now,
            "expires_at":  expires_at,
        }

        
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")

        EXTERNAL_SHARE_TABLE.put_item(Item=share_item)

        print(f"Share record stored. Expires at {expires_at} (in {SHARE_EXPIRY_MINUTES} mins)")

        # =====================================================
        # 📧 SEND EMAIL
        # =====================================================
        send_email(
            recipient_email=email,
            case_number=case_number,
            link=wrapped_url,
            case_title=case_title,
            case_agents=case_agents,
            jurisdiction=jurisdiction,
            owner_name=owner_name,
            expiry_minutes=SHARE_EXPIRY_MINUTES,
        )

        return response(200, {"message": "Case shared successfully"})

    except Exception as e:
        print("ERROR:", str(e))
        traceback.print_exc()
        return response(500, {"error": str(e)})


def send_email(recipient_email, case_number, link,
               case_title="", case_agents="", jurisdiction=[],
               owner_name="", expiry_minutes=5):

    jurisdiction_text = ", ".join(jurisdiction) if isinstance(jurisdiction, list) else str(jurisdiction)

    # Human-readable expiry label
    if expiry_minutes < 60:
        expiry_label = f"{expiry_minutes} minute{'s' if expiry_minutes != 1 else ''}"
    elif expiry_minutes < 1440:
        hours = expiry_minutes // 60
        expiry_label = f"{hours} hour{'s' if hours != 1 else ''}"
    else:
        days = expiry_minutes // 1440
        expiry_label = f"{days} day{'s' if days != 1 else ''}"

    case_info_html = ""
    if case_title or case_agents or jurisdiction_text:
        case_info_html = f"""
        <div style="background-color:#f9fafb;padding:20px;border-radius:8px;margin:25px 0;border-left:4px solid #2563eb;">
            <h3 style="color:#1e3a8a;margin-top:0;font-size:16px;">Case Information</h3>
            <p><strong>Case Number:</strong> {case_number}</p>
            {f'<p><strong>Title:</strong> {case_title}</p>' if case_title else ''}
            {f'<p><strong>Agents:</strong> {case_agents}</p>' if case_agents else ''}
            {f'<p><strong>Jurisdiction:</strong> {jurisdiction_text}</p>' if jurisdiction_text else ''}
            <p><strong>Shared By:</strong> {owner_name}</p>
        </div>
        """

    ses.send_email(
        Source=SENDER_EMAIL,
        Destination={"ToAddresses": [recipient_email]},
        Message={
            "Subject": {"Data": f"Secure Access to Case {case_number}"},
            "Body": {
                "Html": {
                    "Data": f"""
<html>
<body style="font-family:Arial,sans-serif;line-height:1.6;">
  <div style="max-width:600px;margin:0 auto;padding:20px;">
    <h2 style="color:#1e3a8a;">Case Access Notification</h2>
    <p>Dear {recipient_email},</p>
    <p>You have been granted secure access to case files by <strong>{owner_name}</strong>.
    Please review the details below and use the provided link to access the materials.</p>
    {case_info_html}
    <div style="text-align:center;margin:30px 0;">
      <a href="{link}"
         style="background:#1e3a8a;color:white;padding:14px 32px;
                text-decoration:none;border-radius:6px;font-weight:bold;">
        Access Case Files
      </a>
    </div>
    <p style="font-size:13px;color:#b45309;background:#fffbeb;padding:10px 14px;border-radius:6px;border-left:3px solid #b45309;">
      ⚠️ This link is valid for <strong>{expiry_label}</strong> only. After that, access will be revoked.
    </p>
    <p style="font-size:12px;color:#555;">
      This link requires verification of your email address before access is granted.
      If you believe you have received this message in error, please disregard it.
    </p>
    <p style="margin-top:30px;">Sincerely,<br>{owner_name}</p>
  </div>
</body>
</html>
                    """
                }
            }
        }
    )
    print(f"Email sent to {recipient_email} with expiry of {expiry_label}")


def response(status, body):
    return {
        "statusCode": status,
        "headers": {
            "Access-Control-Allow-Origin":  "*",
            "Access-Control-Allow-Headers": "Content-Type,Authorization",
            "Access-Control-Allow-Methods": "POST,OPTIONS",
            "Content-Type": "application/json"
        },
        "body": json.dumps(body)
    }
