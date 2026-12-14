#!/bin/bash
# Captures app screens from a booted simulator. Usage: screenshots.sh <Nuvia.app> <output dir>
# SCREENS="addMenu photoDish" takes only these screens of screens.txt.
set -euo pipefail
app="$1"; out="$2"; device="${DEVICE:-iPhone 17}"; bundle="com.ikbente.nuvia"
list="$(dirname "$0")/screens.txt"
mkdir -p "$out"

xcrun simctl uninstall "$device" "$bundle" || true
xcrun simctl install "$device" "$app"
xcrun simctl privacy "$device" grant camera "$bundle"
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100

shoot() { # name, screen, demo data (YES or NO), language, further launch arguments
  xcrun simctl launch --terminate-running-process "$device" "$bundle" -demo "$3" -screen "$2" \
    -AppleLanguages "(${4:-en})" -AppleLocale "$([[ ${4:-en} == fr ]] && echo fr_FR || echo en_US)" ${5:-} >/dev/null
  sleep 4
  # A slow runner may still show an empty or moving screen: wait until two pictures are the same.
  local size=0 last
  for _ in {1..12}; do
    last=$size
    xcrun simctl io "$device" screenshot "$out/$1.png" >/dev/null 2>&1
    size=$(stat -f %z "$out/$1.png")
    if (( size == last && size > 80000 )); then break; fi
    sleep 1
  done
  echo "$(date +%T) $1"
}

xcrun simctl ui "$device" appearance light
# First launch with the real on-disk database, still empty.
[[ -n ${SCREENS:-} ]] || for s in diary progress recipes; do shoot "empty-$s" "$s" NO; done

while read -r screen variants; do
  [[ -z ${SCREENS:-} || " $SCREENS " == *" $screen "* ]] || continue
  for variant in $variants; do
    extra=""
    case "$variant" in
      end|frend) extra="-end YES" ;;
      plum|ocean|terracotta|graphite) extra="-theme $variant -end YES" ;;
      dark) xcrun simctl ui "$device" appearance dark ;;
      large) xcrun simctl ui "$device" content_size accessibility-large ;;
    esac
    shoot "$variant-$screen" "$screen" YES "$([[ $variant == fr* ]] && echo fr || echo en)" "$extra" </dev/null
    xcrun simctl ui "$device" appearance light
    xcrun simctl ui "$device" content_size large
  done
done < <(grep -v '^#' "$list")
