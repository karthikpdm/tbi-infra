import os
import json
import re
import urllib.parse
from io import BytesIO
from datetime import datetime, timezone
from decimal import Decimal
from xml.sax.saxutils import escape as xml_escape
import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError
from xml.sax.saxutils import escape as xml_escape
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfbase.cidfonts import UnicodeCIDFont
from reportlab.platypus import Paragraph
from reportlab.lib.styles import ParagraphStyle


def safe_paragraph_text(text: str) -> str:
    # Correct escaping for ReportLab Paragraph (NO double-escaping)
    return xml_escape(text or "", entities={'"': '&quot;', "'": '&#39;'})

# ---------------- Fonts (Layer) ----------------


FONT_DIR = "/opt/python/fonts"
_FONTS_READY = False

SAFE_DISPLAY_RE = re.compile(r"[^A-Za-z0-9 .,_-]")

def sanitize_display_text(s: str) -> str:
    s = (s or "")
    s = re.sub(r"[\x00-\x1F\x7F]", "", s)
    s = SAFE_DISPLAY_RE.sub("_", s)
    return s[:200]

SAFE_CASE_RE = re.compile(r"[^A-Za-z0-9_-]")

def sanitize_case_number(case_number: str) -> str:
    case_number = (case_number or "")
    case_number = re.sub(r"[\x00-\x1F\x7F]", "", case_number)
    case_number = SAFE_CASE_RE.sub("_", case_number)
    return case_number[:64] or "case"


SAFE_PATH_SEG_RE = re.compile(r"[^A-Za-z0-9/_\.-]")

def sanitize_parent_path(p: str) -> str:
    p = (p or "").strip()
    p = re.sub(r"[\x00-\x1F\x7F]", "", p)
    p = SAFE_PATH_SEG_RE.sub("_", p)
    p = p.lstrip("/").replace("..", "_")
    return p

pdfmetrics.registerFont(
    TTFont("NotoThai", "NotoSansThai-Regular.ttf")
)

SPEAKER_MAP = {
    "spk_0": "Speaker 1",
    "spk_1": "Speaker 2",
    "spk_2": "Speaker 3",
    "spk_3": "Speaker 4",
    "spk_4": "Speaker 5",
    "spk_5": "Speaker 6",
    "spk_6": "Speaker 7",
    "spk_7": "Speaker 8",
    "spk_8": "Speaker 9",
    "spk_9": "Speaker 10",
    "spk_10": "Speaker 11",
    "spk_11": "Speaker 12",
    "spk_12": "Speaker 13",
    "spk_13": "Speaker 14",
    "spk_14": "Speaker 15",
    "spk_15": "Speaker 16",
    "spk_16": "Speaker 17",
    "spk_17": "Speaker 18",
    "spk_18": "Speaker 19",
    "spk_19": "Speaker 20",
}


SUPPORTED_LANGUAGES = {
    # Latin (NotoSans)
    "en", "id", "fr", "de", "es", "pt", "it", "nl",

    # Devanagari
    "hi", "mr", "ne",

    # Arabic
    "ar", "ur", "fa",

    # Hebrew
    "he", "iw",

    # Thai
    "th",

    # Cherokee
    "chr",

    # CJK (CID fonts)
    "zh", "zh-cn", "zh-tw", "ja", "ko",
}


def classify_languages(detected_languages: list[str]):
    supported = []
    unsupported = []

    for lc in detected_languages or []:
        base = lc.split("-")[0].lower()
        if base in SUPPORTED_LANGUAGES:
            supported.append(lc)
        else:
            unsupported.append(lc)

    return supported, unsupported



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

    try:
        pdfmetrics.registerFont(UnicodeCIDFont("STSong-Light"))
        pdfmetrics.registerFont(UnicodeCIDFont("MSung-Light"))
        pdfmetrics.registerFont(UnicodeCIDFont("HeiseiMin-W3"))
        pdfmetrics.registerFont(UnicodeCIDFont("HYSMyeongJo-Medium"))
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


