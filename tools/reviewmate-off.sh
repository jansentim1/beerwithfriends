#!/usr/bin/env bash
# The release minute for a version WITHOUT held rules: wait until App Review
# approves, then switch config/app.reviewMate off (leaves minBuild alone) and
# tell Tim. Run detached right after submitting:
#
#   setsid nohup tools/reviewmate-off.sh <appStoreVersion id> <label> > ~/.pubdates-golive-<label>.log 2>&1 &
#
# Polls every 5 min; an ASC error is never a verdict. A rejection stops the
# script and pings Tim (reviewMate stays on for the resubmission).
set -uo pipefail
VID="${1:?appStoreVersion id}"; LABEL="${2:?label}"
cd "$(dirname "$0")/.."
while true; do
  state=$("$HOME/bin/asc" GET "/v1/appStoreVersions/$VID?fields[appStoreVersions]=appStoreState" 2>/dev/null \
    | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["attributes"]["appStoreState"])
except Exception: print("")' 2>/dev/null)
  echo "$(date -u +%FT%TZ) $state"
  case "$state" in
    READY_FOR_SALE|READY_FOR_DISTRIBUTION|PENDING_DEVELOPER_RELEASE) break ;;
    REJECTED|METADATA_REJECTED|DEVELOPER_REJECTED|INVALID_BINARY)
      tools/notify.sh -t "Go live" -p urgent "$LABEL: $state. reviewMate left on."; exit 1 ;;
  esac
  sleep 300
done
echo "== $LABEL approved ($state): reviewMate off"
T=$(gcloud auth print-access-token)
curl -s -X PATCH -H "Authorization: Bearer $T" -H "x-goog-user-project: beerwithme-prod" -H "Content-Type: application/json" \
  -d '{"fields":{"reviewMate":{"booleanValue":false}}}' \
  "https://firestore.googleapis.com/v1/projects/beerwithme-prod/databases/(default)/documents/config/app?updateMask.fieldPaths=reviewMate" >/dev/null
echo "reviewMate -> false"
tools/notify.sh -t "Go live" -p high "$LABEL is $state: reviewMate off."
