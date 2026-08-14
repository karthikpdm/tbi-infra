#!/bin/bash
# Large-download zip-worker. Reads a folder prefix from the evidence bucket,
# bin-packs its objects into ~CHUNK_TARGET_BYTES groups, zips each group into
# its own independently-openable archive, and uploads each chunk to the
# Delivery bucket as soon as it's ready — a chunk already uploaded survives a
# Spot interruption on a later chunk.
#
# Inputs (via AWS Batch containerOverrides.environment, set by the
# generatePreSignedUrl Lambda's SubmitJob call — see Phase 2):
#   JOB_ID, SOURCE_BUCKET, SOURCE_PREFIX, DELIVERY_BUCKET, JOBS_TABLE
set -euo pipefail

: "${JOB_ID:?JOB_ID is required}"
: "${SOURCE_BUCKET:?SOURCE_BUCKET is required}"
: "${DELIVERY_BUCKET:?DELIVERY_BUCKET is required}"
: "${JOBS_TABLE:?JOBS_TABLE is required}"
SOURCE_PREFIX="${SOURCE_PREFIX:-}"
SOURCE_KEY="${SOURCE_KEY:-}"
SOURCE_KEYS_JSON="${SOURCE_KEYS_JSON:-}"
DELIVERY_KEY="${DELIVERY_KEY:-}"
CHUNK_TARGET_BYTES="${CHUNK_TARGET_BYTES:-75000000000}"  # ~75GB, inside the 50-100GB target range
SCRATCH_DIR="${SCRATCH_DIR:-/mnt/batch-scratch}"
WORK_DIR="${SCRATCH_DIR}/${JOB_ID}"

log() { echo "[zip-worker][${JOB_ID}] $*"; }

set_status() {
  aws dynamodb update-item \
    --table-name "$JOBS_TABLE" \
    --key "{\"job_id\":{\"S\":\"${JOB_ID}\"}}" \
    --update-expression "SET #s = :s" \
    --expression-attribute-names '{"#s":"status"}' \
    --expression-attribute-values "{\":s\":{\"S\":\"$1\"}}" \
    >/dev/null
}

fail() {
  log "FAILED: $*"
  set_status "FAILED"
  exit 1
}
trap 'fail "unexpected error at line $LINENO"' ERR

log "starting: s3://${SOURCE_BUCKET}/${SOURCE_PREFIX:-$SOURCE_KEY} -> s3://${DELIVERY_BUCKET}/downloads/temp/${JOB_ID}/"
set_status "RUNNING"

if [ -n "$SOURCE_KEY" ]; then
  log "single-object delivery requested"
  mkdir -p "$WORK_DIR/single"
  aws s3 cp "s3://${SOURCE_BUCKET}/${SOURCE_KEY}" "$WORK_DIR/single/object" --only-show-errors

  DEST_KEY="${DELIVERY_KEY:-downloads/temp/${JOB_ID}/$(basename "$SOURCE_KEY")}"
  aws s3 cp "$WORK_DIR/single/object" "s3://${DELIVERY_BUCKET}/${DEST_KEY}" --only-show-errors

  TOTAL_SIZE=$(stat -c%s "$WORK_DIR/single/object")
  aws dynamodb update-item \
    --table-name "$JOBS_TABLE" \
    --key "{\"job_id\":{\"S\":\"${JOB_ID}\"}}" \
    --update-expression "SET archiveS3Keys = :k, chunkCount = :c, totalSize = :ts, #s = :s" \
    --expression-attribute-names '{"#s":"status"}' \
    --expression-attribute-values "{\":k\":{\"SS\":[\"${DEST_KEY}\"]},\":c\":{\"N\":\"1\"},\":ts\":{\"N\":\"${TOTAL_SIZE}\"},\":s\":{\"S\":\"READY\"}}" \
    >/dev/null

  rm -rf "$WORK_DIR"
  log "done — single object delivered to s3://${DELIVERY_BUCKET}/${DEST_KEY}"
  exit 0
