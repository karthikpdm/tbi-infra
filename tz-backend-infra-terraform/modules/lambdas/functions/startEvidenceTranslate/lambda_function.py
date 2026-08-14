import os
import json
import re
import hashlib
from io import BytesIO
from datetime import datetime, timezone

import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError

from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfbase.cidfonts import UnicodeCIDFont
from reportlab.platypus import Paragraph
from reportlab.lib.styles import ParagraphStyle

from xml.sax.saxutils import escape as xml_escape

SAFE_CASE_RE = re.compile(r"[^A-Za-z0-9_-]")

def sanitize_case_number(case_number: str) -> str:
    case_number = (case_number or "")
    case_number = re.sub(r"[\x00-\x1F\x7F]", "", case_number)
    case_number = SAFE_CASE_RE.sub("_", case_number)
    return case_number[:64] or "case"
# ---------------- Fonts (Layer) ----------------

FONT_DIR = "/opt/python/fonts"   # ✅ LAYER PATH
_FONTS_READY = False

pdfmetrics.registerFont(
    TTFont("NotoThai", "NotoSansThai-Regular.ttf")
)

def ensure_fonts_registered():
    global _FONTS_READY
    if _FONTS_READY:
        return

    try:
        pdfmetrics.registerFont(TTFont("NotoSans", os.path.join(FONT_DIR, "NotoSans-Regular.ttf")))
        pdfmetrics.registerFont(TTFont("NotoSansDeva", os.path.join(FONT_DIR, "NotoSansDevanagari-Regular.ttf")))
        pdfmetrics.registerFont(TTFont("NotoSansArabic", os.path.join(FONT_DIR, "NotoSansArabic-Regular.ttf")))
        pdfmetrics.registerFont(TTFont("NotoSansHebrew", os.path.join(FONT_DIR, "NotoSansHebrew-Regular.ttf")))
        pdfmetrics.registerFont(TTFont("NotoSansThai", os.path.join(FONT_DIR, "NotoSansThai-Regular.ttf")))
        pdfmetrics.registerFont(TTFont("NotoSansCherokee", os.path.join(FONT_DIR, "NotoSansCherokee-Regular.ttf")))
    except Exception as e:
        print("[FONT_LAYER_LOAD_WARNING]", str(e))

    # Built-in CID fonts (no files)
    try:
        pdfmetrics.registerFont(UnicodeCIDFont("STSong-Light"))        # Chinese (Simplified)
        pdfmetrics.registerFont(UnicodeCIDFont("MSung-Light"))         # Chinese (Traditional)
        pdfmetrics.registerFont(UnicodeCIDFont("HeiseiMin-W3"))        # Japanese
        pdfmetrics.registerFont(UnicodeCIDFont("HYSMyeongJo-Medium"))  # Korean
    except Exception as e:
        print("[CID_FONT_REGISTER_WARNING]", str(e))

    _FONTS_READY = True


def font_for_lang(lang_code: str) -> str:
    lc = (lang_code or "en").lower()

    if lc in ("hi", "mr", "ne"):
        return "NotoSansDeva"
    if lc in ("ar", "ur", "fa"):
        return "NotoSansArabic"
    if lc in ("he", "iw"):
        return "NotoSansHebrew"
    if lc == "th":
        return "NotoSansThai"
    if lc == "chr":
        return "NotoSansCherokee"

    if lc in ("zh", "zh-cn"):
        return "STSong-Light"
    if lc in ("zh-tw", "zh-hant"):
        return "MSung-Light"
    if lc == "ja":
        return "HeiseiMin-W3"
    if lc == "ko":
        return "HYSMyeongJo-Medium"

    return "NotoSans"


# ---------------- AWS clients/resources ----------------

ddb = boto3.resource("dynamodb")
s3 = boto3.client("s3")
translate_client = boto3.client("translate")
textract = boto3.client("textract")

# ---------------- Env (strip to avoid trailing spaces) ----------------
EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"].strip()
BUCKET = os.environ["BUCKET"].strip()                 # Amplify bucket (main)
OUTPUT_BUCKET = os.environ["OUTPUT_BUCKET"].strip()   # output bucket (machine artifacts)
CASE_TABLE = os.environ["CASE_TABLE"].strip()
RECEIVED_CASE_TABLE = os.environ["RECEIVED_CASE_TABLE"].strip()

evidence_table = ddb.Table(EVIDENCE_TABLE)
case_table = ddb.Table(CASE_TABLE)
receiver_table = ddb.Table(RECEIVED_CASE_TABLE)

SAFE_MAX_BYTES = 4000

# ✅ Folder naming in DB should NOT end with slash
TRANSLATE_FOLDER = "Translate"   # DB folder name (NO slash)


# ------------------------ Common helpers ------------------------

def cors():
    return {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "Authorization,Content-Type",
        "Access-Control-Allow-Methods": "POST,OPTIONS",
    }

def get_method(event):
    return (
        event.get("requestContext", {}).get("http", {}).get("method")
        or event.get("httpMethod")
        or "POST"
    )

def get_claims(event):
    authorizer = event.get("requestContext", {}).get("authorizer") or {}
    claims = (authorizer.get("jwt", {}) or {}).get("claims")
    if not claims:
        claims = authorizer.get("claims")
    return claims or {}

def parse_body(event):
    body = event.get("body") or "{}"
    if isinstance(body, str):
        try:
            return json.loads(body)
        except Exception:
            return {}
    return body if isinstance(body, dict) else {}

def is_owner_by_sub(user_sub: str, case_number: str) -> bool:
    if not user_sub:
        return False
    try:
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")
        resp = case_table.get_item(Key={"user_name": user_sub, "case_number": case_number})
        return "Item" in resp
    except Exception:
        return False

