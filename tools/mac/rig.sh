#!/bin/bash
# The UI rig on a Mac with Xcode (Tim's MacBook, user claude), same steps as
# .github/workflows/ios-test.yml: Firebase emulators, seed, a booted iPhone
# simulator, build-for-testing, then one UI test filmed with simctl recordVideo.
#
#   [DEVICE="iPhone 17"] tools/mac/rig.sh [test] [outdir]   test: Walkthrough (default) | Populated | CaptionStrip
#
# Leaves <outdir>/<test>.mp4 and the screenshots the test saved. Emulators are
# left running for the next call (kill with `pkill -f firebase`).
set -uo pipefail
TEST=${1:-Walkthrough}
OUT=${2:-$HOME/rig-out}
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export PATH=$HOME/bin:$HOME/.local/node/bin:$HOME/.local/jdk/Contents/Home/bin:$PATH
export JAVA_HOME=${JAVA_HOME:-$HOME/.local/jdk/Contents/Home}
export FIRESTORE_EMULATOR_HOST=127.0.0.1:8085 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 FIREBASE_STORAGE_EMULATOR_HOST=127.0.0.1:9199
cd "$(dirname "$0")/../.."
mkdir -p "$OUT"

if ! curl -s http://127.0.0.1:5001 >/dev/null; then
  echo "== emulators"
  npm ci --prefix functions --silent && npm --prefix functions run build --silent
  nohup npx -y firebase-tools@15.29.0 emulators:start --only auth,firestore,storage,functions --project demo-pubdates > "$OUT/emulators.log" 2>&1 &
  for i in $(seq 1 90); do
    if curl -s http://127.0.0.1:8085 >/dev/null && curl -s http://127.0.0.1:9099 >/dev/null \
       && curl -s http://127.0.0.1:9199 >/dev/null && curl -s http://127.0.0.1:5001 >/dev/null; then echo "emulators up after $((i * 2))s"; break; fi
    sleep 2
  done
fi
echo "== seed"; node tools/rig/seed.mjs
for i in 1 2 3; do curl -s -m 60 -o /dev/null -X POST -H 'Content-Type: application/json' -d '{"data":{}}' \
  http://127.0.0.1:5001/demo-pubdates/europe-west4/getPhotoOnce && break; sleep 5; done

# The device: DEVICE (default "iPhone 17"), newest iOS runtime that has it. Never
# the alphabetical last one: on Xcode 27 that is the two-screen "iPhone Duo",
# where recordVideo needs --display and the walkthrough's layout differs.
UDID=$(xcrun simctl list devices available -j | DEVICE="${DEVICE:-iPhone 17}" python3 -c '
import sys, json, os
want = os.environ["DEVICE"]
d = json.load(sys.stdin)["devices"]; c = []
for rt, devs in d.items():
    if "iOS" not in rt: continue
    c += [(rt, x["name"], x["udid"]) for x in devs if x["name"] == want and x["isAvailable"]]
c.sort(); print(c[-1][2]); print(c[-1][:2], file=sys.stderr)')
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
for p in camera location location-always; do xcrun simctl privacy "$UDID" grant $p com.timjansen.BeerWithFriends || true; done
xcrun simctl location "$UDID" set 52.37,4.90 || true
xcrun simctl ui "$UDID" appearance light

echo "== build-for-testing"
xcodegen generate >/dev/null
xcodebuild build-for-testing -project BeerWithFriends.xcodeproj -scheme BeerWithFriends \
  -destination "id=$UDID" -derivedDataPath "$HOME/dd" -skipPackagePluginValidation -skipMacroValidation \
  CODE_SIGNING_REQUIRED=NO 2>&1 | tee "$OUT/build.log" | grep -E ' error: |BUILD' || true
grep -q 'TEST BUILD SUCCEEDED' "$OUT/build.log" || { echo "build failed"; exit 1; }

echo "== test $TEST (recording)"
rm -f "$OUT/$TEST.mp4"
xcrun simctl io "$UDID" recordVideo --codec h264 --force "$OUT/$TEST.mp4" &
REC=$!; sleep 2
TEST_RUNNER_SCREENSHOT_DIR="$OUT/screens" TEST_RUNNER_SCREENSHOT_SUFFIX="-light" \
xcodebuild test-without-building -project BeerWithFriends.xcodeproj -scheme BeerWithFriends \
  -destination "id=$UDID" -derivedDataPath "$HOME/dd" -only-testing:"PubDatesUITests/ScreenshotTests/test$TEST" \
  CODE_SIGNING_REQUIRED=NO 2>&1 | tee "$OUT/test.log" | grep -E 'Test Case|error:|failed|passed|SUCCEEDED|FAILED' || true
kill -INT $REC || true; wait $REC 2>/dev/null || true
ls -la "$OUT/$TEST.mp4"