fi

if [ -n "$SOURCE_KEYS_JSON" ]; then
  log "multi-object delivery requested"
  mkdir -p "$WORK_DIR/multi"

  # NUL-delimited and written OUTSIDE $WORK_DIR/multi (the directory that
  # gets zipped below) — a plain JSON array has no newlines to split on,
  # and writing it inside the zip source dir would bundle it into the
  # final archive. Both were bugs in the previous version of this script.
  python3 - "$WORK_DIR/keys.txt" "$SOURCE_KEYS_JSON" <<'PY'
import json, sys
out_path, payload = sys.argv[1], sys.argv[2]
keys = json.loads(payload)
with open(out_path, 'wb') as fh:
    for k in keys:
        fh.write(k.encode('utf-8'))
        fh.write(b'\0')
PY

  while IFS= read -r -d '' key; do
    [ -z "$key" ] && continue
    rel="${key#"${SOURCE_PREFIX:-}"}"
    if [ "$rel" = "$key" ]; then
      rel="$(basename "$key")"
    fi
    dest="$WORK_DIR/multi/$rel"
    mkdir -p "$(dirname "$dest")"
    aws s3 cp "s3://${SOURCE_BUCKET}/${key}" "$dest" --only-show-errors
  done < "$WORK_DIR/keys.txt"

  DEST_KEY="${DELIVERY_KEY:-downloads/temp/${JOB_ID}/download.zip}"
  ARCHIVE_LOCAL="$WORK_DIR/download.zip"
  ( cd "$WORK_DIR/multi" && zip -r -q "$ARCHIVE_LOCAL" . )
  aws s3 cp "$ARCHIVE_LOCAL" "s3://${DELIVERY_BUCKET}/${DEST_KEY}" --only-show-errors

  TOTAL_SIZE=$(python3 - "$WORK_DIR/multi" <<'PY'
import os, sys
root = sys.argv[1]
total = 0
for dirpath, _, filenames in os.walk(root):
    for name in filenames:
        total += os.path.getsize(os.path.join(dirpath, name))
print(total)
PY
)
  aws dynamodb update-item \
    --table-name "$JOBS_TABLE" \
    --key "{\"job_id\":{\"S\":\"${JOB_ID}\"}}" \
    --update-expression "SET archiveS3Keys = :k, chunkCount = :c, totalSize = :ts, #s = :s" \
    --expression-attribute-names '{"#s":"status"}' \
    --expression-attribute-values "{\":k\":{\"SS\":[\"${DEST_KEY}\"]},\":c\":{\"N\":\"1\"},\":ts\":{\"N\":\"${TOTAL_SIZE}\"},\":s\":{\"S\":\"READY\"}}" \
    >/dev/null

  rm -rf "$WORK_DIR"
  log "done — multi-object archive delivered to s3://${DELIVERY_BUCKET}/${DEST_KEY}"
  exit 0
fi

mkdir -p "$WORK_DIR/src" "$WORK_DIR/chunks"

# 1. List every object under the prefix, with size, for bin-packing.
aws s3api list-objects-v2 \
  --bucket "$SOURCE_BUCKET" \
  --prefix "$SOURCE_PREFIX" \
  --query 'Contents[].[Key,Size]' \
  --output json > "$WORK_DIR/objects.json"

OBJECT_COUNT=$(python3 -c "import json; print(len(json.load(open('$WORK_DIR/objects.json')) or []))")
if [ "$OBJECT_COUNT" -eq 0 ]; then
  log "no objects found under prefix — marking EMPTY"
  set_status "EMPTY"
  exit 0
fi

# 2. Greedily bin-pack objects into ~CHUNK_TARGET_BYTES groups so each chunk
#    is its own independently-openable zip, not an Info-ZIP split archive
#    that requires every part to reassemble.
python3 - "$WORK_DIR/objects.json" "$CHUNK_TARGET_BYTES" "$WORK_DIR/groups.json" <<'PY'
import json, sys