def _font_for_text(text: str, detected_languages: list | None = None) -> str:
    # Choose a font for the PDF based on detected languages or the text script.
    # This helps the PDF show non-Latin text correctly.
    if isinstance(detected_languages, list) and detected_languages:
        return font_for_lang(detected_languages[0])

    # Detect common script ranges in the transcript text
    if any("\u0900" <= ch <= "\u097F" for ch in (text or "")):
        return "NotoSansDeva"
    if any("\u0600" <= ch <= "\u06FF" for ch in (text or "")):
        return "NotoSansArabic"
    if any("\u0590" <= ch <= "\u05FF" for ch in (text or "")):
        return "NotoSansHebrew"
    if any("\u0E00" <= ch <= "\u0E7F" for ch in (text or "")):
        return "NotoSansThai"
    if any("\u4E00" <= ch <= "\u9FFF" for ch in (text or "")):
        return "STSong-Light"
    if any("\u3040" <= ch <= "\u30FF" for ch in (text or "")):
        return "HeiseiMin-W3"
    if any("\u1100" <= ch <= "\u11FF" or "\uAC00" <= ch <= "\uD7AF" for ch in (text or "")):
        return "HYSMyeongJo-Medium"
    
    if any("\u0C00" <= ch <= "\u0C7F" for ch in (text or "")):
        return "NotoSansTelugu"


    return "NotoSans"


# ---------------- AWS clients/resources ----------------

s3 = boto3.client("s3")
ddb = boto3.resource("dynamodb")

EVIDENCE_TABLE_NAME = os.environ["EVIDENCE_TABLE"].strip()
AMPLIFY_BUCKET = os.environ["BUCKET"].strip()
OUTPUT_BUCKET = os.environ["OUTPUT_BUCKET"].strip()

evidence_table = ddb.Table(EVIDENCE_TABLE_NAME)

TRANSCRIBE_FOLDER = "Transcribe"


# ---------------- Helpers ----------------

def is_transcribe_output_json(key: str) -> bool:
    return (
        isinstance(key, str)
        and key.startswith("derived/")
        and "/transcribe-json/" in key
        and key.endswith(".json")
    )


def parse_case_fileid_version_from_key(key: str):
    parts = key.split("/")
    if len(parts) < 7:
        return None, None, None

    if parts[0] != "derived":
        return None, None, None

    case_number = parts[1]
    file_id = parts[2]

    ver_part = parts[4]
    if not ver_part.startswith("v"):
        return None, None, None

    try:
        version = int(ver_part[1:])
    except Exception:
        return None, None, None

    return case_number, file_id, version


def read_json(bucket: str, key: str) -> dict:
    obj = s3.get_object(Bucket=bucket, Key=key)
    raw = obj["Body"].read().decode("utf-8", errors="ignore")
    return json.loads(raw)


def write_text(bucket: str, key: str, text: str):
    s3.put_object(
        Bucket=bucket,
        Key=key,
        Body=(text or "").encode("utf-8"),
        ContentType="text/plain; charset=utf-8",
    )
    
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


def extract_identity_id_from_s3_key(s3_key: str):
    if not s3_key:
        return None
    parts = s3_key.split("/")
    if len(parts) >= 3 and parts[0] == "private":
        return parts[1]
    return None


def base_name_from_filename(filename: str):
    if not filename:
        return ""
    if "." in filename:
        return filename.rsplit(".", 1)[0]
    return filename


def sanitize_base_name(name: str):
    if not name:
        return "file"
    name = re.sub(r"[^A-Za-z0-9 _-]", "_", name)
    name = re.sub(r"[ _]+", "_", name).strip("_")
    return name or "file"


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
    return sanitize_display_text(truncated_name + ellipsis + ext)



def extract_parent_path_from_file_name_path(file_name_path: str, case_number: str) -> str:
    safe_case = sanitize_case_number(case_number)

    if not file_name_path or not case_number:
        return xml_escape(f"{safe_case}/")

    prefix = f"PARENT#{case_number}/"
    if not file_name_path.startswith(prefix):
        return xml_escape(f"{safe_case}/")

    rest = file_name_path[len(prefix):]
    if "/#NODE#" in rest:
        folder_part = sanitize_parent_path(rest.split("/#NODE#")[0])
        if folder_part:
            return xml_escape(f"{safe_case}/{folder_part}/")
        return xml_escape(f"{safe_case}/")

    return xml_escape(f"{safe_case}/")




