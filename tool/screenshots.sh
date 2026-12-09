#!/usr/bin/env bash
# Runs integration_test/screenshots_test.dart on an Android device and saves a
# PNG of the screen each time the test prints "SHOT:<name>".
#   tool/screenshots.sh <out-dir> [device-id]
# The status bar is put in demo mode (fixed clock, full battery) so runs
# compare pixel for pixel.
set -uo pipefail
OUT=${1:?usage: tool/screenshots.sh <out-dir> [device-id]}
DEVICE=${2:-emulator-5554}
APP_ID=${APP_ID:-com.hudu.deen}
ADB="adb -s $DEVICE"
mkdir -p "$OUT"

demo() { $ADB shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
$ADB shell settings put global sysui_demo_allowed 1
demo enter
demo clock -e hhmm 0941
demo battery -e level 100 -e plugged false
demo network -e wifi show -e level 4
demo network -e mobile show -e datatype none -e level 4
demo notifications -e visible false
$ADB shell cmd uimode night no >/dev/null

# Allow notifications as soon as the app is installed, so the system prompt
# never covers the screen
( for _ in $(seq 1 900); do
    $ADB shell pm grant "$APP_ID" android.permission.POST_NOTIFICATIONS >/dev/null 2>&1 && break
    sleep 0.5
  done ) &
GRANT=$!

# flutter test relays the app's prints to stdout as they happen
flutter test integration_test/screenshots_test.dart -d "$DEVICE" --reporter expanded |
  while IFS= read -r line; do
    echo "$line"
    case "$line" in
      *SHOT:*)
        name=${line##*SHOT:}
        name=${name//[$'\r ']/}
        $ADB exec-out screencap -p > "$OUT/$name.png"
        echo "captured $name"
        ;;
    esac
  done
STATUS=${PIPESTATUS[0]}

kill $GRANT 2>/dev/null
demo exit
exit $STATUS