objects_path, target_bytes, out_path = sys.argv[1], int(sys.argv[2]), sys.argv[3]
objects = json.load(open(objects_path)) or []
objects.sort(key=lambda o: o[1], reverse=True)

groups, group_sizes = [], []
for key, size in objects:
    placed = False
    for i, gs in enumerate(group_sizes):
        if gs + size <= target_bytes:
            groups[i].append(key)
            group_sizes[i] += size
            placed = True
            break
    if not placed:
        groups.append([key])
        group_sizes.append(size)

json.dump(groups, open(out_path, "w"))
print(f"packed {len(objects)} objects into {len(groups)} chunk(s)", file=sys.stderr)
PY

CHUNK_COUNT=$(python3 -c "import json; print(len(json.load(open('$WORK_DIR/groups.json'))))")
log "assembling ${CHUNK_COUNT} chunk(s)"

ARCHIVE_KEYS=()
for i in $(seq 0 $((CHUNK_COUNT - 1))); do
  CHUNK_NUM=$(printf "%03d" "$i")
  CHUNK_DIR="$WORK_DIR/chunks/$CHUNK_NUM"
  mkdir -p "$CHUNK_DIR"

  KEYS=$(python3 -c "import json; g=json.load(open('$WORK_DIR/groups.json'))[$i]; print('\n'.join(g))")
  while IFS= read -r key; do
    [ -z "$key" ] && continue
    rel="${key#"$SOURCE_PREFIX"}"
    dest="$CHUNK_DIR/$rel"
    mkdir -p "$(dirname "$dest")"
    aws s3 cp "s3://${SOURCE_BUCKET}/${key}" "$dest" --only-show-errors
  done <<< "$KEYS"

  ARCHIVE_KEY="downloads/temp/${JOB_ID}/archive.${CHUNK_NUM}.zip"
  ARCHIVE_LOCAL="$WORK_DIR/archive.${CHUNK_NUM}.zip"

  ( cd "$CHUNK_DIR" && zip -r -q "$ARCHIVE_LOCAL" . )

  log "uploading chunk ${CHUNK_NUM} -> s3://${DELIVERY_BUCKET}/${ARCHIVE_KEY}"
  aws s3 cp "$ARCHIVE_LOCAL" "s3://${DELIVERY_BUCKET}/${ARCHIVE_KEY}" --only-show-errors

  ARCHIVE_KEYS+=("\"${ARCHIVE_KEY}\"")
  rm -rf "$CHUNK_DIR" "$ARCHIVE_LOCAL"

  # Checkpoint after every chunk upload — a Spot interruption only loses the
  # in-flight chunk; everything appended here is already durable in S3.
  aws dynamodb update-item \
    --table-name "$JOBS_TABLE" \
    --key "{\"job_id\":{\"S\":\"${JOB_ID}\"}}" \
    --update-expression "SET archiveS3Keys = :k, chunkCount = :c" \
    --expression-attribute-values "{\":k\":{\"SS\":[$(IFS=,; echo "${ARCHIVE_KEYS[*]}")]},\":c\":{\"N\":\"$((i + 1))\"}}" \
    >/dev/null
done

TOTAL_SIZE=$(python3 -c "import json; objs=json.load(open('$WORK_DIR/objects.json')) or []; print(sum(o[1] for o in objs))")

aws dynamodb update-item \
  --table-name "$JOBS_TABLE" \
  --key "{\"job_id\":{\"S\":\"${JOB_ID}\"}}" \
  --update-expression "SET #s = :s, totalSize = :ts, completedAt = :ca" \
  --expression-attribute-names '{"#s":"status"}' \
  --expression-attribute-values "{\":s\":{\"S\":\"READY\"},\":ts\":{\"N\":\"${TOTAL_SIZE}\"},\":ca\":{\"S\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"}}" \
  >/dev/null

rm -rf "$WORK_DIR"
log "done — ${CHUNK_COUNT} chunk(s), ${TOTAL_SIZE} bytes total"