def is_shared_read_or_write(user_sub: str, case_number: str, claims: dict | None = None) -> bool:
    if not user_sub:
        return False

    candidate_usernames = [user_sub]
    if claims:
        username = claims.get("cognito:username") or claims.get("username") or claims.get("preferred_username")
        if username and username not in candidate_usernames:
            candidate_usernames.append(username)

    candidate_case_numbers = [case_number, f"CASE#{case_number}"]

    try:
        for receiver_id in candidate_usernames:
            for case_key in candidate_case_numbers:
                print("[SHARED_CHECK_CANDIDATE]", {"receiver_id": receiver_id, "case_key": case_key})
                if not isinstance(case_key, str):
                    raise ValueError(f"case_number must be a string")
                resp = receiver_table.get_item(
                    Key={
                        "receiver_user_id": f"RECEIVER#{receiver_id}",
                        "case_number": case_key,
                    }
                )
                item = resp.get("Item")
                if not item:
                    continue
                perms = item.get("permissions", {})
                # if perms.get("read") or perms.get("write"):
                if perms.get("write"):
                    print("[SHARED_CHECK_MATCH]", {"receiver_id": receiver_id, "case_key": case_key, "permissions": perms})
                    return True
        return False
    except Exception:
        return False


def chunk_text(text: str, max_bytes: int = SAFE_MAX_BYTES):
    chunks, buf = [], ""
    for para in (text or "").split("\n"):
        candidate = (buf + "\n" + para).strip() if buf else para
        if len(candidate.encode("utf-8")) <= max_bytes:
            buf = candidate
        else:
            if buf:
                chunks.append(buf)
            s = para
            while len(s.encode("utf-8")) > max_bytes:
                cut = max(1, len(s) // 2)
                chunks.append(s[:cut])
                s = s[cut:]
            buf = s
    if buf:
        chunks.append(buf)
    return chunks

def write_text(bucket: str, key: str, text: str):
    s3.put_object(
        Bucket=bucket,
        Key=key,
        Body=(text or "").encode("utf-8"),
        ContentType="text/plain; charset=utf-8",
    )

def read_text(bucket: str, key: str) -> str:
    obj = s3.get_object(Bucket=bucket, Key=key)
    return obj["Body"].read().decode("utf-8", errors="ignore")

def construct_s3_key_from_file_name_path(file_name_path: str, identity_id: str) -> str | None:
    """
    Construct S3 key from file_name_path for Amplify storage.
    file_name_path format: PARENT#case#NODE#file.pdf -> private/identityId/case/file.pdf
    or PARENT#case/subfolder#NODE#file.pdf -> private/identityId/case/subfolder/file.pdf
    """
    if not file_name_path or not identity_id:
        return None

    if not file_name_path.startswith("PARENT#"):
        return None

    # Remove PARENT# prefix
    rest = file_name_path[len("PARENT#"):]

    # Split by #NODE# to get the folder path and filename
    parts = rest.split("#NODE#")
    if len(parts) != 2:
        return None

    folder_path = parts[0]  # e.g., "case/subfolder/"
    filename = parts[1]     # e.g., "file.pdf"

    # Remove trailing slash from folder_path if present
    folder_path = folder_path.rstrip("/")

    # Construct S3 key
    return f"private/{identity_id}/{folder_path}/{filename}"


def get_effective_s3_key(selected: dict) -> str:
    """Get the correct S3 key, constructing it if necessary."""
    s3_key = selected.get("s3_key") or selected.get("source_key")
    if s3_key and not s3_key.startswith("PARENT#") and "#" not in s3_key:
        return s3_key

    # Try to construct from file_name_path
    file_name_path = selected.get("file_name_path")
    identity_id = selected.get("user_id")  # Might be stored here, or we can extract from existing s3_key

    if identity_id and file_name_path:
        constructed = construct_s3_key_from_file_name_path(file_name_path, identity_id)
        if constructed:
            print("[CONSTRUCTED_S3_KEY]", {"original": s3_key, "constructed": constructed})
            return constructed

    return s3_key

def extract_identity_id_from_s3_key(s3_key: str):
    # private/<identityId>/<case>/...
    if not s3_key:
        return None
    parts = s3_key.split("/")
    if len(parts) >= 3 and parts[0] == "private":
        return parts[1]
    return None

def get_s3_user_metadata(bucket: str, key: str) -> dict:
    """
    Returns only user-defined metadata (x-amz-meta-*)
    """
    resp = s3.head_object(Bucket=bucket, Key=key)
    # S3 returns user metadata lowercase without x-amz-meta-
    return resp.get("Metadata", {}) or {}

def sanitize_s3_metadata(meta: dict) -> dict:
    safe = {}
    for k, v in (meta or {}).items():
        if not k or v is None:
            continue
        safe[str(k).lower()] = str(v)[:1024]
    return safe

def base_name_from_filename(filename: str):
    if not filename:
        return ""
    if "." in filename:
        return filename.rsplit(".", 1)[0]
    return filename


def truncate_filename(filename: str, max_length: int = 50) -> str:
    """
    Truncate filename to max_length characters, preserving extension.
    Example: "very-long-filename.pdf" (25 chars) -> "very-long-filenam...pdf" if max < 22
    """
    if not filename or len(filename) <= max_length:
        return filename
    
    # Split name and extension
    if "." in filename:
        parts = filename.rsplit(".", 1)
        name = parts[0]
        ext = "." + parts[1]
    else:
        name = filename
        ext = ""
    
    # Calculate available space for name (account for "..." and extension)
    ellipsis = "..."
    available = max_length - len(ellipsis) - len(ext)
    
    if available < 5:
        # Not enough space, truncate aggressively
        return filename[:max_length] if len(filename) > max_length else filename
    
    # Truncate name and add ellipsis + extension
    truncated_name = name[:available]
    return truncated_name + ellipsis + ext


def sanitize_base_name(name: str):
    if not name:
        return "file"
    name = re.sub(r"[^A-Za-z0-9 _-]", "_", name)
    name = re.sub(r"[ _]+", "_", name).strip("_")
    return name or "file"

def make_file_id(case_number: str, file_name_path: str) -> str:
    raw = f"{case_number}|{file_name_path}".encode("utf-8")
    return hashlib.sha256(raw).hexdigest()

# ------------------------ Subfolder parent-path extraction ------------------------

def extract_parent_path_from_file_name_path(file_name_path: str, case_number: str) -> str:
    """
    From:
      PARENT#9876-9876001/sub folder/#NODE#file.ext
    Return:
      9876-9876001/sub folder/

    From root:
      PARENT#9876-9876001/#NODE#file.ext
    Return:
      9876-9876001/
    """
    safe_case = sanitize_case_number(case_number)
    safe_case = xml_escape(safe_case)
    if not file_name_path or not case_number:
        return f"{safe_case}/"

    prefix = f"PARENT#{case_number}/"
    if not file_name_path.startswith(prefix):
        return f"{safe_case}/"

    rest = file_name_path[len(prefix):]  # e.g. "sub folder/#NODE#file"
    if "/#NODE#" in rest:
        folder_part = rest.split("/#NODE#")[0]
        if folder_part.strip():
            return f"{safe_case}/{folder_part}/"
        return f"{safe_case}/"

    return f"{safe_case}/"


# ------------------------ DB-only folder creation ------------------------

def ensure_folder_entry_db_only(
    case_number: str,
    parent_path: str,     # ex: "9876-9876001/sub folder/"
    folder_name: str,     # ex: "Translate" (NO slash)
    email: str = "",
    user_role: str = "",
    user_name: str = "system",
    user_id: str = "system",
):
    """
    Folder row:
      file_name_path = PARENT#{parent_path}#NODE#{folder_name}
    """
    if not case_number or not parent_path or not folder_name:
        return

    now = datetime.now(timezone.utc).isoformat()
    folder_file_name_path = f"PARENT#{parent_path}#NODE#{folder_name}"

    try:
        evidence_table.put_item(
            Item={
                "case_number": f"{case_number}",
                "file_name_path": folder_file_name_path,
                "name": folder_name,
                "type": "FOLDER",
                "email": email,
                "is_deleted": False,
                "user_role": user_role,
                "user_name": user_name,
                "user_id": user_id,
                "created_at": now,
                "last_modified": now,
                "modified_by": user_name,
            },
            ConditionExpression="attribute_not_exists(case_number) AND attribute_not_exists(file_name_path)",
        )
        print("[FOLDER_DB_CREATED]", folder_file_name_path)

    except ClientError as e:
        code = e.response.get("Error", {}).get("Code")
        if code == "ConditionalCheckFailedException":
            print("[FOLDER_DB_ALREADY_EXISTS]", folder_file_name_path)
        else:
            print("[FOLDER_DB_CREATE_ERROR]", str(e))


# ------------------------ Transcript PDF detection ------------------------

TRANSCRIPT_PDF_RE = re.compile(r"_v(\d+)_transcript\.pdf$", re.IGNORECASE)
TRANSLATED_PDF_RE = re.compile(r"_v(\d+)_translate\.pdf$", re.IGNORECASE)

def is_transcript_pdf(filename: str):
    if not filename:
        return (False, None)
    m = TRANSCRIPT_PDF_RE.search(filename)
    if not m:
        return (False, None)
    try:
        return (True, int(m.group(1)))
    except Exception:
        return (True, None)

def is_translated_pdf(filename: str):
    """Check if this is a PDF generated by our translation system."""
    if not filename:
        return (False, None)
    m = TRANSLATED_PDF_RE.search(filename)
    if not m:
        return (False, None)
    try:
        return (True, int(m.group(1)))
    except Exception:
        return (True, None)


def find_source_item_for_transcript_pdf(case_number: str, transcript_pdf_s3_key: str, transcript_version: int | None):
    """
    Scan items in case_number and match:
      transcribe_versions.v{N}.pdfKey == transcript_pdf_s3_key
    """
    start_key = None
    while True:
        if start_key:
            resp = evidence_table.query(
                KeyConditionExpression=Key("case_number").eq(case_number),
                ExclusiveStartKey=start_key
            )
        else:
            resp = evidence_table.query(
                KeyConditionExpression=Key("case_number").eq(case_number)
            )

        items = resp.get("Items", [])
        for it in items:
            tv = it.get("transcribe_versions") or {}
            if not isinstance(tv, dict):
                continue

            if transcript_version:
                vk = f"v{transcript_version}"
                vobj = tv.get(vk) or {}
                if isinstance(vobj, dict) and vobj.get("pdfKey") == transcript_pdf_s3_key:
                    return it

            for vk, vobj in tv.items():
                if isinstance(vobj, dict) and vobj.get("pdfKey") == transcript_pdf_s3_key:
                    return it

        start_key = resp.get("LastEvaluatedKey")
        if not start_key:
            break

    return None


# ------------------------ Textract (safe) ------------------------

def _normalize_s3_key(key: str) -> str:
    if not key:
        return ""
    if key.startswith("s3://"):
        parts = key.split("/", 3)
        if len(parts) == 4:
            key = parts[3]
    if key.startswith("/"):
        key = key[1:]
    return key

def _validate_textract_s3_object(bucket: str, key: str):
    if not bucket or not key:
        raise ValueError("Textract: bucket/key missing")

    key = _normalize_s3_key(key)

    # Check if this looks like a DynamoDB file_name_path instead of S3 key
    if key.startswith("PARENT#") or "#" in key:
        raise ValueError(f"Textract: received file_name_path instead of S3 key: {key}. S3 key should be the actual path like 'private/identity/case/file.pdf'")

    lower = key.lower()
    if not (
        lower.endswith(".pdf")
        or lower.endswith(".png")
        or lower.endswith(".jpg")
        or lower.endswith(".jpeg")
        or lower.endswith(".tif")
        or lower.endswith(".tiff")
    ):
        raise ValueError(f"Textract: unsupported file type for OCR: {key}. Supported: PDF, PNG, JPG, JPEG, TIF, TIFF")

    return key

def extract_text_from_pdf_async(bucket: str, key: str) -> str:
    start_response = textract.start_document_text_detection(
        DocumentLocation={
            "S3Object": {
                "Bucket": bucket,
                "Name": key
            }
        }
    )

    job_id = start_response["JobId"]

    # Poll until job completes
    wait_for_textract_job(job_id)

    # Fetch results (with pagination)
    return get_textract_pdf_results(job_id)
import time
def get_textract_pdf_results(job_id: str) -> str:
    pages = []
    next_token = None

    while True:
        if next_token:
            response = textract.get_document_text_detection(
                JobId=job_id,
                NextToken=next_token
            )
        else:
            response = textract.get_document_text_detection(JobId=job_id)

        for block in response["Blocks"]:
            if block["BlockType"] == "LINE":
                pages.append(block["Text"])

        next_token = response.get("NextToken")
        if not next_token:
            break

    return "\n".join(pages)


def wait_for_textract_job(job_id: str, sleep_seconds: int = 5):
    while True:
        response = textract.get_document_text_detection(JobId=job_id)
        status = response["JobStatus"]

        if status == "SUCCEEDED":
            return
        elif status == "FAILED":
            raise RuntimeError(f"Textract job failed: {job_id}")

        time.sleep(sleep_seconds)

def extract_text_from_image_sync(bucket: str, key: str) -> str:
    response = textract.detect_document_text(
        Document={
            "S3Object": {
                "Bucket": bucket,
                "Name": key
            }
        }
    )

    lines = []
    for block in response.get("Blocks", []):
        if block["BlockType"] == "LINE":
            lines.append(block["Text"])

    return "\n".join(lines)


def textract_extract_text_from_s3(bucket: str, key: str) -> str:
    """
    Extract text from a document in S3.
    Supports:
      - PDF (async Textract)
      - PNG, JPG, JPEG, TIFF (sync Textract)
    """
    ext = os.path.splitext(key)[1].lower()

    if ext == ".pdf":
        return extract_text_from_pdf_async(bucket, key)

    elif ext in [".png", ".jpg", ".jpeg", ".tiff"]:
        return extract_text_from_image_sync(bucket, key)

    else:
        raise ValueError(
            "Document format not supported by Textract. "
            "Supported formats: PDF, PNG, JPG, JPEG, TIFF"
        )


# def textract_extract_text_from_s3(bucket: str, key: str) -> str:
#     key = _validate_textract_s3_object(bucket, key)

#     # Check file size - Textract has limits
#     try:
#         head_resp = s3.head_object(Bucket=bucket, Key=key)
#         print('head_resp: ', head_resp)
#         content_length = head_resp.get("ContentLength", 0)
#         if content_length > 500 * 1024 * 1024:  # 500MB limit for Textract
#             raise ValueError(f"Document too large for Textract: {content_length} bytes (max 500MB)")
#         if content_length == 0:
#             raise ValueError("Document is empty")
#         print(f"[TEXTRACT_FILE_INFO] size={content_length} bytes")
#     except ClientError as e:
#         raise ValueError(f"Failed to access document: {e.response.get('Error', {}).get('Message', str(e))}")

#     # Call Textract
#     try:
#         # resp = textract.detect_document_text(Document={"S3Object": {"Bucket": bucket, "Name": key}})
#         extracted_text = textract_extract_text_from_s3(bucket, key)
#         print('resp: ', extracted_text)
#     except ClientError as e:
#         print('exception caught: ', e)
#         err = e.response.get("Error", {})
#         error_code = err.get("Code", "")
#         error_msg = err.get("Message", str(e))

#         if error_code == "UnsupportedDocumentException":
#             raise ValueError("Document format not supported by Textract. Supported formats: PDF, PNG, JPG, JPEG, TIFF")
#         elif error_code == "DocumentTooLargeException":
#             raise ValueError("Document is too large for Textract processing")
#         elif error_code == "BadDocumentException":
#             raise ValueError("Document could not be processed by Textract (may be corrupted, password-protected, or contain unsupported content)")
#         elif error_code == "AccessDeniedException":
#             raise ValueError("Textract does not have permission to access the document")
#         elif error_code == "ThrottlingException":
#             raise ValueError("Textract service is temporarily unavailable due to high demand. Please try again later.")
#         elif error_code == "LimitExceededException":
#             raise ValueError("Textract processing limit exceeded. Please try again later.")
#         else:
#             raise ValueError(f"Textract processing failed: {error_msg}")

#     blocks = resp.get("Blocks", [])
#     lines = []
#     for b in blocks:
#         if b.get("BlockType") == "LINE" and b.get("Text"):
#             lines.append(b["Text"])

#     extracted_text = "\n".join(lines).strip()

#     if not extracted_text:
#         raise ValueError("No readable text found in the document. The document may contain only images, be scanned poorly, use unsupported fonts, or be a form without text content.")

#     print(f"[TEXTRACT_SUCCESS] extracted {len(lines)} lines, {len(extracted_text)} characters")
#     return extracted_text


# ------------------------ PDF generation (Translation PDF) ------------------------

def _wrap_words(text: str, max_chars: int = 95):
    words = (text or "").split()
    lines, cur, n = [], [], 0
    for w in words:
        if n + len(w) + 1 > max_chars:
            lines.append(" ".join(cur))
            cur, n = [w], len(w)
        else:
            cur.append(w)
            n += len(w) + 1
    if cur:
        lines.append(" ".join(cur))
    return lines

def _wrap_preserve_paragraphs(text: str, max_chars: int = 95):
    paras = (text or "").split("\n")
    out_lines = []
    for p in paras:
        p = p.strip()
        if not p:
            out_lines.append("")
            continue
        out_lines.extend(_wrap_words(p, max_chars=max_chars))
    return out_lines


def _normalize_translate_lang(lang: str) -> str:
    if not lang:
        return "en"
    lang = str(lang).strip().lower()
    mapping = {
        "en-us": "en",
        "en-in": "en",
        "en-gb": "en",
        "hi-in": "hi",
        "zh-cn": "zh",
        "zh-tw": "zh",
        "zh-hant": "zh",
        "pt-br": "pt",
        "pt-pt": "pt",
    }
    if lang in mapping:
        return mapping[lang]
    if "-" in lang:
        return lang.split("-")[0]
    return lang

def detect_languages_from_text(text: str) -> list[str]:
    """
    Detect language(s) by Unicode ranges.
    Designed for filenames and short text.
    """
    if not text:
        return []

    langs = set()

    for ch in text:
        o = ord(ch)

        # Devanagari (Hindi, Marathi, Nepali)
        if 0x0900 <= o <= 0x097F:
            langs.add("hi")

        # Arabic
        elif 0x0600 <= o <= 0x06FF:
            langs.add("ar")

        # Hebrew
        elif 0x0590 <= o <= 0x05FF:
            langs.add("he")

        # Thai
        elif 0x0E00 <= o <= 0x0E7F:
            langs.add("th")

        # Chinese (CJK Unified Ideographs)
        elif 0x4E00 <= o <= 0x9FFF:
            langs.add("zh")

        # Japanese
        elif 0x3040 <= o <= 0x30FF:
            langs.add("ja")

        # Korean
        elif 0xAC00 <= o <= 0xD7AF:
            langs.add("ko")

        # ASCII fallback
        elif ch.isascii():
            langs.add("en")

    return list(langs)

def get_detected_languages_for_translation(
    is_transcript: bool,
    derived_from: dict | None,
    evidence_label: str,
    source_text: str | None = None,
) -> list[str]:
    """
    Determine detected source language(s) for translation PDF.
    Priority:
      1. Transcribe-derived payload (if available in future)
      2. Filename Unicode detection
      3. Extracted source text (fallback)
    """

    # ✅ FUTURE: if you ever store transcribe payload language codes
    # if derived_from and "language_codes" in derived_from:
    #     return derived_from["language_codes"]

    # ✅ Filename usually best signal
    langs = detect_languages_from_text(evidence_label)
    if langs:
        return langs

    # ✅ Fallback: source text
    if source_text:
        return detect_languages_from_text(source_text[:1000])

    return ["en"]



# def build_translation_pdf_bytes(case_number: str, evidence_label: str, target_lang: str, body_text: str, disclaimer: str, file_name: str, detected_languages: list[str]) -> bytes:
#     from reportlab.pdfgen import canvas
#     from reportlab.lib.pagesizes import A4
#     from reportlab.lib import colors

#     ensure_fonts_registered()
#     body_font = font_for_lang(target_lang)
#     if body_font not in pdfmetrics.getRegisteredFontNames():
#         body_font = "Helvetica"  # safe fallback

#     buffer = BytesIO()
#     c = canvas.Canvas(buffer, pagesize=A4)
#     c.setTitle(file_name)
#     w, h = A4

#     left = 50
#     right = 50
#     top = h - 60
#     line_gap = 14

#     c.setFont("Helvetica-Bold", 16)
#     c.drawCentredString(w / 2, top, "TBI - DEMS")

#     c.setFont("Helvetica-Bold", 11)
#     c.drawCentredString(w / 2, top - 24, "Official Translation Report (Evidence Document)")
#     y = top - 60

#     now_date = datetime.now(timezone.utc).strftime("%d %B %Y")
#     now_time = datetime.now(timezone.utc).strftime("%H:%M:%S")

#     c.setFont("Helvetica-Bold", 10)
#     c.drawString(left, y, "Date of Translation:")
#     c.setFont("Helvetica", 10)
#     c.drawString(left + 115, y, now_date)
#     y -= line_gap

#     c.setFont("Helvetica-Bold", 10)
#     c.drawString(left, y, "Time of Translation:")
#     c.setFont("Helvetica", 10)
#     c.drawString(left + 115, y, now_time)
#     y -= (line_gap + 14)

#     # Table
#     table_x = left
#     table_w = w - left - right
#     header_h = 18
#     row_h = 22
#     col_w = table_w / 2

    
#     filename_font = font_for_lang(
#         (detected_languages or ["en"])[0]
#     )

    
#     if filename_font not in pdfmetrics.getRegisteredFontNames():
#         filename_font = "NotoSans"

#     style = ParagraphStyle(
#         name="EvidenceFile",
#         fontName=filename_font,
#         fontSize=10,
#         leading=12,
#         alignment=1,  # center
#     )

#     para = Paragraph(evidence_label or "—", style)
#     cell_width = col_w - 8
#     _, para_height = para.wrap(cell_width, 10_000)

#     row_h = max(22, para_height + 8)
#     cell_bottom_y = y - header_h - row_h
#     para_y = cell_bottom_y + (row_h - para_height) / 2

#     para.drawOn(c, table_x + col_w + 4, para_y)


#     c.setFillColor(colors.lightgrey)
#     c.rect(table_x, y - header_h, table_w, header_h, stroke=1, fill=1)
#     c.setFillColor(colors.black)

#     c.setFont("Helvetica-Bold", 9.5)
#     c.drawCentredString(table_x + col_w * 0.5, y - 13, "Case Number")
#     c.drawCentredString(table_x + col_w * 1.5, y - 13, "Evidence File")

#     c.rect(table_x, y - header_h - row_h, table_w, row_h, stroke=1, fill=0)
#     c.line(table_x + col_w, y, table_x + col_w, y - header_h - row_h)

#     c.setFont("Helvetica", 10)
#     value_y = y - header_h - 15
#     c.drawCentredString(table_x + col_w * 0.5, value_y, case_number or "—")
#     # Truncate long filenames for clean PDF display
#     # truncated_label = truncate_filename(evidence_label or "—", max_length=50)
#     # c.drawCentredString(table_x + col_w * 1.5, value_y, truncated_label)

#     y -= (header_h + row_h + 30)

#     c.setFont("Helvetica-BoldOblique", 11)
#     c.drawString(left, y, f"Translated Content ({(target_lang or 'en').upper()})")
#     y -= (line_gap + 12)

#     c.setFont("Helvetica", 10)
#     c.drawString(left, y, "[Start of Translation]")
#     y -= (line_gap + 12)

#     c.setFont(body_font, 10)
#     lines = _wrap_preserve_paragraphs(body_text, max_chars=65)

#     for ln in lines:
#         if ln == "":
#             y -= line_gap
#         else:
#             c.drawString(left + 20, y, ln)
#             y -= line_gap

#         if y < 90:
#             c.showPage()
#             y = top
#             c.setFont(body_font, 10)

#     y -= 6
#     if y < 110:
#         c.showPage()
#         y = top
#         c.setFont(body_font, 10)

#     c.drawString(left, y, "[End of Translation]")
#     y -= (line_gap + 28)

#     c.setFont(body_font, 9)
#     for ln in _wrap_words(disclaimer, max_chars=100):
#         c.drawString(left, y, ln)
#         y -= 12
#         if y < 60:
#             c.showPage()
#             y = top
#             c.setFont(body_font, 9)

#     c.save()
#     buffer.seek(0)
#     return buffer.read()

def build_translation_pdf_bytes(
    case_number: str,
    evidence_label: str,
    target_lang: str,
    body_text: str,
    disclaimer: str,
    file_name: str,
    detected_languages: list[str],
) -> bytes:
    from reportlab.pdfgen import canvas
    from reportlab.lib.pagesizes import A4
    from reportlab.lib import colors

    ensure_fonts_registered()

    body_font = font_for_lang(target_lang)
    if body_font not in pdfmetrics.getRegisteredFontNames():
        body_font = "Helvetica"

    buffer = BytesIO()
    c = canvas.Canvas(buffer, pagesize=A4)
    c.setTitle(file_name)
    w, h = A4

    left, right = 50, 50
    top = h - 60
    line_gap = 14

    # Header
    c.setFont("Helvetica-Bold", 16)
    c.drawCentredString(w / 2, top, "TBI - DEMS")

    c.setFont("Helvetica-Bold", 11)
    c.drawCentredString(
        w / 2,
        top - 24,
        "Official Translation Report (Evidence Document)",
    )

    y = top - 60

    now = datetime.now(timezone.utc)
    c.setFont("Helvetica-Bold", 10)
    c.drawString(left, y, "Date of Translation:")
    c.setFont("Helvetica", 10)
    c.drawString(left + 115, y, now.strftime("%d %B %Y"))
    y -= line_gap

    c.setFont("Helvetica-Bold", 10)
    c.drawString(left, y, "Time of Translation:")
    c.setFont("Helvetica", 10)
    c.drawString(left + 115, y, now.strftime("%H:%M:%S"))
    y -= (line_gap + 14)

    # ================= Table =================
    table_x = left
    table_w = w - left - right
    col_w = table_w / 2
    header_h = 18

    detected_lang = detected_languages[0] if detected_languages else "en"
    filename_font = font_for_lang(detected_lang)

    if filename_font not in pdfmetrics.getRegisteredFontNames():
        filename_font = "NotoSans"

    style = ParagraphStyle(
        name="EvidenceFile",
        fontName=filename_font,
        fontSize=10,
        leading=12,
        alignment=1,  # center
    )

    para = Paragraph(evidence_label or "—", style)
    cell_width = col_w - 8
    _, para_height = para.wrap(cell_width, 10_000)

    row_h = max(22, para_height + 8)

    # Header row
    c.setFillColor(colors.lightgrey)
    c.rect(table_x, y - header_h, table_w, header_h, stroke=1, fill=1)
    c.setFillColor(colors.black)

    c.setFont("Helvetica-Bold", 9.5)
    c.drawCentredString(table_x + col_w * 0.5, y - 13, "Case Number")
    c.drawCentredString(table_x + col_w * 1.5, y - 13, "Evidence File")

    # Value row
    c.rect(table_x, y - header_h - row_h, table_w, row_h, stroke=1, fill=0)
    c.line(table_x + col_w, y, table_x + col_w, y - header_h - row_h)

    cell_bottom_y = y - header_h - row_h

    # Case number (centered vertically)
    case_y = cell_bottom_y + (row_h - 10) / 2
    c.setFont("Helvetica", 10)
    c.drawCentredString(table_x + col_w * 0.5, case_y, case_number or "—")

    # Filename paragraph (centered vertically)
    para_y = cell_bottom_y + (row_h - para_height) / 2
    para.drawOn(c, table_x + col_w + 4, para_y)

    y -= (header_h + row_h + 30)

    # ================= Body =================
    c.setFont("Helvetica-BoldOblique", 11)
    c.drawString(left, y, f"Translated Content ({target_lang.upper()})")
    y -= (line_gap + 12)

    c.setFont("Helvetica", 10)
    c.drawString(left, y, "[Start of Translation]")
    y -= (line_gap + 12)

    c.setFont(body_font, 10)
    lines = _wrap_preserve_paragraphs(body_text, max_chars=65)

    for ln in lines:
        if not ln:
            y -= line_gap
        else:
            c.drawString(left + 20, y, ln)
            y -= line_gap

        if y < 90:
            c.showPage()
            y = top
            c.setFont(body_font, 10)

    c.drawString(left, y, "[End of Translation]")
    y -= (line_gap + 28)

    c.setFont(body_font, 9)
    for ln in _wrap_words(disclaimer, max_chars=100):
        c.drawString(left, y, ln)
        y -= 12
        if y < 60:
            c.showPage()
            y = top
            c.setFont(body_font, 9)

    c.save()
    buffer.seek(0)
    return buffer.read()

# ------------------------ Translate core ------------------------

def translate_text_to_target(text: str, target_lang: str) -> str:
    target_lang = _normalize_translate_lang(target_lang)
    out = []
    for ch in chunk_text(text):
        resp = translate_client.translate_text(
            Text=ch,
            SourceLanguageCode="auto",
            TargetLanguageCode=target_lang,
        )
        out.append(resp["TranslatedText"])
    print("response after translation", resp)
    return "\n".join(out)


# ------------------------ Main handler ------------------------

def lambda_handler(event, context):
    print("event",event)
    method = get_method(event)
    if method == "OPTIONS":
        return {"statusCode": 200, "headers": cors(), "body": ""}

    claims = get_claims(event)
    if not claims:
        return {"statusCode": 401, "headers": cors(), "body": json.dumps({"message": "Unauthorized"})}

    user_sub = claims.get("sub")

    path = event.get("pathParameters") or {}
    case_number = path.get("caseNumber")

    body = parse_body(event)
    file_name_path = body.get("file_name_path") or body.get("fileNamePath") or body.get("evidenceSk")
    target_lang = _normalize_translate_lang(body.get("targetLang") or body.get("target_language") or body.get("target_language_code") or "en")
    force = bool(body.get("force") or body.get("retry"))

    if not case_number or not file_name_path:
        return {
            "statusCode": 400,
            "headers": cors(),
            "body": json.dumps({"message": "caseNumber (path) and file_name_path (body) are required"}),
        }

    if not (is_owner_by_sub(user_sub, case_number) or is_shared_read_or_write(user_sub, case_number, claims)):
        return {"statusCode": 403, "headers": cors(), "body": json.dumps({"message": "Access denied"})}

    # Fetch selected evidence row
    if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")
    resp = evidence_table.get_item(Key={"case_number": case_number, "file_name_path": file_name_path})
    selected = resp.get("Item")
    if not selected:
        return {"statusCode": 404, "headers": cors(), "body": json.dumps({"message": "Evidence not found"})}

    s3_key = get_effective_s3_key(selected)
    filename = selected.get("name") or (s3_key.split("/")[-1] if s3_key else "")
    identity_id = extract_identity_id_from_s3_key(s3_key)

    if not s3_key or not identity_id:
        return {"statusCode": 400, "headers": cors(), "body": json.dumps({"message": "Missing or invalid s3_key/identityId"})}

    print("[DEBUG_TRANSLATE]", {
        "case_number": case_number,
        "file_name_path": file_name_path,
        "s3_key": s3_key,
        "filename": filename,
        "identity_id": identity_id
    })

    # Check if this is a translated PDF - we cannot translate already translated documents
    is_translated, _ = is_translated_pdf(filename)
    if is_translated:
        return {
            "statusCode": 400,
            "headers": cors(),
            "body": json.dumps({
                "message": f"Cannot translate '{filename}'. This appears to be a document already generated by the translation system. Please select the original document or transcript PDF for translation."
            })
        }

    # Decide transcript PDF vs normal document
    is_tp, transcript_version = is_transcript_pdf(filename)

    derived_from = selected.get("derived_from") if isinstance(selected.get("derived_from"), dict) else None
    if derived_from and derived_from.get("type") == "TRANSCRIPT":
        is_tp = True
        if transcript_version is None:
            try:
                transcript_version = int(derived_from.get("version"))
            except Exception:
                transcript_version = None

    target_item = selected
    base_name = base_name_from_filename(filename)
    source_text = ""
    disclaimer = ""
    file_id = selected.get("file_id") or make_file_id(case_number, file_name_path)

    # Determine parent path (subfolder-aware)
    # For transcript PDF translation, store translate output next to ORIGINAL evidence folder (not inside Transcribe folder)
    parent_path = None

    if is_tp:
        source_item = None

        # if derived_from has source_file_name_path, use it
        if derived_from and derived_from.get("source_file_name_path"):
            src_fnp = derived_from.get("source_file_name_path")
            try:
                src_resp = evidence_table.get_item(Key={"case_number": case_number, "file_name_path": src_fnp})
                source_item = src_resp.get("Item")
            except Exception:
                source_item = None

        if not source_item:
            source_item = find_source_item_for_transcript_pdf(case_number, s3_key, transcript_version)

        if source_item:
            target_item = source_item
            base_name = base_name_from_filename(source_item.get("name") or base_name)
            file_id = source_item.get("file_id") or make_file_id(case_number, source_item["file_name_path"])

            # ✅ parent path from SOURCE evidence item (subfolder)
            parent_path = extract_parent_path_from_file_name_path(source_item["file_name_path"], case_number)

            if transcript_version is None:
                try:
                    transcript_version = int(source_item.get("transcribe_latest_version") or 1)
                except Exception:
                    transcript_version = 1

            tv = source_item.get("transcribe_versions") or {}
            vkey = f"v{transcript_version}"
            vobj = tv.get(vkey) or {}
            transcript_txt_key = vobj.get("txtKey")

            if transcript_txt_key:
                source_text = read_text(OUTPUT_BUCKET, transcript_txt_key)
            else:
                source_text = textract_extract_text_from_s3(BUCKET, s3_key)

            disclaimer = (
                "Disclaimer: This document was generated using AWS AI services "
                "(Amazon Transcribe and Amazon Translate). It is an automated output and may require human review."
            )
        else:
            # fallback parent path based on selected file itself
            parent_path = extract_parent_path_from_file_name_path(selected["file_name_path"], case_number)
            source_text = textract_extract_text_from_s3(BUCKET, s3_key)
            disclaimer = (
                "Disclaimer: This document was generated using AWS AI services (Amazon Textract and Amazon Translate). "
                "It is an automated output and may require human review."
            )

    else:
        # Normal PDF/image translation: parent path from selected file itself
        parent_path = extract_parent_path_from_file_name_path(selected["file_name_path"], case_number)

        # Extract text from the document using Textract
        try:
            source_text = textract_extract_text_from_s3(BUCKET, s3_key)
            print("[TEXTRACT_SUCCESS]", {"case": case_number, "file": filename, "text_length": len(source_text)})
        except Exception as e:
            print("[TEXTRACT_FAILED]", {"case": case_number, "file": filename, "error": str(e)})
            return {"statusCode": 400, "headers": cors(),
                    "body": json.dumps({"message": f"Failed to extract text from document: {str(e)}"})}

        disclaimer = (
            "Disclaimer: This document was generated using AWS AI services (Amazon Textract and Amazon Translate). "
            "It is an automated output and may require human review."
        )

    if not source_text or not source_text.strip():
        return {"statusCode": 400, "headers": cors(),
                "body": json.dumps({"message": "No readable text extracted for translation"})}

    try:
        translated_text = translate_text_to_target(source_text, target_lang)
    except ClientError as e:
        err = e.response.get("Error", {})
        return {
            "statusCode": 500,
            "headers": cors(),
            "body": json.dumps({"message": f"Translation service failed: {err.get('Message', 'Unknown')}"}),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": cors(),
            "body": json.dumps({"message": f"Translation failed: {str(e)}"}),
        }

    # ✅ Ensure Translate folder exists in DB inside same parent path (DB ONLY)
    ensure_folder_entry_db_only(
        case_number=case_number,
        parent_path=parent_path,
        folder_name=TRANSLATE_FOLDER,
        # email=selected.get("email", ""),
        # user_role=selected.get("user_role", ""),
        # user_name=selected.get("user_name", "system"),
        # user_id=selected.get("user_id", identity_id),
    )

    # Determine translation version (per language)
    translate_map = target_item.get("translate") or {}
    if not isinstance(translate_map, dict):
        translate_map = {}

    lang_node = translate_map.get(target_lang) or {}
    if not isinstance(lang_node, dict):
        lang_node = {}

    latest_ver = int(lang_node.get("latest_version") or 0)
    versions = lang_node.get("versions") or {}
    if not isinstance(versions, dict):
        versions = {}

    if not force:
        duplicate_same_source = False
        for version_obj in versions.values():
            if not isinstance(version_obj, dict):
                continue
            status = (version_obj.get("status") or "").upper()
            if status not in ("IN_PROGRESS", "COMPLETED"):
                continue

            if is_tp:
                if version_obj.get("sourceTranscriptVersion") == transcript_version:
                    duplicate_same_source = True
                    break
            else:
                # For non-transcript files, any completed/in-progress translation is considered duplicate
                duplicate_same_source = True
                break

        if duplicate_same_source:
            return {
                "statusCode": 409,
                "headers": cors(),
                "body": json.dumps({"message": f"Translation already exists for {target_lang}. Use retry to translate again."}),
            }

    new_ver = latest_ver + 1

    # Write translation txt to OUTPUT bucket
    translation_txt_key = f"derived/{case_number}/{file_id}/translate/{target_lang}/v{new_ver}/translation.txt"
    write_text(OUTPUT_BUCKET, translation_txt_key, translated_text)

    # Write translation PDF to Amplify bucket under SAME parent path + Translate/
    translation_pdf_key = (
        f"private/{identity_id}/{parent_path}{TRANSLATE_FOLDER}/"
        f"{sanitize_base_name(base_name)}_{target_lang}_v{new_ver}_translate.pdf"
    )
    file_name = f"{sanitize_base_name(base_name)}_{target_lang}_v{new_ver}_translate"
    
    detected_languages = get_detected_languages_for_translation(
        is_transcript=is_tp,
        derived_from=derived_from,
        evidence_label=target_item.get("name") or filename,
        source_text=source_text,
    )

    pdf_bytes = build_translation_pdf_bytes(
        case_number=case_number,
        evidence_label=(target_item.get("name") or filename),
        target_lang=target_lang,
        body_text=translated_text,
        disclaimer=disclaimer,
        file_name=file_name,
        detected_languages=detected_languages,
    )

 
    source_meta = {}
    try:
        source_meta = get_s3_user_metadata(
            BUCKET,
            target_item["s3_key"]
        )
    except Exception as e:
        print("[SOURCE_METADATA_LOAD_FAILED]", str(e))

    s3.put_object(
        Bucket=BUCKET,
        Key=translation_pdf_key,
        Body=pdf_bytes,
        ContentType="application/pdf",
        Metadata=sanitize_s3_metadata(source_meta),
    )


    # Update translate map in memory
    now = datetime.now(timezone.utc).isoformat()
    versions = lang_node.get("versions") or {}
    if not isinstance(versions, dict):
        versions = {}

    versions[f"v{new_ver}"] = {
        "status": "COMPLETED",
        "txtKey": translation_txt_key,
        "pdfKey": translation_pdf_key,
        "completedAt": now,
        "sourceType": "TRANSCRIBE" if is_tp else "TEXTRACT",
        "sourceFileNamePath": target_item.get("file_name_path"),
        "sourceTranscriptVersion": transcript_version if is_tp else None,
    }

    lang_node["latest_version"] = new_ver
    lang_node["versions"] = versions
    translate_map[target_lang] = lang_node

    # Persist translate map (translate is reserved keyword -> alias #tr)
    evidence_table.update_item(
        Key={"case_number": case_number, "file_name_path": target_item["file_name_path"]},
        UpdateExpression="SET #tr = :tm, translateStatus = :ts, translateTarget = :tg, translateError = :te, file_id = if_not_exists(file_id, :fid)",
        ExpressionAttributeNames={"#tr": "translate"},
        ExpressionAttributeValues={
            ":tm": translate_map,
            ":ts": "COMPLETED",
            ":tg": target_lang,
            ":te": "",
            ":fid": file_id,
        },
    )

    # ✅ Insert translated PDF FILE row INSIDE folder (correct createFolder-style path)
    pdf_name = f"{sanitize_base_name(base_name)}_{target_lang}_v{new_ver}_translate.pdf"

    # file parent path becomes: "<parent_path>Translate/"
    file_parent_path = f"{parent_path}{TRANSLATE_FOLDER}/"
    pdf_file_name_path = f"PARENT#{file_parent_path}#NODE#{pdf_name}"

    try:
        evidence_table.put_item(
            Item={
                "case_number": case_number,
                "file_name_path": pdf_file_name_path,
                "name": pdf_name,
                "type": "FILE",
                "size": len(pdf_bytes),
                "s3_key": translation_pdf_key,
                "description": f"Translation PDF ({target_lang}) (AI-generated)",
                "created_at": now,
                "last_modified": now,
                "user_id": target_item.get("user_id"),
                "user_name": target_item.get("user_name"),
                "user_role": target_item.get("user_role"),
                "email": target_item.get("email"),
                "modified_by": target_item.get("user_name"),
                "modified_by_email": target_item.get("email"),
                "owner_user": target_item.get("owner_user", ""),
                # "modified_by": "system",
                # "modified_by_email": "system",
                # "user_id": identity_id,
                # "user_name": "system",
                # "user_role": "SYSTEM",
                "evidence_number": target_item.get("evidence_number", ""),
                "translateStatus": "COMPLETED",
                "translateTarget": target_lang,

                "derived_from": {
                    "source_file_name_path": target_item.get("file_name_path"),
                    "type": "TRANSLATION",
                    "language": target_lang,
                    "version": new_ver,
                },
                "is_deleted": False,
            },
            ConditionExpression="attribute_not_exists(case_number) AND attribute_not_exists(file_name_path)",
        )
        print("[TRANSLATION_INDEX_INSERT_OK]", pdf_file_name_path)

    except ClientError as e:
        if e.response.get("Error", {}).get("Code") == "ConditionalCheckFailedException":
            print("[TRANSLATION_INDEX_ALREADY_EXISTS]", pdf_file_name_path)
        else:
            print("[TRANSLATION_INDEX_INSERT_ERROR]", str(e))

    return {
        "statusCode": 200,
        "headers": cors(),
        "body": json.dumps(
            {
                "message": "Translation completed",
                "targetLang": target_lang,
                "version": new_ver,
                "translationTxtKey": translation_txt_key,
                "translationPdfKey": translation_pdf_key,
                "storedOnFileNamePath": target_item.get("file_name_path"),

                # debugging / UI validations
                "indexedFolderFileNamePath": f"PARENT#{parent_path}#NODE#{TRANSLATE_FOLDER}",
                "indexedPdfFileNamePath": pdf_file_name_path,
            }
        ),
    }