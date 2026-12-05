#!/bin/sh
set -eu
subject="$1"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
{
  printf 'From: AION <%s>\n' "$MAIL_FROM"
  printf 'To: %s\n' "$MAIL_TO"
  printf 'Subject: %s\n' "$subject"
  printf 'Date: %s\n' "$(date -R)"
  printf 'MIME-Version: 1.0\n'
  printf 'Content-Type: text/plain; charset=utf-8\n'
  printf '\n'
  cut -c1-500
} > "$tmp"
curl --silent --show-error --fail --ssl-reqd --max-time 30 \
  --url "smtps://smtp.mx.cloudflare.net:465" \
  --user "api_token:${CF_API_TOKEN}" \
  --mail-from "$MAIL_FROM" \
  --mail-rcpt "$MAIL_TO" \
  --upload-file "$tmp"
