#!/bin/bash
# Usage: portal.sh check | portal.sh upload <zip> | portal.sh describe <markdown file>
# check asks the mod portal whether the key works. upload publishes a version, and creates the
# mod on the portal the first time. describe puts the file's text on the mod's portal page.
# Needs FACTORIO_API_KEY from https://factorio.com/profile with the usages "ModPortal: Publish Mods"
# (first release only), "ModPortal: Upload Mods" and "ModPortal: Edit Mods".
set -euo pipefail
cd "$(dirname "$0")/.."
MOD=$(jq -r .name info.json); P=https://mods.factorio.com/api
SOURCE=https://github.com/yjmrobert/$MOD; CATEGORY=content; LICENSE=default_gnulgplv3
fail() { echo "::error::$*"; exit 1; }
why() { jq -r '"\(.error): \(.message)"' <<< "$1" 2>/dev/null || head -c 300 <<< "$1"; }
[ -n "${FACTORIO_API_KEY:-}" ] || fail "The FACTORIO_API_KEY secret is not set in the repository settings."
# The header goes through stdin so the key never shows up in a process list.
post() { curl -sS -H @- "$@" <<< "Authorization: Bearer $FACTORIO_API_KEY"; }
exists() { [ "$(curl -sS -o /dev/null -w '%{http_code}' "$P/mods/$MOD")" = 200 ]; }
case "$1" in
describe)
  [ -s "$2" ] || fail "$2 is missing or empty"
  R=$(post --form-string "mod=$MOD" --form-string "description=$(cat "$2")" "$P/v2/mods/edit_details")
  [ "$(jq -r '.success // empty' <<< "$R" 2>/dev/null)" = true ] || fail "The mod portal did not take the description: $(why "$R")"
  echo "Updated the portal page of $MOD from $2" ;;
check)
  if exists; then E=releases/init_upload; else E=init_publish; fi
  R=$(post --form-string "mod=$MOD" "$P/v2/mods/$E")
  [ -n "$(jq -r '.upload_url // empty' <<< "$R" 2>/dev/null)" ] || fail "The mod portal refused the key for $E: $(why "$R")"
  echo "The mod portal accepts the key for $MOD ($E)" ;;
upload)
  ZIP=$2; V=$(basename "$ZIP" .zip); V=${V##*_}
  if exists; then
    # The portal never replaces a version, so a rerun skips one that is already there.
    if curl -fsS --retry 3 "$P/mods/$MOD" | jq -e --arg v "$V" 'any(.releases[]; .version == $v)' > /dev/null; then
      echo "$V is already on the mod portal, nothing to upload"; exit 0
    fi
    R=$(post --form-string "mod=$MOD" "$P/v2/mods/releases/init_upload")
    URL=$(jq -r '.upload_url // empty' <<< "$R" 2>/dev/null); [ -n "$URL" ] || fail "The mod portal refused: $(why "$R")"
    R=$(curl -sS -F "file=@$ZIP;type=application/zip" "$URL")
  else
    R=$(post --form-string "mod=$MOD" "$P/v2/mods/init_publish")
    URL=$(jq -r '.upload_url // empty' <<< "$R" 2>/dev/null); [ -n "$URL" ] || fail "The mod portal refused to create $MOD: $(why "$R"). The key needs the \"ModPortal: Publish Mods\" usage."
    R=$(curl -sS -F "file=@$ZIP;type=application/zip" --form-string "description=$(cat portal-description.md)" --form-string "category=$CATEGORY" --form-string "license=$LICENSE" --form-string "source_url=$SOURCE" "$URL")
  fi
  [ "$(jq -r '.success // empty' <<< "$R" 2>/dev/null)" = true ] || fail "Upload failed: $(why "$R")"
  echo "Uploaded $MOD $V (sha1 $(sha1sum "$ZIP" | cut -d' ' -f1))" ;;
*) fail "unknown command $1" ;;
esac
