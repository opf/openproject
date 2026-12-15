#!/bin/sh

set -eu

status=$(curl -sS -o /dev/null -w '%{http_code}' \
  --aws-sigv4 "aws:amz:us-east-1:s3" \
  --user "${RUSTFS_ACCESS_KEY}:${RUSTFS_SECRET_KEY}" \
  -X PUT "http://rustfs:9000/${RUSTFS_BUCKET}")

case "$status" in
  200) echo "Created bucket ${RUSTFS_BUCKET}" ;;
  409) echo "Bucket ${RUSTFS_BUCKET} already exists" ;;
  *) echo "Creating bucket ${RUSTFS_BUCKET} failed with HTTP ${status}" >&2; exit 1 ;;
esac
