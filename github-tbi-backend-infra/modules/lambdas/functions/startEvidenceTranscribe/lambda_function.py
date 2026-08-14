import os
import json
import time
import re
import hashlib
import uuid
import subprocess
import urllib.parse
import boto3
from botocore.exceptions import ClientError

ddb = boto3.resource("dynamodb")
sqs = boto3.client("sqs")
s3 = boto3.client("s3")

EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"].strip()
CASE_TABLE = os.environ["CASE_TABLE"].strip()
RECEIVED_CASE_TABLE = os.environ["RECEIVED_CASE_TABLE"].strip()

BUCKET = os.environ["BUCKET"].strip()
TRANSCRIBE_OUTPUT_BUCKET = os.environ["TRANSCRIBE_OUTPUT_BUCKET"].strip()

TRANSCRIBE_QUEUE_URL = os.environ["TRANSCRIBE_QUEUE_URL"].strip()
TRANSCRIBE_LANGUAGE_OPTIONS = os.environ.get("TRANSCRIBE_LANGUAGE_OPTIONS", "").strip()
FFMPEG_PATH = os.environ.get("FFMPEG_PATH", "/opt/bin/ffmpeg").strip()
FFPROBE_PATH = os.environ.get("FFPROBE_PATH", "/opt/bin/ffprobe").strip()
FFPROBE_SAMPLE_BYTES = 10 * 1024 * 1024  # 10 MB sample for more reliable duration metadata
FFPROBE_TIMEOUT_SECONDS = 10
MAX_TRANSCRIBE_BYTES = 2 * 1024 * 1024 * 1024  # 2 GB
MAX_TRANSCRIBE_DURATION = 4 * 60 * 60  # 4 hours in seconds

evidence_table = ddb.Table(EVIDENCE_TABLE)
case_table = ddb.Table(CASE_TABLE)
receiver_table = ddb.Table(RECEIVED_CASE_TABLE)

SAFE_TMP_NAME_RE = re.compile(r"[^A-Za-z0-9._-]")

def _safe_tmp_filename_from_s3_key(key: str, default: str = "media.bin") -> str:
    """
    Create a safe filename from an S3 key for use under /tmp.
    - strips directories
    - removes control chars and path separators
    - collapses .. and .
    - allow-lists characters
    """
    if not isinstance(key, str) or not key:
        return default

    base = os.path.basename(key)  # last segment only
    base = re.sub(r"[\x00-\x1F\x7F]", "", base)  # strip control chars
    base = base.replace("/", "_").replace("\\", "_")  # hard stop on separators
    base = base.strip(" .")  # avoid "." / ".." edge cases

    # if it becomes empty or dangerous, fallback
    if not base or base in (".", ".."):
        return default

    base = SAFE_TMP_NAME_RE.sub("_", base)  # allow-list
    base = re.sub(r"_+", "_", base).strip("_")

    return base or default


# def _safe_tmp_path(filename: str) -> str:
#     """
#     Force a normalized path under /tmp only.
    
#     SECURITY: Path Traversal Prevention (CWE-22)
#     - Validates filename input to reject path traversal patterns
#     - Uses realpath() to resolve symlinks and detect escape attempts
#     - Ensures resolved path stays within /tmp
#     """
#     if not isinstance(filename, str) or not filename:
#         raise ValueError("Filename must be a non-empty string")
    
#     # Reject absolute paths and path traversal sequences
#     if filename.startswith("/") or filename.startswith("\\"):
#         raise ValueError("Filename must not be an absolute path")
    
#     if ".." in filename or filename in (".", ""):
#         raise ValueError("Filename must not contain path traversal sequences (..) or current directory (.)")
    
#     # Use realpath() to resolve symlinks and catch escape attempts
#     tmp_dir = os.path.realpath("/tmp")
#     candidate = os.path.realpath(os.path.join(tmp_dir, filename))

#     # Final validation: strictly verify resolved path is within /tmp
#     if not candidate.startswith(tmp_dir + os.sep):
#         raise ValueError("Unsafe temporary path: resolved path outside /tmp")