def build_transcript_pdf_key(identity_id: str, parent_path: str, base_name: str, version: int) -> str:
    base = sanitize_base_name(base_name)
    parent_path = (parent_path or "").lstrip("/")
    return f"private/{identity_id}/{parent_path}{TRANSCRIBE_FOLDER}/{base}_v{version}_transcript.pdf", f"{base}_v{version}_transcript"


def ensure_folder_entry_db_only(
    case_number: str,
    parent_path: str,
    folder_name: str,
):
    """
    System-created folder (Transcribe / Translate).
    Must ALWAYS be owned by SYSTEM.
    """
    if not case_number or not parent_path or not folder_name:
        return

    now = datetime.now(timezone.utc).isoformat()
    folder_file_name_path = f"PARENT#{parent_path}#NODE#{folder_name}"

    try:
        evidence_table.put_item(
            Item={
                "case_number": case_number,
                "file_name_path": folder_file_name_path,
                "name": folder_name,
                "type": "FOLDER",

                # ✅ SYSTEM ownership
                "user_id": "system",
                "user_name": "system",
                "user_role": "SYSTEM",
                "email": "",

                "created_at": now,
                "last_modified": now,
                "modified_by": "system",
                "is_deleted": False,
            },
            ConditionExpression=(
                "attribute_not_exists(case_number) "
                "AND attribute_not_exists(file_name_path)"
            ),
        )
        print("[SYSTEM_FOLDER_CREATED]", folder_file_name_path)

    except ClientError as e:
        if e.response.get("Error", {}).get("Code") == "ConditionalCheckFailedException":
            print("[SYSTEM_FOLDER_ALREADY_EXISTS]", folder_file_name_path)
        else:
            print("[SYSTEM_FOLDER_CREATE_ERROR]", str(e))


# ---------------- Multi-language parsing ----------------

def _extract_detected_languages(payload: dict):
    results = payload.get("results", {}) if isinstance(payload, dict) else {}
    langs = []

    li = results.get("language_identification")
    if isinstance(li, list):
        for x in li:
            if isinstance(x, dict) and x.get("language_code"):
                langs.append(x["language_code"])

    items = results.get("items", [])
    if isinstance(items, list):
        for it in items:
            if isinstance(it, dict):
                lc = it.get("language_code")
                if lc:
                    langs.append(lc)

    out, seen = [], set()
    for lc in langs:
        if lc not in seen:
            out.append(lc)
            seen.add(lc)
    return out


def _build_transcript_text(payload: dict) -> str:
    results = payload.get("results", {}) if isinstance(payload, dict) else {}
    items = results.get("items", [])
    print('itemsss: ', items)
    if isinstance(items, list) and items:
        buf = ""
        for it in items:
            if not isinstance(it, dict):
                continue
            alts = it.get("alternatives", [])
            content = ""
            if isinstance(alts, list) and alts:
                content = alts[0].get("content", "")
            if not content:
                continue

            item_type = it.get("type", "pronunciation")
            if item_type == "punctuation":
                buf += content
            else:
                buf = (buf + " " + content) if buf else content
        return buf.strip()

    try:
        res = results.get("transcripts", [{}])[0].get("transcript", "") or ""
        print('resss: ', res)
        return res
    except Exception:
        return ""


def analyze_transcript_quality(payload: dict):
    results = payload.get("results", {}) if isinstance(payload, dict) else {}
    items = results.get("items", [])

    confidences = []
    if isinstance(items, list):
        for it in items:
            if not isinstance(it, dict):
                continue
            if (it.get("type") or "").lower() != "pronunciation":
                continue
            alts = it.get("alternatives", [])
            if not (isinstance(alts, list) and alts):
                continue
            try:
                confidences.append(float(alts[0].get("confidence", 0.0)))
            except Exception as e:
                print("Exception occur: ", e)
                continue

    if not confidences:
        return {
            "avg_confidence": 0.0,
            "low_pct": 100.0,
            "very_low_pct": 100.0,
            "score": 0,
            "label": "POOR",
        }

    n = len(confidences)
    avg_conf = sum(confidences) / n
    low_pct = sum(1 for c in confidences if c < 0.85) * 100.0 / n
    very_low_pct = sum(1 for c in confidences if c < 0.70) * 100.0 / n

    score = int(avg_conf * 100 - low_pct * 0.2 - very_low_pct * 0.3)
    score = max(0, min(100, score))

    if score >= 90:
        label = "EXCELLENT"
    elif score >= 80:
        label = "GOOD"
    elif score >= 70:
        label = "FAIR"
    else:
        label = "POOR"

    return {
        "avg_confidence": round(avg_conf, 3),
        "low_pct": round(low_pct, 2),
        "very_low_pct": round(very_low_pct, 2),
        "score": score,
        "label": label,
    }

