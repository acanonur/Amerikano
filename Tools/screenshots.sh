#!/usr/bin/env bash
# Captures App Store screenshots from the iOS Simulator (macOS only).
#
#   Tools/screenshots.sh <Debug simulator Amerikano.app> <output dir>
#
# The Debug build understands `-screenshot <name> -shotLang tr|en` (App/Debug/ScreenshotMode.swift), so each capture is a
# fresh launch of one seeded screen. Output: <output dir>/<lang>/<device folder>/<NN-name>.jpg
# JPEG is used on purpose: App Store Connect rejects PNGs that carry an alpha channel, and the simulator writes PNGs with one.
#
# Optional environment variables (used by the layout check workflow to run a quick subset):
#   SHOT_DEVICES  space separated device keys     default: "iphone-6.9 iphone-6.3 ipad-13"
#                 keys: iphone-6.9 iphone-6.3 ipad-13 iphone-16e (390x844, like iPhone 12-15) iphone-air (420x912)
#                       iphone-se (375x667) iphone-large-text (390x844 with the letters turned up, as many older people have it)
#   SHOT_LANGS    space separated languages       default: "tr en"
#   SHOT_SCREENS  space separated screen names    default: the store set (see SHOTS below)
#   SHOT_ONCE     1 = one round of pictures, without looking for messages of the system (for checks: half the time)
set -euo pipefail

APP="${1:?usage: screenshots.sh path/to/Amerikano.app output-dir}"
OUT="${2:?usage: screenshots.sh path/to/Amerikano.app output-dir}"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
mkdir -p "$OUT"

DEVICES="${SHOT_DEVICES:-iphone-6.9 iphone-6.3 ipad-13}"
LANGS="${SHOT_LANGS:-tr en}"

# screen name -> file name (numbering = order in the App Store gallery, which takes ten; the last three are only for checking)
STORE_SHOTS="table:01-table question:02-question opening:03-opening home-continue:04-home won:05-result newgame:06-new-game lobby-quick-host:07-random-table tutorial:08-tutorial settings:09-settings rules:10-rules login:11-login delete:12-delete-account delete-verify:13-delete-account-verify"
# extra screens that are only used for layout checks
EXTRA_SHOTS="first-turn:20-first-turn first-play:21-first-play new-group:22-new-group game-over:23-game-over arrange:24-arrange leave:25-leave flight-draw:26-flight-draw flight-open:27-flight-open flight-throw:28-flight-throw hint:29-hint marked:30-marked help:36-help goal:37-goal scores:38-scores groups:39-groups lay-off:40-where late:41-late lobby-quick:31-lobby-quick-guest lobby-friends:32-lobby-friends lobby-friends-host:33-lobby-host online-menu:34-online-menu online-guest:35-online-guest lesson-2:42-lesson-goal lesson-3:43-lesson-draw lesson-4-done:44-lesson-arranged lesson-5:45-lesson-open lesson-6:46-lesson-tray lesson-6-done:47-lesson-opened lesson-7:48-lesson-throw home-table:49-home-table result:50-result first-wins:51-first-wins table-5:52-table-of-five result-5:53-result-of-five scores-5:54-scores-of-five table-3:55-table-of-three over-5:56-game-over-of-five hand-5:57-hand-of-five time-tray:58-time-tray time-panel:59-time-panel time-up:60-time-up"
ALL_SHOTS="$STORE_SHOTS $EXTRA_SHOTS"
SCREENS="${SHOT_SCREENS:-}"
for screen in $SCREENS; do
  case " $ALL_SHOTS" in *" $screen:"*) ;; *) echo "::error::no screen is called $screen"; exit 1;; esac
done

# device key -> simulator name patterns (regular expressions, '|' separates the alternatives, newest runtime wins)
patterns_for() {
  case "$1" in
    iphone-6.9) echo 'iPhone 17 Pro Max|iPhone 16 Pro Max|iPhone 15 Pro Max' ;;
    iphone-6.3) echo 'iPhone 17 Pro|iPhone 16 Pro|iPhone 15 Pro' ;;
    ipad-13)    echo 'iPad Pro 13-inch \(M5\)|iPad Pro 13-inch \(M4\)|iPad Pro \(12\.9-inch\).*' ;;
    iphone-16e|iphone-large-text) echo 'iPhone 16e|iPhone 17e' ;;
    iphone-se)  echo 'iPhone SE \(3rd generation\)' ;;
    iphone-air) echo 'iPhone Air' ;;
    *) echo "" ;;
  esac
}

{ echo "Available simulators:"; xcrun simctl list devices available | grep -E "iPhone|iPad" | sed 's/^/  /' | head -60; } || true

# udid_for "<regex>": the newest available device whose name matches the regex exactly, or empty.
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

file_size() { stat -f%z "$1" 2>/dev/null || echo 0; }

# top_fingerprint <png>: a checksum of the top part of a picture, where messages of the system slide in.
top_fingerprint() {
  local png="$1" top="${1%.png}-top.png" w h
  w="$(sips -g pixelWidth "$png" | awk '/pixelWidth/{print $2}')"
  h="$(sips -g pixelHeight "$png" | awk '/pixelHeight/{print $2}')"
  if sips --cropToHeightWidth $((h * 18 / 100)) "$w" --cropOffset 0 0 "$png" --out "$top" >/dev/null 2>&1; then
    md5 -q "$top"; rm -f "$top"
  else
    echo "crop-failed"
  fi
}

