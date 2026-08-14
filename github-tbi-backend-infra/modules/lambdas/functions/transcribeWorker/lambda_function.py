import os
import json
import time
import subprocess
import urllib.parse
import uuid

import boto3
from botocore.exceptions import ClientError

ddb = boto3.resource("dynamodb")
s3 = boto3.client("s3")
transcribe = boto3.client("transcribe")

EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"].strip()
BUCKET = os.environ["BUCKET"].strip()
TRANSCRIBE_OUTPUT_BUCKET = os.environ["TRANSCRIBE_OUTPUT_BUCKET"].strip()
TRANSCRIBE_DATA_ROLE_ARN = os.environ["TRANSCRIBE_DATA_ROLE_ARN"].strip()
TRANSCRIBE_LANGUAGE_OPTIONS = os.environ.get("TRANSCRIBE_LANGUAGE_OPTIONS", "").strip()

FFMPEG_PATH = os.environ.get("FFMPEG_PATH", "/opt/bin/ffmpeg").strip()
evidence_table = ddb.Table(EVIDENCE_TABLE)

ENHANCED_SAMPLE_RATE = os.environ.get("ENHANCED_SAMPLE_RATE", "16000").strip()
ASR_FFMPEG_FILTER = os.environ["ASR_FFMPEG_FILTER"].strip()

# ✅ Safe default language set (include Hindi + Arabic)
DEFAULT_LANG_OPTIONS = ["en-US", "hi-IN", "ar-SA", "es-US", "zh-CN"]


def _parse_language_options(raw: str):
    if not raw:
        return []
    parts = [p.strip() for p in raw.split(",") if p.strip()]
    out, seen = [], set()
    for p in parts:
        if p not in seen:
            out.append(p)
            seen.add(p)
    return out


TRANSCRIBE_MEDIA_FORMATS = {
    "mp3": "mp3",
    "wav": "wav",
    "flac": "flac",
    "m4a": "mp4",
    "aac": "aac",
    "ogg": "ogg",
    "opus": "ogg",
    "mp4": "mp4",
    "mov": "mp4",
    "mkv": "mp4",
    "avi": "mp4",
    "webm": "webm",
}


def _guess_media_format_from_key(key: str) -> str | None:
    if not key or "." not in key:
        return None
    ext = key.lower().split("?", 1)[0].rsplit(".", 1)[-1]
    return TRANSCRIBE_MEDIA_FORMATS.get(ext)


def _get_effective_language_options(msg: dict):
    # If the API call provides a language list, use that first.
    # This is important for evidence with mixed languages.
    lo = msg.get("language_options")
    if isinstance(lo, list) and lo:
        return [str(x).strip() for x in lo if str(x).strip()]

    # Otherwise use configuration from the environment.
    env_list = _parse_language_options(TRANSCRIBE_LANGUAGE_OPTIONS)
    if env_list:
        return env_list

    # If nothing is configured, fall back to default safe languages.
    return DEFAULT_LANG_OPTIONS
import os
def safe_key(key: str) -> str:
    # Decode URL encoding
    key = urllib.parse.unquote_plus(key)

    # Extract only the filename (remove any path)
    # key = os.path.basename(key)

    # Optional hardening: prevent hidden files / traversal tricks
    if ".." in key or key.startswith("/"):
        raise ValueError("Invalid S3 key")

    return key


def _download_to_tmp(bucket: str, key: str, local_path: str):
    key = urllib.parse.unquote_plus(key)
    
    safe_s3_key = safe_key(key)

    # Defensive: ensure download path is within /tmp
    local_path = os.path.abspath(local_path)
    if not local_path.startswith("/tmp/"):
        raise ValueError("Invalid local path")

    s3.download_file(bucket, safe_s3_key, local_path)


def _upload_from_tmp(bucket: str, key: str, local_path: str, content_type: str):
    safe_s3_key = safe_key(key)

    # Defensive: ensure download path is within /tmp
    local_path = os.path.abspath(local_path)
    if not local_path.startswith("/tmp/"):
        raise ValueError("Invalid local path")
    # keep this simple (no head_object to avoid extra perms/noise)
    s3.upload_file(local_path, bucket, safe_s3_key, ExtraArgs={"ContentType": content_type})


def _choose_fixed_language_from_previous(item: dict, previous_version: int) -> str | None:
    # Only reuse a fixed language if the previous version detected exactly one language.
    # For mixed-language evidence, we should keep IdentifyMultipleLanguages=True.
    tv = item.get("transcribe_versions") or {}
    if not isinstance(tv, dict):
        return None
    vobj = tv.get(f"v{previous_version}") or {}
    if not isinstance(vobj, dict):
        return None

    langs = vobj.get("detectedLanguages")
    if isinstance(langs, list):
        cleaned = [str(l).strip() for l in langs if isinstance(l, str) and l.strip()]
        if len(cleaned) == 1:
            return cleaned[0]
    return None