def speaker_separated_lines(transcribe_json: dict):
    channels = transcribe_json["results"]["channel_labels"]["channels"]

    lines = []
    current_speaker = None
    buffer = []

    for ch in channels:
        for item in ch["items"]:
            if item["type"] != "pronunciation":
                continue

            speaker = item.get("speaker_label", "unknown")
            word = item["alternatives"][0]["content"]

            # Speaker change → flush buffer
            if speaker != current_speaker:
                if buffer:
                    lines.append((current_speaker, " ".join(buffer)))
                buffer = [word]
                current_speaker = speaker
            else:
                buffer.append(word)

    # Flush last
    if buffer:
        lines.append((current_speaker, " ".join(buffer)))

    return lines

def speaker_lines_to_text(
    speaker_lines: list[tuple[str, str]],
    speaker_map: dict | None = None,
):
    out = []
    for spk, text in speaker_lines:
        label = speaker_map.get(spk, spk) if speaker_map else spk
        out.append(f"{label}: {text}")
    return out



def speaker_blocks_with_language(payload: dict):
    blocks = []

    current = {
        "speaker": None,
        "words": [],
        "lang_counts": {}
    }

    for ch in payload.get("results", {}).get("channel_labels", {}).get("channels", []):
        for item in ch.get("items", []):
            if item.get("type") != "pronunciation":
                continue

            speaker = item.get("speaker_label", "unknown")
            lang = item.get("language_code")
            word = item.get("alternatives", [{}])[0].get("content", "")

            if not word:
                continue

            if speaker != current["speaker"]:
                if current["words"]:
                    blocks.append(current)

                current = {
                    "speaker": speaker,
                    "words": [word],
                    "lang_counts": {lang: 1} if lang else {}
                }
            else:
                current["words"].append(word)
                if lang:
                    current["lang_counts"][lang] = current["lang_counts"].get(lang, 0) + 1

    if current["words"]:
        blocks.append(current)

    return blocks


def dominant_language(lang_counts: dict) -> str | None:
    if not lang_counts:
        return None
    return max(lang_counts, key=lang_counts.get)


def font_for_block(block: dict, fallback_text: str) -> str:
    lang = dominant_language(block.get("lang_counts", {}))

    if lang:
        base = lang.split("-")[0].lower()
        font = font_for_lang(base)
        if font in pdfmetrics.getRegisteredFontNames():
            return font

    # # fallback to script detection
    # return _font_for_text(fallback_text)
    
    font = _font_for_text(fallback_text)

    # ✅ FINAL GUARANTEED SAFE FALLBACK
    return font if font in pdfmetrics.getRegisteredFontNames() else "NotoSans"



def normalize_text(t: str) -> str:
    return re.sub(r"\s+", " ", (t or "").strip()).lower()


def font_for_filename(filename: str, detected_languages: list | None = None) -> str:
    # Prefer detected languages if available
    if detected_languages:
        base = detected_languages[0].split("-")[0].lower()
        font = font_for_lang(base)
        if font in pdfmetrics.getRegisteredFontNames():
            return font

    # Fallback to script detection
    return _font_for_text(filename)


