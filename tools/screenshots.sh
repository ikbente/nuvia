#!/bin/bash
# Captures app screens from the simulator with demo data. Usage: screenshots.sh <Nuvia.app> <output dir>
set -euo pipefail
app="$1"; out="$2"; device="iPhone 17"; bundle="com.ikbente.nuvia"
mkdir -p "$out"

xcrun simctl boot "$device" 2>/dev/null || true
xcrun simctl bootstatus "$device" -b >/dev/null
xcrun simctl install "$device" "$app"
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100

shoot() { # name, screen
  xcrun simctl launch --terminate-running-process "$device" "$bundle" -demo YES -screen "$2" >/dev/null
  sleep 4
  xcrun simctl io "$device" screenshot "$out/$1.png" >/dev/null 2>&1
}

screens=$(grep -v '^#' "$(dirname "$0")/screens.txt")
xcrun simctl ui "$device" appearance light
for s in $screens; do shoot "light-$s" "$s"; done
xcrun simctl ui "$device" appearance dark
for s in $screens; do shoot "dark-$s" "$s"; done
xcrun simctl ui "$device" appearance light
xcrun simctl ui "$device" content_size accessibility-large
for s in today addFood; do grep -qx "$s" <<<"$screens" && shoot "large-$s" "$s"; done
ls "$out"