def _preprocess_to_clean_wav(req_id: str, input_bucket: str, input_key: str, out_bucket: str, out_key: str) -> dict:
    if not FFMPEG_PATH:
        raise RuntimeError("FFMPEG_PATH not set")

    local_in = f"/tmp/in_media_{req_id}"
    local_out = f"/tmp/cleaned_{req_id}.wav"

    t0 = time.time()
    _download_to_tmp(input_bucket, input_key, local_in)
    dl_ms = int((time.time() - t0) * 1000)

    try:
        in_size = os.path.getsize(local_in)
    except Exception:
        in_size = None

    cmd = [
        FFMPEG_PATH, "-y",
        "-i", local_in,
        "-vn",
        "-ac", "1",
        "-ar", str(ENHANCED_SAMPLE_RATE),
        "-af", ASR_FFMPEG_FILTER,
        local_out
    ]

    print("[FFMPEG_CMD]", " ".join(cmd))
    t1 = time.time()
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    ff_ms = int((time.time() - t1) * 1000)

    if proc.returncode != 0:
        err = proc.stderr.decode("utf-8", errors="ignore")
        raise RuntimeError(f"ffmpeg failed: {err[:2000]}")

    try:
        out_size = os.path.getsize(local_out)
    except Exception:
        out_size = None

    t2 = time.time()
    _upload_from_tmp(out_bucket, out_key, local_out, "audio/wav")
    up_ms = int((time.time() - t2) * 1000)

    print("[PREPROCESS_METRICS]", {
        "downloadMs": dl_ms, "ffmpegMs": ff_ms, "uploadMs": up_ms,
        "inBytes": in_size, "outBytes": out_size
    })

    return {
        "cleanedBucket": out_bucket,
        "cleanedKey": out_key,
        "sampleRate": ENHANCED_SAMPLE_RATE,
        "filter": ASR_FFMPEG_FILTER,
        "metrics": {"downloadMs": dl_ms, "ffmpegMs": ff_ms, "uploadMs": up_ms, "inBytes": in_size, "outBytes": out_size}
    }


def _update_version_node(case_number: str, file_name_path: str, version: int, patch: dict):
    vkey = f"v{version}"
    if not isinstance(case_number, str):
        raise ValueError(f"case_number must be a string")
    resp = evidence_table.get_item(Key={"case_number": case_number, "file_name_path": file_name_path})
    item = resp.get("Item") or {}

    tv = item.get("transcribe_versions") or {}
    if not isinstance(tv, dict):
        tv = {}

    node = tv.get(vkey) if isinstance(tv.get(vkey), dict) else {}
    node.update(patch)
    tv[vkey] = node

    evidence_table.update_item(
        Key={"case_number": case_number, "file_name_path": file_name_path},
        UpdateExpression="SET transcribe_versions=:tv, transcribeStatus=:ts, transcribeError=:te",
        ExpressionAttributeValues={
            ":tv": tv,
            ":ts": patch.get("status_parent", "IN_PROGRESS"),
            ":te": patch.get("error_parent", ""),
        }
    )
    return item, tv


def _translate_transcribe_error(error_msg: str) -> str:
    """
    Translate AWS Transcribe error messages into user-friendly messages.
    """
    error_lower = error_msg.lower()
    
    # Detect no-audio/parsing issues
    if any(x in error_lower for x in ["failed to parse audio", "invalid data", "no audio", "moov atom", "no streams"]):
        return "No audio detected in the file. Please ensure the evidence file contains audio content and try again."
    
    # Detect unsupported format
    if any(x in error_lower for x in ["unsupported", "format", "codec"]):
        return "The audio format in this file is not supported for transcription. Please convert to a standard format (MP3, WAV, MP4, etc.) and try again."
    
    # Detect file corruption
    if any(x in error_lower for x in ["corrupt", "damaged", "invalid"]):
        return "The evidence file appears to be corrupted or invalid. Please verify the file is not damaged and try again."
    
    # Detect access/permission issues
    if any(x in error_lower for x in ["access", "permission", "denied", "forbidden"]):
        return "Access denied when reading the file. Please check permissions and ensure the file is readable."
    
    # Detect timeout
    if any(x in error_lower for x in ["timeout", "timed out"]):
        return "Transcription took too long. Please try again or split the file into smaller segments."
    
    # Default: return original but ensure it's not too long
    max_len = 200
    if len(error_msg) > max_len:
        return error_msg[:max_len] + "..."
    return error_msg