# ---------------- PDF generation (Transcript PDF) ----------------
def build_transcript_pdf_bytes(
    case_number: str,
    evidence_label: str,
    body_text: str,
    version: int,
    quality: dict,
    enhanced: bool,
    sample_rate: str | None = None,
    detected_languages: list | None = None,
    supported_languages: list | None = None,
    unsupported_languages: list | None = None,
    speaker_lines: list[str] | None = None,
    payload: dict | None = None,
    file_name: str | None = None,
) -> bytes:
    from reportlab.pdfgen import canvas
    from reportlab.lib.pagesizes import A4
    from reportlab.lib import colors

    ensure_fonts_registered()
    # body_font = _font_for_text(body_text, detected_languages)
    blocks = speaker_blocks_with_language(payload)
    # print('body_font: ', body_font)
    # body_font = "NotoThai"
    # print('pdfmetrics.getRegisteredFontNames(): ', pdfmetrics.getRegisteredFontNames())
    # if body_font not in pdfmetrics.getRegisteredFontNames():
    #     body_font = "Helvetica"


    buffer = BytesIO()
    try:
        c = canvas.Canvas(buffer, pagesize=A4)
        c.setTitle(file_name)
        w, h = A4

        left = 50
        right = 50
        top = h - 60
        line_gap = 14

        c.setFont("Helvetica-Bold", 16)
        c.drawCentredString(w / 2, top, "TBI - DEMS")

        c.setFont("Helvetica-Bold", 11)
        c.drawCentredString(
            w / 2, top - 24, "Official Transcription Report (Audio/Video Evidence)"
        )
        y = top - 60

        now_date = datetime.now(timezone.utc).strftime("%d %B %Y")
        now_time = datetime.now(timezone.utc).strftime("%H:%M:%S")

        c.setFont("Helvetica-Bold", 10)
        c.drawString(left, y, "Date of Transcription:")
        c.setFont("Helvetica", 10)
        c.drawString(left + 125, y, now_date)
        y -= line_gap

        c.setFont("Helvetica-Bold", 10)
        c.drawString(left, y, "Time of Transcription:")
        c.setFont("Helvetica", 10)
        c.drawString(left + 125, y, now_time)
        y -= line_gap + 14

        table_x = left
        table_w = w - left - right
        header_h = 18
        row_h = 22
        col_w = table_w / 2

        filename_font = font_for_filename(evidence_label, detected_languages)

        if filename_font not in pdfmetrics.getRegisteredFontNames():
            filename_font = "NotoSans"
        style = ParagraphStyle(
            name="EvidenceCell",
            fontName=filename_font,
            fontSize=10,
            leading=12,
            alignment=1,  # center
        )

        para = Paragraph(safe_paragraph_text(evidence_label), style)

        cell_width = col_w - 8
        _, para_height = para.wrap(cell_width, 10_000)

        min_row_h = 22
        row_h = max(min_row_h, para_height + 8)

        cell_width = col_w
        cell_height = row_h

        c.setFillColor(colors.lightgrey)
        c.rect(table_x, y - header_h, table_w, header_h, stroke=1, fill=1)
        c.setFillColor(colors.black)

        c.setFont("Helvetica-Bold", 9.5)
        c.drawCentredString(table_x + col_w * 0.5, y - 13, "Case Number")
        c.drawCentredString(table_x + col_w * 1.5, y - 13, "Evidence File")

        c.rect(table_x, y - header_h - row_h, table_w, row_h, stroke=1, fill=0)
        c.line(table_x + col_w, y, table_x + col_w, y - header_h - row_h)

        # c.setFont("Helvetica", 10)
        value_y = y - header_h - 15
        c.drawCentredString(table_x + col_w * 0.5, value_y, case_number or "—")
        # Truncate long filenames for clean PDF display
        # truncated_label = truncate_filename(evidence_label or "—", max_length=50)
        # filename_font = font_for_filename(truncated_label, detected_languages)

        cell_bottom_y = y - header_h - row_h
        # para_y = value_y - ((cell_height - para_height) / 2)
        para_y = cell_bottom_y + (cell_height - para_height) / 2

        # para.wrapOn(c, cell_width - 8, cell_height)
        para.drawOn(c, table_x + col_w + 4, para_y)

        # if filename_font not in pdfmetrics.getRegisteredFontNames():
        #     filename_font = "Helvetica"  # last‑resort fallback
        # c.setFont(filename_font, 10)
        # c.drawCentredString(table_x + col_w * 1.5, value_y, truncated_label)

        y -= header_h + row_h + 30

        c.setFillColor(colors.lightgrey)
        c.rect(left, y - 74, w - left - right, 74, stroke=0, fill=1)
        c.setFillColor(colors.black)

        enhanced_text = "YES" if enhanced else "NO"
        sr_text = str(sample_rate) if sample_rate else "—"
        detected_text = ", ".join(detected_languages) if detected_languages else "Unknown"

        c.setFont("Helvetica-Bold", 10)
        c.drawString(
            left + 10,
            y - 18,
            f"Transcription Quality (Automated Indicator) - Version v{version}",
        )
        c.setFont("Helvetica", 10)
        c.drawString(
            left + 10,
            y - 36,
            f"Average Confidence: {quality.get('avg_confidence')}  |  Score: {quality.get('score')}/100  |  Label: {quality.get('label')}",
        )
        c.setFont("Helvetica", 9)

        c.drawString(
            left + 10,
            y - 52,
            f"Low confidence (<0.85): {quality.get('low_pct')}%  |  Very low (<0.70): {quality.get('very_low_pct')}%",
        )
        c.drawString(
            left + 10,
            y - 66,
            f"Enhanced Retranscribe Applied: {enhanced_text}  |  Audio Sample Rate: {sr_text} Hz",
        )
        y -= 105

        y -= 20
        c.setFont("Helvetica-Bold", 10)
        c.drawString(left, y, "Detected Languages:")

        y -= 14
        c.setFont("Helvetica", 10)
        detected_text = ", ".join(detected_languages) if detected_languages else "Unknown"
        c.drawString(left + 15, y, detected_text)
        print("unsupported_languages: ", unsupported_languages)

        if unsupported_languages:
            y -= 20
            c.setFont("Helvetica-Bold", 10)
            c.setFillColor(colors.red)
            c.drawString(left, y, "Unsupported Languages Notice")

            y -= 14
            c.setFont("Helvetica", 9)
            c.setFillColor(colors.black)

            warning = (
                "The following detected language(s) are not currently supported for "
                "PDF text rendering and may not appear correctly in the transcript: "
                + ", ".join(unsupported_languages)
            )

            for ln in _wrap_words(warning, max_chars=100):
                c.drawString(left + 15, y, ln)
                y -= 12

        y -= 15
        print("y: ", y)
        if y < 120:  # adjust threshold if needed
            c.showPage()
            y = top
            c.setFont("Helvetica", 10)

        c.setFont("Helvetica-BoldOblique", 11)
        c.drawString(left, y, "Transcribed Content")
        y -= line_gap + 12

        c.setFont("Helvetica", 10)
        c.drawString(left, y, "[Start of Transcription]")
        y -= line_gap + 12

        # c.setFont(body_font, 10)

        for block in blocks:
            speaker = block["speaker"]
            text = " ".join(block["words"])
            font = font_for_block(block, text)

            c.setFont(font, 10)

            line = f"{speaker}: {text}"
            wrapped = _wrap_words(line, max_chars=75)

            for ln in wrapped:
                c.drawString(left + 20, y, ln)
                y -= line_gap

                if y < 90:
                    c.showPage()
                    y = top
                    c.setFont(font, 10)

        # if speaker_lines:
        #     for line in speaker_lines:
        #         wrapped = _wrap_words(line, max_chars=75)
        #         for ln in wrapped:
        #             c.drawString(left + 20, y, ln)
        #             y -= line_gap

        #             if y < 90:
        #                 c.showPage()
        #                 y = top
        #                 c.setFont(body_font, 10)

        # else:
        #     lines = _wrap_preserve_paragraphs(body_text, max_chars=75)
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

        # y -= 6
        # if y < 110:
        #     c.showPage()
        #     y = top
        #     c.setFont(body_font, 10)

        c.drawString(left, y, "[End of Transcription]")
        y -= line_gap + 28

        disclaimer = (
            "Disclaimer: This document was generated using AWS AI services (Amazon Transcribe). "
            "The quality score is an automated indicator derived from word-level confidence values and may require human review."
        )

        # c.setFont(body_font, 9)
        # for ln in _wrap_words(disclaimer, max_chars=110):
        #     c.drawString(left, y, ln)
        #     y -= 12
        #     if y < 60:
        #         c.showPage()
        #         y = top
        #         c.setFont(body_font, 9)

        c.save()

        buffer.seek(0)
        return buffer.read()
    finally:
        buffer.close()