#     return candidate

from pathlib import Path

def _safe_tmp_path(filename: str) -> str:
    if not isinstance(filename, str) or not filename:
        raise ValueError("Filename must be a non-empty string")

    base = Path("/tmp").resolve()
    candidate = (base / filename).resolve()

    if not candidate.is_relative_to(base):
        raise ValueError("Unsafe temporary path")

    return str(candidate)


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
    except Exception as e:
        print("[OWNER_CHECK_ERROR]", str(e))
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
    except Exception as e:
        print("[SHARED_CHECK_ERROR]", str(e))
        return False


def _parse_language_options(raw: str):
    """
    Parse the configured language list string into a clean list.
    If no value is provided, return a safe default list that includes
    English, Hindi, Arabic, Spanish, and Chinese.
    """
    if raw:
        parts = [p.strip() for p in raw.split(",") if p.strip()]
        # de-duplicate while preserving order
        out, seen = [], set()
        for p in parts:
            if p not in seen:
                out.append(p)
                seen.add(p)
        return out

    # ✅ Safe default list (you can add more later)
    # Includes Hindi and Arabic + common English/Spanish + Chinese
    return ["en-US", "hi-IN", "ar-SA", "es-US", "zh-CN"]


def _safe_job_token(text: str) -> str:
    if not text:
        return "file"
    text = re.sub(r"[^A-Za-z0-9_-]", "_", text)
    text = re.sub(r"_+", "_", text).strip("_")
    return text[:50] if len(text) > 50 else text


def _make_file_id(case_number: str, file_name_path: str) -> str:
    raw = f"{case_number}|{file_name_path}".encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def _infer_content_type_from_name(name_or_key: str) -> str:
    if not name_or_key:
        return "application/octet-stream"
    lower = name_or_key.lower().split("?", 1)[0]
    ext = lower.rsplit(".", 1)[-1] if "." in lower else ""

    mapping = {
        "mp3": "audio/mpeg",
        "wav": "audio/wav",
        "m4a": "audio/mp4",
        "aac": "audio/aac",
        "flac": "audio/flac",
        "ogg": "audio/ogg",
        "opus": "audio/opus",
        "mp4": "video/mp4",
        "mov": "video/quicktime",
        "avi": "video/x-msvideo",
        "mkv": "video/x-matroska",
        "webm": "video/webm",
        "m4v": "video/x-msvideo",
    }
    return mapping.get(ext, "application/octet-stream")

import os
def safe_key(key: str) -> str:
    # # Decode URL encoding
    # key = urllib.parse.unquote_plus(key)

    # # Extract only the filename (remove any path)
    # key = os.path.basename(key)

    # # Optional hardening: prevent hidden files / traversal tricks
    # if ".." in key or key.startswith("/"):
    #     raise ValueError("Invalid S3 key")

    # return key
    
    key = urllib.parse.unquote_plus(key)

    if key.startswith("/") or ".." in key:
        raise ValueError("Invalid S3 key")

    return key


def _download_s3_sample(bucket: str, key: str, local_path: str, sample_bytes: int = FFPROBE_SAMPLE_BYTES) -> bool:
    try:
        safe_s3_key = safe_key(key)
        print('keyy: ', key)
        print('safe_s3_key: ', safe_s3_key)
        
        base = Path("/tmp").resolve()
        target = Path(local_path).resolve()

        
        if not target.is_relative_to(base):
            raise ValueError("Invalid local path: must be within /tmp")


        # SECURITY: Path Traversal Prevention (CWE-22)
        # Use realpath() to resolve all symlinks and detect escape attempts
        # tmp_dir = os.path.realpath("/tmp")
        # real_local_path = os.path.realpath(local_path)
        
        # Verify resolved path is within /tmp (prevents symlink escapes)
        # if not real_local_path.startswith(tmp_dir + os.sep):
        #     raise ValueError("Invalid local path: must be within /tmp")
        
        response = s3.get_object(Bucket=bucket, Key=safe_s3_key, Range=f"bytes=0-{sample_bytes - 1}")
        with open(target, "wb") as f:
            f.write(response["Body"].read())
        return True
    except Exception as e:
        print("[S3_SAMPLE_DOWNLOAD_FAILED]", {"bucket": bucket, "key": key, "error": str(e)})
        return False


