#!/usr/bin/env bash
# Watch an App Store version through App Review and ping Tim on a verdict.
#
#   tools/poll-review.sh <appStoreVersion id> <label>     # e.g. ... 1.0.4
#
# Polls appStoreVersions.appStoreState every 10 min. ASC answers 500
# UNEXPECTED_ERROR now and then while a version is IN_REVIEW, and the
# reviewSubmission endpoint is worse: an error or empty answer is never a
# verdict, only a state string is. Stops on a final state. Log in
# ~/.pubdates-review-<label>.log. Run detached: setsid nohup ... &
set -uo pipefail
VID="${1:?appStoreVersion id}"; LABEL="${2:?label}"
cd "$(dirname "$0")/.."
LOG="$HOME/.pubdates-review-$LABEL.log"
last=""
while true; do
  state=$("$HOME/bin/asc" GET "/v1/appStoreVersions/$VID?fields[appStoreVersions]=appStoreState" 2>/dev/null \
    | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["attributes"]["appStoreState"])
except Exception: print("")' 2>/dev/null)
  ts=$(date -u +%FT%TZ)
  if [ -z "$state" ]; then
    echo "$ts ERR (transient, ignored)" >> "$LOG"
  else
    echo "$ts $state" >> "$LOG"
    if [ "$state" != "$last" ] && [ -n "$last" ]; then
      case "$state" in
        READY_FOR_SALE|READY_FOR_DISTRIBUTION)
          tools/notify.sh -t "App Review" -p high "$LABEL approved and live." ;;
        PENDING_DEVELOPER_RELEASE)
          tools/notify.sh -t "App Review" -p high "$LABEL approved, waiting for release." ;;
        REJECTED|METADATA_REJECTED|DEVELOPER_REJECTED|INVALID_BINARY)
          tools/notify.sh -t "App Review" -p urgent "$LABEL: $state. Check Resolution Center." ;;
        IN_REVIEW)
          tools/notify.sh -t "App Review" "$LABEL is in review." ;;
      esac
    fi
    last="$state"
    case "$state" in
      READY_FOR_SALE|READY_FOR_DISTRIBUTION|PENDING_DEVELOPER_RELEASE|REJECTED|METADATA_REJECTED|DEVELOPER_REJECTED|INVALID_BINARY) exit 0 ;;
    esac
  fi
  sleep 600
done