# photograph <udid> <screen> <lang> <picture without its ending>: starts the app on that screen, waits and takes the picture (.jpg).
# TOP is then the checksum of its top part. A picture that is (almost) one flat colour means that the app had not drawn anything
# yet, because a shared Mac is slow: then it waits longer and tries again.
photograph() {
  local udid="$1" screen="$2" lang="$3" png="$4.png" jpg="$4.jpg" attempt delay pid
  TOP="no picture $RANDOM"
  case "$screen" in
    flight*) delay=9;;                                # half way: the card is on its way for 14 seconds
    game*|result*|over*|won|tutorial|lesson*) delay=7;;
    *) delay=4;;
  esac
  for attempt in 1 2 3 4; do
    # -AppleLanguages: the words that come from iOS (the Sign in with Apple button) are in the same language.
    pid="$(xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" -screenshot "$screen" -shotLang "$lang" -AppleLanguages "($lang)" | sed 's/.*: *//' || true)"
    sleep "$delay"
    delay=$((delay + 6))                              # for the next attempt
    xcrun simctl io "$udid" screenshot --type=png "$png" >/dev/null 2>&1 || continue
    TOP="$(top_fingerprint "$png")"
    sips -s format jpeg -s formatOptions best "$png" --out "$jpg" >/dev/null
    rm -f "$png"
    # A program of the simulator is an ordinary program of this Mac. If it has ended, the picture shows the home screen.
    if [[ "$pid" =~ ^[0-9]+$ ]] && ! kill -0 "$pid" 2>/dev/null; then
      echo "::error::The app closed itself: $screen ($lang, $udid)"
      CLOSED=$((CLOSED + 1))
      return 0
    fi
    # Every real screen is far above 200 KB at full resolution; a blank launch screen is ~130 KB.
    if [ "$(file_size "$jpg")" -ge 200000 ]; then return 0; fi
    echo "   (attempt $attempt: $screen looked blank, waiting longer)"
  done
  echo "!! $screen did not come out cleanly on $udid"
}

capture_device() {
  local key="$1" label="$1" udid="" pattern patterns
  IFS='|' read -r -a patterns <<< "$(patterns_for "$key")"
  for pattern in "${patterns[@]}"; do
    [ -z "$pattern" ] && continue
    udid="$(udid_for "$pattern")"
    [ -n "$udid" ] && break
  done
  # The newest system still runs on the iPhone SE, but Xcode no longer lists one by default.
  if [ -z "$udid" ] && [ "$key" = iphone-se ]; then
    udid="$(xcrun simctl create "iPhone SE (3rd generation)" com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation || true)"
  fi
  if [ -z "$udid" ]; then echo "!! no simulator found for $key"; return 0; fi
  echo "== $label ($udid), $(xcrun simctl list devices | awk -v id="$udid" '/^-- /{r=$0} index($0, id){print r}')"

  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 \
    --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName "" || true
  local letters=large   # the normal size
  if [ "$key" = iphone-large-text ]; then letters=extra-extra-extra-large; fi
  xcrun simctl ui "$udid" content_size "$letters" || true
  xcrun simctl install "$udid" "$APP"

  # Warm-up: the very first launch on a freshly booted simulator is slow; do it once and ignore the result.
  xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" -screenshot login -shotLang tr >/dev/null || true
  sleep 12

  local wanted="$STORE_SHOTS" lang entry screen shot open left
  if [ -n "$SCREENS" ]; then
    wanted=""
    for entry in $ALL_SHOTS; do case " $SCREENS " in *" ${entry%%:*} "*) wanted="$wanted $entry";; esac; done
  fi
  # A message of the system ("Ready for Apple Intelligence", some minutes after the first start) covers the top of a screen, on a slow
  # Mac for a long time. So there are two rounds, minutes apart, and a picture only counts when an earlier one had the same top.
  for lang in $LANGS; do
    mkdir -p "$OUT/$lang/$key"
    open="$wanted"
    for _ in 1 2 3 4; do
      left=""
      for entry in $open; do
        screen="${entry%%:*}"; shot="$OUT/$lang/$key/${entry##*:}"
        photograph "$udid" "$screen" "$lang" "$shot"
        if [ -n "${SHOT_ONCE:-}" ] || [[ $screen == flight* ]]; then continue; fi       # a card that flies is never twice at the same place
        if ! grep -qxF "$TOP" "$shot.tops" 2>/dev/null; then left="$left $entry"; fi
        echo "$TOP" >> "$shot.tops"
      done
      open="$left"
      if [ -z "$open" ]; then break; fi
    done
    rm -f "$OUT/$lang/$key"/*.tops
    for entry in $open; do echo "::error::${entry##*:} ($lang, $key) was never twice the same at the top"; UNCLEAR=1; done
  done
  xcrun simctl terminate "$udid" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl shutdown "$udid" 2>/dev/null || true
}

CLOSED=0; UNCLEAR=0
for device in $DEVICES; do capture_device "$device"; done

echo "== Result"
find "$OUT" -name '*.jpg' | sort | while read -r f; do
  printf '%s  %sx%s  %s bytes\n' "${f#$OUT/}" "$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')" \
    "$(sips -g pixelHeight "$f" | awk '/pixelHeight/{print $2}')" "$(file_size "$f")"
done

if [ "$CLOSED" != 0 ]; then
  echo "== The app closed itself $CLOSED times. What it was doing:"
  sleep 20                                            # the reports are written a little later
  python3 "$(dirname "$0")/crash_reports.py" || true
  exit 1
fi
exit $UNCLEAR