def lambda_handler(event, context):
    records = event.get("Records") or []
    failures = []

    for r in records:
        msg_id = r.get("messageId")
        req_id = None

        try:
            body = json.loads(r.get("body") or "{}")

            # trace id from start lambda if available
            req_id = body.get("aws_request_id") or (getattr(context, "aws_request_id", None)) or str(uuid.uuid4())

            case_number = body["case_number"]
            file_name_path = body["file_name_path"]
            file_id = body["file_id"]
            s3_key = body["s3_key"]
            version = int(body["version"])
            job_name = body["job_name"]
            transcribe_json_key = body["transcribe_json_key"]
            enhanced = bool(body.get("enhanced"))

            language_options = _get_effective_language_options(body)

            print("[WORKER_START]", {
                "reqId": req_id,
                "case": case_number,
                "file_name_path": file_name_path,
                "version": version,
                "enhanced": enhanced,
                "jobName": job_name,
                "jsonKey": transcribe_json_key,
                "langOptions": language_options
            })

            # Fetch item once
            if not isinstance(case_number, str):
                raise ValueError(f"case_number must be a string")
            resp = evidence_table.get_item(Key={"case_number": case_number, "file_name_path": file_name_path})
            item = resp.get("Item") or {}

            tv = item.get("transcribe_versions") or {}
            if not isinstance(tv, dict):
                tv = {}
            vkey = f"v{version}"
            existing = tv.get(vkey) if isinstance(tv.get(vkey), dict) else {}

            # Idempotency
            st = (existing.get("status") or "").upper()
            if st in ("IN_PROGRESS", "COMPLETED"):
                print("[SKIP_ALREADY]", {"reqId": req_id, "case": case_number, "vkey": vkey, "status": st})
                continue

            # Decide whether this job should use a fixed language
            # or use AWS multi-language detection.
            language_mode = "MULTI_DETECT"
            fixed_language_code = None

            if enhanced and version >= 2:
                prev_version = version - 1
                candidate = _choose_fixed_language_from_previous(item, prev_version)

                # Only lock to a single language when the previous job clearly had one language.
                # If the previous transcript saw multiple languages, keep multi-language detection.
                if candidate and (not language_options or candidate in language_options):
                    fixed_language_code = candidate
                    language_mode = "FIXED_LANGUAGE"
                else:
                    fixed_language_code = None
                    language_mode = "MULTI_DETECT"

            preprocess_meta = {}
            media_bucket = BUCKET
            media_key = s3_key

            if enhanced:
                try:
                    cleaned_key = f"derived/{case_number}/{file_id}/transcribe/v{version}/preprocess/cleaned.wav"
                    preprocess_meta = _preprocess_to_clean_wav(req_id, BUCKET, s3_key, TRANSCRIBE_OUTPUT_BUCKET, cleaned_key)
                    media_bucket = preprocess_meta["cleanedBucket"]
                    media_key = preprocess_meta["cleanedKey"]
                    print("[ENHANCED_PREPROCESS_OK]", {"reqId": req_id, **preprocess_meta})
                except Exception as e:
                    preprocess_meta = {"error": str(e), "fallbackToOriginal": True}
                    media_bucket = BUCKET
                    media_key = s3_key
                    print("[ENHANCED_PREPROCESS_FAILED_FALLBACK]", {"reqId": req_id, "error": str(e)})

            media_uri = f"s3://{media_bucket}/{media_key}"

            # Mark IN_PROGRESS in DB
            _update_version_node(
                case_number, file_name_path, version,
                {
                    "status": "IN_PROGRESS",
                    "jobName": job_name,
                    "jsonKey": transcribe_json_key,
                    "startedAt": int(time.time()),
                    "settings": {
                        "enhanced": enhanced,
                        "sampleRate": preprocess_meta.get("sampleRate"),
                        "filter": preprocess_meta.get("filter"),
                        "languageMode": language_mode,
                        "languageCode": fixed_language_code,
                        "languageOptions": language_options
                    },
                    "mediaUsed": {"bucket": media_bucket, "key": media_key},
                    "preprocess": preprocess_meta,
                    "status_parent": "IN_PROGRESS",
                    "error_parent": "",
                }
            )

            # Start Transcribe job (needs iam:PassRole for TRANSCRIBE_DATA_ROLE_ARN)
            t_start = time.time()
            media_format = _guess_media_format_from_key(media_key)
            if not media_format:
                print("[MEDIA_FORMAT_UNKNOWN]", {"reqId": req_id, "media_key": media_key})

            # if language_mode == "FIXED_LANGUAGE":
            #     # Use a single known language when the previous transcript was single-language.
            #     req = {
            #         "TranscriptionJobName": job_name,
            #         "Media": {"MediaFileUri": media_uri},
            #         "LanguageCode": fixed_language_code,
            #         "OutputBucketName": TRANSCRIBE_OUTPUT_BUCKET,
            #         "OutputKey": transcribe_json_key,
            #         "JobExecutionSettings": {
            #             "AllowDeferredExecution": True,
            #             "DataAccessRoleArn": TRANSCRIBE_DATA_ROLE_ARN,
            #         },
            #     }
            # else:
                # For mixed or unknown language evidence, use AWS multi-language detection.
            req = {
                "TranscriptionJobName": job_name,
                "Media": {"MediaFileUri": media_uri},
                "IdentifyMultipleLanguages": True,
                "OutputBucketName": TRANSCRIBE_OUTPUT_BUCKET,
                "OutputKey": transcribe_json_key,
                "JobExecutionSettings": {
                    "AllowDeferredExecution": True,
                    "DataAccessRoleArn": TRANSCRIBE_DATA_ROLE_ARN,
                },
                "Settings": {
                    'ChannelIdentification': True,
                    'MaxSpeakerLabels': 10,
                    'ShowSpeakerLabels': True
                }
            }
            # include allowed languages to help AWS pick the correct set
            # if language_options:
            #     req["LanguageOptions"] = language_options

            if media_format:
                # Tell Transcribe the file format based on the S3 key extension.
                req["MediaFormat"] = media_format

            print("[TRANSCRIBE_START_REQ]", {
                "reqId": req_id,
                "jobName": job_name,
                "mediaUriUsed": media_uri,
                "outputKey": transcribe_json_key,
                "enhanced": enhanced,
                "languageMode": language_mode,
                "languageCode": fixed_language_code,
                "languageOptions": language_options
            })

            transcribe.start_transcription_job(**req)
            dt_ms = int((time.time() - t_start) * 1000)
            print("[TRANSCRIBE_START_OK]", {"reqId": req_id, "jobName": job_name, "startMs": dt_ms})

        except ClientError as e:
            err = e.response.get("Error", {})
            # print("[WORKER_CLIENTERROR]", {"reqId": req_id, "messageId": msg_id, "err": err})
            error_code = err.get("Code", "Unknown")
            error_msg = err.get("Message", "Unknown error")
            
            print("[WORKER_CLIENTERROR]", {"reqId": req_id, "messageId": msg_id, "code": error_code, "message": error_msg})

            # Translate the error to user-friendly message
            user_friendly_error = _translate_transcribe_error(error_msg)
            

            # Update DB to FAILED for this version
            try:
                body = json.loads(r.get("body") or "{}")
                case_number = body.get("case_number")
                file_name_path = body.get("file_name_path")
                version = int(body.get("version", 0) or 0)
                if case_number and file_name_path and version:
                    _update_version_node(
                        case_number, file_name_path, version,
                        {
                            "status": "FAILED",
                            "error": user_friendly_error,
                            "awsErrorCode": error_code,
                            "awsErrorMsg": error_msg,
                            "failedAt": int(time.time()),
                            "status_parent": "FAILED",
                            "error_parent": user_friendly_error,
                        }
                    )
            except Exception as _ignore:
                print("[ERROR_DB_UPDATE_FAILED]", {"error": str(_ignore)})

            # partial batch failure
            failures.append({"itemIdentifier": msg_id})

        except Exception as e:
            error_msg = str(e)
            print("[WORKER_ERROR]", {"reqId": req_id, "messageId": msg_id, "error": error_msg})

            # Translate generic errors to user-friendly messages
            user_friendly_error = _translate_transcribe_error(error_msg)

            # try update DB
            try:
                body = json.loads(r.get("body") or "{}")
                case_number = body.get("case_number")
                file_name_path = body.get("file_name_path")
                version = int(body.get("version", 0) or 0)
                if case_number and file_name_path and version:
                    _update_version_node(
                        case_number, file_name_path, version,
                        {
                            "status": "FAILED",
                            "error": user_friendly_error,
                            "rawError": error_msg[:500],
                            "failedAt": int(time.time()),
                            "status_parent": "FAILED",
                            "error_parent": user_friendly_error,
                        }
                    )
            except Exception as db_err:
                print("[ERROR_DB_UPDATE_FAILED]", {"error": str(db_err)})

            failures.append({"itemIdentifier": msg_id})

    # ✅ Partial batch response so only failed messages are retried.
    return {"batchItemFailures": failures}
