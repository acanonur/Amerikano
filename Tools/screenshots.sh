#!/usr/bin/env bash
# Captures App Store screenshots from the iOS Simulator (macOS only).
#
#   Tools/screenshots.sh <Debug simulator Amerikano.app> <output dir>
#
# The Debug build understands `-screenshot <name> -shotLang tr|en` (App/Debug/ScreenshotMode.swift), so each capture is a
# fresh launch of one seeded screen. Output: <output dir>/<lang>/<device folder>/<NN-name>.jpg
# JPEG is used on purpose: App Store Connect rejects PNGs that carry an alpha channel, and the simulator writes PNGs with one.
set -euo pipefail

APP="${1:?usage: screenshots.sh path/to/Amerikano.app output-dir}"
OUT="${2:?usage: screenshots.sh path/to/Amerikano.app output-dir}"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
mkdir -p "$OUT"

# screen name -> file name (numbering = order in the App Store gallery)
SHOTS="game-mid:01-table home-continue:02-home game:03-first-turn rules:04-rules settings:05-settings newgame:06-new-game result:07-result tutorial:08-tutorial login:09-login delete:10-delete-account delete-verify:11-delete-account-verify"

echo "Available simulators:"
{ xcrun simctl list devices available | grep -E "iPhone|iPad" | sed 's/^/  /' | head -40; } || true

# udid_for "<regex>": the newest available device whose name matches the regex (exactly), or empty.
udid_for() {
  xcrun simctl list devices available -j | python3 -c '
import json, re, sys
pattern = re.compile(sys.argv[1])
found = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if "iOS" not in runtime:
        continue
    for d in devices:
        if d.get("isAvailable", True) and pattern.fullmatch(d["name"]):
            found.append((runtime, d["udid"]))
found.sort()
print(found[-1][1] if found else "")
' "$1"
}

capture_device() {
  local label="$1" folder="$2"; shift 2
  local udid="" pattern
  for pattern in "$@"; do
    udid="$(udid_for "$pattern")"
    [ -n "$udid" ] && break
  done
  if [ -z "$udid" ]; then echo "!! no simulator found for $label (patterns: $*)"; return 0; fi
  echo "== $label ($udid)"

  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 \
    --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName "" || true
  xcrun simctl install "$udid" "$APP"

  local lang entry screen file
  for lang in tr en; do
    mkdir -p "$OUT/$lang/$folder"
    for entry in $SHOTS; do
      screen="${entry%%:*}"; file="${entry##*:}"
      xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" -screenshot "$screen" -shotLang "$lang" >/dev/null
      case "$screen" in game*|result|tutorial) sleep 7;; *) sleep 4;; esac
      xcrun simctl io "$udid" screenshot --type=png "$OUT/$lang/$folder/$file.png" >/dev/null
      sips -s format jpeg -s formatOptions best "$OUT/$lang/$folder/$file.png" --out "$OUT/$lang/$folder/$file.jpg" >/dev/null
      rm "$OUT/$lang/$folder/$file.png"
    done
  done
  xcrun simctl terminate "$udid" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl shutdown "$udid" 2>/dev/null || true
}

# Required by App Store Connect: iPhone (6.9" 1320x2868 or the 6.3" 1206x2622 class) and iPad 13" (2064x2752).
capture_device "iPhone 6.9-inch" "iphone-6.9" "iPhone 17 Pro Max" "iPhone 16 Pro Max" "iPhone 15 Pro Max"
capture_device "iPhone 6.3-inch" "iphone-6.3" "iPhone 17 Pro" "iPhone 16 Pro" "iPhone 15 Pro"
capture_device "iPad 13-inch" "ipad-13" "iPad Pro 13-inch \(M5\)" "iPad Pro 13-inch \(M4\)" "iPad Pro \(12\.9-inch\).*"

echo "== Result"
find "$OUT" -name '*.jpg' | sort | while read -r f; do
  printf '%s  %sx%s\n' "${f#$OUT/}" "$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')" "$(sips -g pixelHeight "$f" | awk '/pixelHeight/{print $2}')"
done
