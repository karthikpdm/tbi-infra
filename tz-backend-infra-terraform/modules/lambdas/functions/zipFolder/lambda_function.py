import os
import boto3
from botocore.config import Config
from boto3.dynamodb.conditions import Key, Attr   # 👈 added Attr
from zipstream import ZipStream

# SigV4 — required because your bucket is KMS-encrypted
s3 = boto3.client("s3", config=Config(signature_version="s3v4"))
dynamodb = boto3.resource("dynamodb")

BUCKET = os.environ["BUCKET"]
JOBS_TABLE = os.environ["ZIP_JOBS_TABLE"]
jobs_table = dynamodb.Table(JOBS_TABLE)

# 👇 NEW — evidence table (to check which files are NOT deleted)
EVIDENCE_TABLE = os.environ["EVIDENCE_TABLE"]
evidence_table = dynamodb.Table(EVIDENCE_TABLE)

PART_SIZE = 8 * 1024 * 1024   # 8 MB multipart chunks


def set_status(job_id, status, extra=None):
    expr = "SET #s = :s"
    names = {"#s": "status"}
    values = {":s": status}
    if extra:
        for k, v in extra.items():
            expr += f", {k} = :{k}"
            values[f":{k}"] = v
    jobs_table.update_item(
        Key={"job_id": job_id},
        UpdateExpression=expr,
        ExpressionAttributeNames=names,
        ExpressionAttributeValues=values,
    )


def collect_files_with_delimiter(root_prefix):
    """Walk an S3 folder using Delimiter='/' (files + subfolders)."""
    results = []

    def _walk(prefix):
        token = None
        while True:
            kwargs = {"Bucket": BUCKET, "Prefix": prefix, "Delimiter": "/"}
            if token:
                kwargs["ContinuationToken"] = token
            resp = s3.list_objects_v2(**kwargs)

            # files at this level
            for obj in resp.get("Contents", []):
                key = obj["Key"]
                if key.endswith("/"):        # skip folder placeholder
                    continue
                rel = key[len(root_prefix):] # preserves subfolder structure
                results.append((rel, key))

            # subfolders -> recurse
            for cp in resp.get("CommonPrefixes", []):
                _walk(cp["Prefix"])

            token = resp.get("NextContinuationToken")
            if not token:
                break

    _walk(root_prefix)
    return results


def get_active_s3_keys(case_number, children_prefix):
    """
    Return the set of s3_keys that are NOT soft-deleted (live in DynamoDB).
    Used to skip files that were deleted (recycle bin) but still exist in S3.
    """
    active = set()
    last_key = None
    while True:
        kwargs = {
            "KeyConditionExpression": Key("case_number").eq(case_number)
                & Key("file_name_path").begins_with(children_prefix),
            "FilterExpression": Attr("is_deleted").ne(True),   # skip deleted
        }
        if last_key:
            kwargs["ExclusiveStartKey"] = last_key
        resp = evidence_table.query(**kwargs)
        for item in resp.get("Items", []):
            if item.get("s3_key"):
                active.add(item["s3_key"])
        last_key = resp.get("LastEvaluatedKey")
        if not last_key:
            break
    return active


def lambda_handler(event, context):
    print("ZIP WORKER event:", event)

    job_id          = event["job_id"]
    root_prefix     = event["root_prefix"]
    zip_key         = event["zip_key"]
    case_number     = event.get("case_number")        # 👈 NEW
    children_prefix = event.get("children_prefix")     # 👈 NEW

    set_status(job_id, "RUNNING")

    try:
        # 1. FIND all files (S3 delimiter walk)
        files = collect_files_with_delimiter(root_prefix)
        print(f"Found {len(files)} files in S3 under {root_prefix}")

        # 1b. 👇 NEW — filter out soft-deleted files (recycle bin)
        if case_number and children_prefix:
            active_keys = get_active_s3_keys(case_number, children_prefix)
            before = len(files)
            files = [(rel, s3key) for (rel, s3key) in files if s3key in active_keys]
            print(f"After removing deleted files: {len(files)} of {before}")

        if not files:
            set_status(job_id, "EMPTY")
            return

        # 2. Build a streaming zip
        zs = ZipStream()
        for rel, s3key in files:
            obj = s3.get_object(Bucket=BUCKET, Key=s3key)
            zs.add(obj["Body"], rel)

        # 3. Multipart-upload the zip stream to S3
        mpu = s3.create_multipart_upload(Bucket=BUCKET, Key=zip_key)
        parts, part_no, buf = [], 1, bytearray()
        try:
            for chunk in zs:
                buf.extend(chunk)
                if len(buf) >= PART_SIZE:
                    p = s3.upload_part(Bucket=BUCKET, Key=zip_key, PartNumber=part_no,
                                       UploadId=mpu["UploadId"], Body=bytes(buf))
                    parts.append({"PartNumber": part_no, "ETag": p["ETag"]})
                    part_no += 1
                    buf = bytearray()
            if buf:  # final leftover part
                p = s3.upload_part(Bucket=BUCKET, Key=zip_key, PartNumber=part_no,
                                   UploadId=mpu["UploadId"], Body=bytes(buf))
                parts.append({"PartNumber": part_no, "ETag": p["ETag"]})
            s3.complete_multipart_upload(
                Bucket=BUCKET, Key=zip_key, UploadId=mpu["UploadId"],
                MultipartUpload={"Parts": parts},
            )
        except Exception:
            s3.abort_multipart_upload(Bucket=BUCKET, Key=zip_key, UploadId=mpu["UploadId"])
            raise

        # 4. Mark READY
        set_status(job_id, "READY", {"zip_key": zip_key})
        print(f"ZIP READY: {zip_key}")

    except Exception as e:
        print("ZIP FAILED:", str(e))
        set_status(job_id, "FAILED", {"err": str(e)})
        raise