def _get_s3_object_size(bucket: str, key: str) -> int:
    try:
        meta = s3.head_object(Bucket=bucket, Key=key)
        return int(meta.get("ContentLength", 0))
    except Exception as e:
        print("[S3_HEAD_ERROR]", str(e))
        return 0


def _run_ffprobe(local_path: str, key: str) -> float | None:
    result = subprocess.run(
        [
            FFPROBE_PATH,
            "-v", "error",
            "-show_entries", "format=duration",
            "-of", "default=noprint_wrappers=1:nokey=1",
            "-probesize", str(FFPROBE_SAMPLE_BYTES),
            "-analyzeduration", str(FFPROBE_SAMPLE_BYTES),
            local_path,
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=FFPROBE_TIMEOUT_SECONDS,
    )

    if result.returncode != 0:
        err = result.stderr.decode("utf-8", errors="ignore")
        print("[FFPROBE_ERROR]", {"key": key, "returncode": result.returncode, "error": err[:2000]})
        return None

    duration_str = result.stdout.decode("utf-8", errors="ignore").strip()
    if not duration_str:
        print("[FFPROBE_NO_DURATION]", {"key": key, "output": result.stdout.decode("utf-8", errors="ignore")})
        return None

    return float(duration_str)


def _check_has_audio_stream(local_path: str, key: str) -> bool:
    """Check if the media file has at least one audio stream."""
    try:
        result = subprocess.run(
            [
                FFPROBE_PATH,
                "-v", "error",
                "-select_streams", "a:0",
                "-show_entries", "stream=codec_type",
                "-of", "csv=p=0",
                "-probesize", str(FFPROBE_SAMPLE_BYTES),
                "-analyzeduration", str(FFPROBE_SAMPLE_BYTES),
                local_path,
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=FFPROBE_TIMEOUT_SECONDS,
        )

        if result.returncode != 0:
            err = result.stderr.decode("utf-8", errors="ignore")
            print("[FFPROBE_AUDIO_CHECK_ERROR]", {"key": key, "error": err[:500]})
            return False

        output = result.stdout.decode("utf-8", errors="ignore").strip()
        has_audio = "audio" in output.lower()
        print("[FFPROBE_AUDIO_CHECK]", {"key": key, "hasAudio": has_audio, "output": output})
        return has_audio

    except subprocess.TimeoutExpired:
        print("[FFPROBE_AUDIO_CHECK_TIMEOUT]", {"key": key})
        return False
    except Exception as e:
        print("[FFPROBE_AUDIO_CHECK_EXCEPTION]", {"key": key, "error": str(e)})
        return False


def _get_media_duration(bucket: str, key: str) -> float | None:
    if not FFPROBE_PATH or not os.path.exists(FFPROBE_PATH):
        print("[DURATION_CHECK_SKIPPED] ffprobe not found")
        return None

    size = _get_s3_object_size(bucket, key)
    safe_name = _safe_tmp_filename_from_s3_key(key)
    local_path = _safe_tmp_path(f"{uuid.uuid4()}-{safe_name}")

    try:
        if _download_s3_sample(bucket, key, local_path):
            duration = _run_ffprobe(local_path, key)
            if duration is not None:
                return duration

        if size <= 200 * 1024 * 1024:
            print("[DURATION_CHECK_RETRY_FULL]", {"key": key, "size": size})
            tmp_dir = os.path.realpath("/tmp")
            if not local_path.startswith(tmp_dir + os.sep):
                raise ValueError("Unsafe temporary path: resolved path outside /tmp")
            s3.download_file(bucket, key, local_path)
            return _run_ffprobe(local_path, key)

        print("[DURATION_CHECK_SKIPPED] cannot verify duration quickly for large file", {"key": key, "size": size})
        return None

    except subprocess.TimeoutExpired as e:
        print("[FFPROBE_TIMEOUT]", {"key": key, "timeout_seconds": FFPROBE_TIMEOUT_SECONDS, "error": str(e)})
        return None
    except Exception as e:
        print("[DURATION_CHECK_FAILED]", {"key": key, "error": str(e)})
        return None

    finally:
        try:
            os.remove(local_path)
        except Exception as e:
            print("Exception occur: ", e)

def _validate_audio_present(bucket: str, key: str) -> tuple[bool, str]:
    """
    Check if the media file has an audio stream.
    Returns (is_valid, error_message).
    """
    if not FFPROBE_PATH or not os.path.exists(FFPROBE_PATH):
        print("[AUDIO_CHECK_SKIPPED] ffprobe not found")
        return True, ""  # Skip if ffprobe unavailable

    size = _get_s3_object_size(bucket, key)
    local_path = f"/tmp/{uuid.uuid4()}-{os.path.basename(key)}"

    try:
        # Download a sample first
        if _download_s3_sample(bucket, key, local_path):
            if _check_has_audio_stream(local_path, key):
                return True, ""
            
            # Audio not found in sample, try full download if file is small enough
            if size <= 200 * 1024 * 1024:  # 200 MB
                print("[AUDIO_CHECK_RETRY_FULL]", {"key": key, "size": size})
                try:
                    tmp_dir = os.path.realpath("/tmp")
                    if not local_path.startswith(tmp_dir + os.sep):
                        raise ValueError("Unsafe temporary path: resolved path outside /tmp")
                    s3.download_file(bucket, key, local_path)
                    if _check_has_audio_stream(local_path, key):
                        return True, ""
                except Exception as e:
                    print("[AUDIO_CHECK_FULL_DOWNLOAD_ERROR]", {"key": key, "error": str(e)})

            # No audio found
            return False, (
                "No audio stream detected in the evidence file. "
                "Please transcribe a file that contains audio content (e.g., a video with audio or an audio file)."
            )

        return False, "Failed to download file for audio verification."

    except Exception as e:
        print("[AUDIO_CHECK_EXCEPTION]", {"key": key, "error": str(e)})
        return False, f"Could not verify audio content: {str(e)}"

    finally:
        try:
            os.remove(local_path)
        except Exception as e:
            print('Exception occured: ', e)

def _validate_media_limits(bucket: str, key: str) -> tuple[bool, str]:
    size = _get_s3_object_size(bucket, key)
    print("[VALIDATION_SIZE]", {"key": key, "size": size, "max_bytes": MAX_TRANSCRIBE_BYTES})
    if size > MAX_TRANSCRIBE_BYTES:
        return False, f"Evidence file is too large for transcription (over 2 GB). Actual size: {size} bytes."

    duration = _get_media_duration(bucket, key)
    print("[VALIDATION_DURATION]", {"key": key, "duration": duration, "max_seconds": MAX_TRANSCRIBE_DURATION})
    if duration is not None:
        if duration > MAX_TRANSCRIBE_DURATION:
            return False, f"Evidence duration is too long for transcription (over 4 hours). Actual duration: {duration:.1f} seconds."
    else:
        # If we cannot determine duration quickly, provide a clear error instead of timing out.
        return False, (
            "Could not verify the evidence duration quickly. "
            "Please ensure the file is less than 4 hours and retry, or split the file into smaller segments."
        )

    return True, ""


def lambda_handler(event, context):
    method = get_method(event)
    if method == "OPTIONS":
        return {"statusCode": 200, "headers": cors(), "body": ""}

    req_id = getattr(context, "aws_request_id", str(uuid.uuid4()))
    t0 = time.time()

    claims = get_claims(event)
    if not claims:
        return {"statusCode": 401, "headers": cors(), "body": json.dumps({"message": "Unauthorized"})}

    user_sub = claims.get("sub")
    case_number = (event.get("pathParameters") or {}).get("caseNumber")

    body = parse_body(event)
    file_name_path = body.get("file_name_path") or body.get("fileNamePath") or body.get("evidenceSk")

    # "force" means: allow retranscribe even if a previous transcript already exists
    force = bool(body.get("force") or body.get("retry") or body.get("retranscribe"))

    # enhanced means: use audio cleanup and a second pass for better results
    requested_enhanced = bool(body.get("enhanced") or body.get("enhancedRetranscribe") or body.get("retryEnhanced"))

    print("[REQ_START]", {
        "aws_request_id": req_id,
        "caseNumber": case_number,
        "file_name_path": file_name_path,
        "force": force,
        "requestedEnhanced": requested_enhanced,
    })

    if not case_number or not file_name_path:
        return {"statusCode": 400, "headers": cors(), "body": json.dumps({"message": "caseNumber and file_name_path required"})}

    owner_ok = is_owner_by_sub(user_sub, case_number)
    shared_ok = is_shared_read_or_write(user_sub, case_number, claims)
    print("[ACCESS_CHECK]", {"aws_request_id": req_id, "owner_ok": owner_ok, "shared_ok": shared_ok})
    if not (owner_ok or shared_ok):
        return {"statusCode": 403, "headers": cors(), "body": json.dumps({"message": "Access denied"})}

    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
 
    resp = evidence_table.get_item(Key={"case_number": case_number, "file_name_path": file_name_path})
    item = resp.get("Item")
    if not item:
        return {"statusCode": 404, "headers": cors(), "body": json.dumps({"message": "Evidence not found"})}

    s3_key = item.get("s3_key") or item.get("source_key")
    name = item.get("name") or (s3_key.split("/")[-1] if s3_key else "")
    if not s3_key:
        return {"statusCode": 400, "headers": cors(), "body": json.dumps({"message": "Missing s3_key"})}

    inferred_ct = _infer_content_type_from_name(name or s3_key).lower()
    print("[EVIDENCE]", {"aws_request_id": req_id, "name": name, "s3_key": s3_key, "contentType": inferred_ct})
    if not (inferred_ct.startswith("audio/") or inferred_ct.startswith("video/")):
        return {"statusCode": 400, "headers": cors(), "body": json.dumps({"message": "Only audio/video supported"})}

    latest_v = item.get("transcribe_latest_version")
    try:
        latest_v = int(latest_v) if latest_v is not None else 0
    except Exception:
        latest_v = 0

    current_status = (item.get("transcribeStatus") or "").upper()
    print("[VERSION_STATE]", {"aws_request_id": req_id, "latest_v": latest_v, "current_status": current_status})

    valid, validation_message = _validate_media_limits(BUCKET, s3_key)
    if not valid:
        return {"statusCode": 400, "headers": cors(), "body": json.dumps({"message": validation_message})}

    # ✅ NEW: Check if audio stream exists in the file
    has_audio, audio_error_msg = _validate_audio_present(BUCKET, s3_key)
    if not has_audio:
        print("[AUDIO_VALIDATION_FAILED]", {"aws_request_id": req_id, "error": audio_error_msg})
        return {"statusCode": 400, "headers": cors(), "body": json.dumps({"message": audio_error_msg})}

    if not force and latest_v >= 1 and current_status in ("IN_PROGRESS", "COMPLETED"):
        return {"statusCode": 409, "headers": cors(), "body": json.dumps({"message": "Transcription already exists. Use Re-Transcribe."})}

    # ✅ If first time (latest_v==0) but UI sent enhanced=True, downgrade
    # because enhanced is meant as re-transcribe improvement after baseline.
    effective_enhanced = bool(requested_enhanced and latest_v >= 1)
    if requested_enhanced and not effective_enhanced:
        print("[ENHANCED_DOWNGRADED_FIRST_RUN]", {"aws_request_id": req_id, "requestedEnhanced": True, "effectiveEnhanced": False})

    new_version = latest_v + 1
    file_id = item.get("file_id") or _make_file_id(case_number, file_name_path)

    base_no_ext = name.rsplit(".", 1)[0] if "." in name else name
    job_token = _safe_job_token(base_no_ext)
    job_name = f"tbi-{case_number}-{job_token}-v{new_version}-{int(time.time())}"

    transcribe_json_key = f"derived/{case_number}/{file_id}/transcribe/v{new_version}/transcribe-json/{job_name}.json"

    # Language options are sent to the worker and then to Transcribe.
    # This helps AWS decide the right languages for mixed-language evidence.
    language_options = _parse_language_options(TRANSCRIBE_LANGUAGE_OPTIONS)

    # Write status to DB (queued)
    ver_key = f"v{new_version}"
    now_epoch = int(time.time())

    try:
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")   
        evidence_table.update_item(
            Key={"case_number": case_number, "file_name_path": file_name_path},
            UpdateExpression="SET file_id=if_not_exists(file_id,:fid), transcribe_versions=if_not_exists(transcribe_versions,:m)",
            ExpressionAttributeValues={":fid": file_id, ":m": {}},
        )

        evidence_table.update_item(
            Key={"case_number": case_number, "file_name_path": file_name_path},
            UpdateExpression="""
                SET transcribeStatus=:ts,
                    transcribeError=:te,
                    transcribe_latest_version=:lv,
                    transcribe_versions.#vk=:vobj
            """,
            ExpressionAttributeNames={"#vk": ver_key},
            ExpressionAttributeValues={
                ":ts": "IN_PROGRESS",
                ":te": "",
                ":lv": new_version,
                ":vobj": {
                    "status": "QUEUED",
                    "jobName": job_name,
                    "jsonKey": transcribe_json_key,
                    "startedAt": now_epoch,
                    "settings": {
                        "enhanced": effective_enhanced,
                        "requestedEnhanced": requested_enhanced,
                        "languageOptions": language_options,
                        "languageMode": "MULTI_DETECT"  # worker will set FIXED_LANGUAGE if needed
                    },
                    "mediaUsed": {"bucket": BUCKET, "key": s3_key},
                },
            },
        )
    except ClientError as e:
        err = e.response.get("Error", {})
        print("[DDB_UPDATE_ERROR]", {"aws_request_id": req_id, "err": err})
        return {"statusCode": 500, "headers": cors(), "body": json.dumps({"message": "DynamoDB update failed", "awsError": err})}

    message = {
        "aws_request_id": req_id,
        "case_number": case_number,
        "file_name_path": file_name_path,
        "file_id": file_id,
        "s3_key": s3_key,
        "name": name,
        "version": new_version,
        "job_name": job_name,
        "transcribe_json_key": transcribe_json_key,
        "enhanced": effective_enhanced,
        "requested_enhanced": requested_enhanced,
        "language_options": language_options,
        "input_bucket": BUCKET,
        "output_bucket": TRANSCRIBE_OUTPUT_BUCKET
    }

    try:
        sqs.send_message(QueueUrl=TRANSCRIBE_QUEUE_URL, MessageBody=json.dumps(message))
    except ClientError as e:
        err = e.response.get("Error", {})
        print("[SQS_SEND_ERROR]", {"aws_request_id": req_id, "err": err})
        # mark failed in DB so UI doesn't stay stuck
        if not isinstance(case_number, str):
            raise ValueError(f"case_number must be a string")
        evidence_table.update_item(
            Key={"case_number": case_number, "file_name_path": file_name_path},
            UpdateExpression="SET transcribeStatus=:ts, transcribeError=:te",
            ExpressionAttributeValues={":ts": "FAILED", ":te": f"SQS send failed: {err.get('Message','Unknown')}"},
        )
        return {"statusCode": 500, "headers": cors(), "body": json.dumps({"message": "Queue send failed", "awsError": err})}


    return {
        "statusCode": 200,
        "headers": cors(),
        "body": json.dumps(
            {
                "message": "Transcribe queued",
                "version": new_version,
                "jobName": job_name,
                "enhanced": effective_enhanced,
                "requestedEnhanced": requested_enhanced,
                "languageOptions": language_options,
                "aws_request_id": req_id
            }
        ),
    }