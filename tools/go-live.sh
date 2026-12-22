#!/usr/bin/env bash
# The release minute for a version whose rules are held back (RULES_HOLD):
# wait until App Review approves and the version is on sale, then delete the
# hold, deploy the full firestore rules and raise config/app.minBuild, in that
# order, and tell Tim. Run detached right after submitting:
#
#   setsid nohup tools/go-live.sh <appStoreVersion id> <build number> <label> > ~/.pubdates-golive-<label>.log 2>&1 &
#
# Polls every 5 min; an ASC error is never a verdict. PENDING_DEVELOPER_RELEASE
# (manual release) counts as approved: the rules then go first and the release
# is a second, manual step. A rejection stops the script and pings Tim.
set -uo pipefail
VID="${1:?appStoreVersion id}"; BUILD="${2:?build number}"; LABEL="${3:?label}"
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
      tools/notify.sh -t "Go live" -p urgent "$LABEL: $state. Rules NOT deployed, minBuild unchanged."; exit 1 ;;
  esac
  sleep 300
done
echo "== $LABEL approved ($state): releasing the held rules"
rm -f RULES_HOLD
tools/deploy.sh --no-gates 2>&1 | tail -5 || { tools/notify.sh -t "Go live" -p urgent "$LABEL: rules deploy FAILED, minBuild unchanged"; exit 1; }
T=$(gcloud auth print-access-token)
curl -s -X PATCH -H "Authorization: Bearer $T" -H "x-goog-user-project: beerwithme-prod" -H "Content-Type: application/json" \
  -d "{\"fields\":{\"minBuild\":{\"integerValue\":\"$BUILD\"}}}" \
  "https://firestore.googleapis.com/v1/projects/beerwithme-prod/databases/(default)/documents/config/app?updateMask.fieldPaths=minBuild" >/dev/null
echo "minBuild -> $BUILD"
git add -A RULES_HOLD && git commit -qm "Release $LABEL: RULES_HOLD lifted, full rules deployed, minBuild $BUILD

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>" && git push -q origin main
tools/notify.sh -t "Go live" -p high "$LABEL is $state: full rules deployed, minBuild $BUILD."