# ---------------- DynamoDB lookup ----------------

def find_source_item_by_file_id(case_number: str, file_id: str):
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

        for it in resp.get("Items", []):
            if (it.get("file_id") or "") != file_id:
                continue
            if (it.get("type") or "").upper() == "FOLDER":
                continue
            if it.get("derived_from"):
                continue
            return it

        start_key = resp.get("LastEvaluatedKey")
        if not start_key:
            break

    return None


def to_dynamodb_safe(value):
    if isinstance(value, float):
        return Decimal(str(value))
    if isinstance(value, dict):
        return {k: to_dynamodb_safe(v) for k, v in value.items()}
    if isinstance(value, list):
        return [to_dynamodb_safe(v) for v in value]
    return value


def speaker_lines_to_plain_text(speaker_lines: list[str]) -> str:
    return "\n".join(speaker_lines)



# ---------------- Lambda handler ----------------

def lambda_handler(event, context):
    print("[EVENT]", json.dumps(event))

    records = event.get("Records", [])
    if not records:
        return {"statusCode": 200, "body": "No records"}

    for r in records:
        s3info = r.get("s3", {})
        bucket = (s3info.get("bucket", {}) or {}).get("name")
        key = (s3info.get("object", {}) or {}).get("key")

        if not bucket or not key:
            print("[SKIP] Missing bucket/key")
            continue

        key = urllib.parse.unquote_plus(key)

        if not is_transcribe_output_json(key):
            print("[SKIP] Not transcribe json:", key)
            continue

        case_number, file_id, version = parse_case_fileid_version_from_key(key)
        if not case_number or not file_id or not version:
            print("[SKIP] Could not parse case/file/version:", key)
            continue

        payload = read_json(bucket, key)
        # transcript_text = _build_transcript_text(payload)
        
        speaker_lines_raw = speaker_separated_lines(payload)
        speaker_lines = speaker_lines_to_text(
            speaker_lines_raw,
            speaker_map=SPEAKER_MAP
        )

        # print('transcript_text: ', speaker_lines)
        
        transcript_text = speaker_lines_to_plain_text(speaker_lines)
        print("transcript_text:\n", transcript_text)

        detected_langs = _extract_detected_languages(payload)
        print('detected_langs: ', detected_langs)
        supported_langs, unsupported_langs = classify_languages(detected_langs)
        quality_float = analyze_transcript_quality(payload)   # use for PDF
        quality_ddb = to_dynamodb_safe(quality_float)         # use for DynamoDB
        source_item = find_source_item_by_file_id(case_number, file_id)
        if not source_item:
            print("[ERROR] Source item not found for case/file_id:", case_number, file_id)
            continue

        tv = source_item.get("transcribe_versions") or {}
        if not isinstance(tv, dict):
            tv = {}

        vkey = f"v{version}"
        existing = tv.get(vkey) if isinstance(tv.get(vkey), dict) else {}

        if isinstance(existing, dict) and (existing.get("status") or "").upper() == "COMPLETED":
            print("[SKIP] Already completed:", case_number, vkey)
            continue

        settings = existing.get("settings") if isinstance(existing, dict) else {}
        if not isinstance(settings, dict):
            settings = {}

        enhanced = bool(settings.get("enhanced"))
        sample_rate = settings.get("sampleRate")

        identity_id = extract_identity_id_from_s3_key(source_item.get("s3_key", "")) or source_item.get("user_id") or "system"
        base_name = base_name_from_filename(source_item.get("name") or "evidence")
        parent_path = extract_parent_path_from_file_name_path(source_item.get("file_name_path", ""), case_number)

        ensure_folder_entry_db_only(
            case_number=case_number,
            parent_path=parent_path,
            folder_name=TRANSCRIBE_FOLDER,
            # user_role="SYSTEM",
            # user_name="system",
            # user_id="system",
        )

        txt_key = f"derived/{case_number}/{file_id}/transcribe/v{version}/transcript.txt"
        write_text(OUTPUT_BUCKET, txt_key, transcript_text)

        pdf_key, file_name = build_transcript_pdf_key(identity_id, parent_path, base_name, version)

        try:
            pdf_bytes = build_transcript_pdf_bytes(
                case_number=case_number,
                evidence_label=(source_item.get("name") or base_name),
                body_text="",
                speaker_lines=speaker_lines, 
                payload=payload,
                version=version,
                quality=quality_float,
                enhanced=enhanced,
                sample_rate=str(sample_rate) if sample_rate is not None else None,
                detected_languages=detected_langs,
                supported_languages=supported_langs,
                unsupported_languages=unsupported_langs,
                file_name=file_name,
            )
        except Exception as e:
            
            error_msg = str(e)
            print("[LAMBDA_ERROR]", error_msg)

            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")
            evidence_table.update_item(
                Key={
                    "case_number": case_number,
                    "file_name_path": source_item["file_name_path"],
                },
                UpdateExpression="SET transcribeStatus=:ts, transcribeError=:te",
                ExpressionAttributeValues={
                    ":ts": "FAILED",
                    ":te": error_msg[:500],
                },
            )

            # rethrow so CloudWatch still logs it
            raise

        
        source_meta = {}
        try:
            source_meta = get_s3_user_metadata(
                AMPLIFY_BUCKET,
                source_item["s3_key"]
            )
        except Exception as e:
            print("[SOURCE_METADATA_LOAD_FAILED]", str(e))

        s3.put_object(
            Bucket=AMPLIFY_BUCKET,
            Key=pdf_key,
            Body=pdf_bytes,
            ContentType="application/pdf",
            Metadata=sanitize_s3_metadata(source_meta),
        )


        now_iso = datetime.now(timezone.utc).isoformat()

        node = existing if isinstance(existing, dict) else {}
        node.update({
            "status": "COMPLETED",
            "jsonKey": key,
            "txtKey": txt_key,
            "pdfKey": pdf_key,
            "quality": quality_ddb,
            "detectedLanguages": detected_langs,
            "completedAt": now_iso,
            "settings": settings,
        })
        tv[vkey] = node

        latest_v = source_item.get("transcribe_latest_version")
        try:
            latest_v = int(latest_v) if latest_v is not None else 0
        except Exception:
            latest_v = 0

        new_latest = max(latest_v, version)

        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")
 
        evidence_table.update_item(
            Key={"case_number": case_number, "file_name_path": source_item["file_name_path"]},
            UpdateExpression="SET transcribe_versions=:tv, transcribeStatus=:ts, transcribeError=:te, transcribe_latest_version=:lv",
            ExpressionAttributeValues={
                ":tv": tv,
                ":ts": "COMPLETED",
                ":te": "",
                ":lv": new_latest,
            },
        )

        pdf_name = f"{sanitize_base_name(base_name)}_v{version}_transcript.pdf"
        file_parent_path = f"{parent_path}{TRANSCRIBE_FOLDER}/"
        pdf_file_name_path = f"PARENT#{file_parent_path}#NODE#{pdf_name}"

        try:
            evidence_table.put_item(
                Item={
                    "case_number": case_number,
                    "file_name_path": pdf_file_name_path,
                    "name": pdf_name,
                    "type": "FILE",
                    "size": len(pdf_bytes),
                    "s3_key": pdf_key,
                    "description": "Transcript PDF (AI-generated)",

                    # ✅ USER METADATA FROM SOURCE EVIDENCE
                    "user_id": source_item.get("user_id"),
                    "user_name": source_item.get("user_name"),
                    "user_role": source_item.get("user_role"),
                    "email": source_item.get("email"),
                    "owner_user": source_item.get("owner_user", ""),
                    "created_at": now_iso,
                    "last_modified": now_iso,
                    "modified_by": source_item.get("user_name"),
                    "modified_by_email": source_item.get("email"),

                    "evidence_number": source_item.get("evidence_number", ""),
                    "transcribeStatus": "COMPLETED",

                    "derived_from": {
                        "source_file_name_path": source_item.get("file_name_path"),
                        "type": "TRANSCRIPT",
                        "version": version,
                    },

                    "is_deleted": False,
                },
                ConditionExpression="attribute_not_exists(case_number) AND attribute_not_exists(file_name_path)",
            )



            print("[TRANSCRIPT_INDEX_INSERT_OK]", pdf_file_name_path)

        except ClientError as e:
            if e.response.get("Error", {}).get("Code") == "ConditionalCheckFailedException":
                print("[TRANSCRIPT_INDEX_ALREADY_EXISTS]", pdf_file_name_path)
            else:
                print("[TRANSCRIPT_INDEX_INSERT_ERROR]", str(e))

        print("[DONE]", case_number, vkey, "pdf:", pdf_key, "enhanced:", enhanced, "quality:", quality_float)


    return {"statusCode": 200, "body": "Processed"}