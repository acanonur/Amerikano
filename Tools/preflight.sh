#!/usr/bin/env bash
# Checks a built Amerikano.app against the App Store upload rules that can be verified offline.
#
#   Tools/preflight.sh path/to/Amerikano.app            # sanity checks (CI runs this on every build)
#   Tools/preflight.sh path/to/Amerikano.app --release  # strict: also fails on leftover placeholders and old SDKs
#
# macOS only (uses PlistBuddy and sips). Exit code 0 = no failures.
set -u

APP="${1:?usage: preflight.sh path/to/Amerikano.app [--release]}"
RELEASE=0
[ "${2:-}" = "--release" ] && RELEASE=1

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PB=/usr/libexec/PlistBuddy
INFO="$APP/Info.plist"
fail=0

ok()   { printf '  ok    %s\n' "$*"; }
bad()  { printf '  FAIL  %s\n' "$*"; fail=1; }
warn() { printf '  warn  %s\n' "$*"; }
# In --release mode a warning is a failure.
strict() { if [ "$RELEASE" = 1 ]; then bad "$*"; else warn "$*"; fi; }
get()  { "$PB" -c "Print :$1" "$INFO" 2>/dev/null; }

[ -f "$INFO" ] || { echo "No Info.plist in $APP"; exit 2; }

echo "== Info.plist =="
ver="$(get CFBundleShortVersionString)"; build="$(get CFBundleVersion)"
case "$ver" in ''|*'$('*) bad "CFBundleShortVersionString is '$ver' (should be the real version)";; *) ok "version $ver";; esac
case "$build" in ''|*'$('*) bad "CFBundleVersion is '$build' (should be the real build number)";; *) ok "build number $build";; esac

bid="$(get CFBundleIdentifier)"
case "$bid" in ''|*'$('*) bad "bundle identifier is '$bid'";; *) ok "bundle identifier $bid";; esac

[ "$(get ITSAppUsesNonExemptEncryption)" = "false" ] && ok "ITSAppUsesNonExemptEncryption = NO" \
  || bad "ITSAppUsesNonExemptEncryption is missing (App Store Connect would ask the export question on every upload)"

[ "$(get CFBundleDisplayName)" = "Bir El Daha" ] && ok "display name Bir El Daha" || warn "display name is '$(get CFBundleDisplayName)'"

locs="$("$PB" -c 'Print :CFBundleLocalizations' "$INFO" 2>/dev/null | tr -d ' \n')"
case "$locs" in *tr*en*|*en*tr*) ok "localizations declared: en, tr";; *) bad "CFBundleLocalizations should list en and tr (found: $locs)";; esac

ipad="$("$PB" -c 'Print :UISupportedInterfaceOrientations~ipad' "$INFO" 2>/dev/null)"
missing=""
for o in Portrait PortraitUpsideDown LandscapeLeft LandscapeRight; do
  echo "$ipad" | grep -qx "[[:space:]]*UIInterfaceOrientation$o" || missing="$missing $o"
done
[ -z "$missing" ] && ok "iPad lists all four orientations (ITMS-90474)" || bad "iPad orientations missing:$missing (ITMS-90474)"

minos="$(get MinimumOSVersion)"
[ -n "$minos" ] && ok "minimum iOS $minos" || warn "MinimumOSVersion not found"

icon="$(get CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName)"
[ "$icon" = "AppIcon" ] && ok "app icon set is wired (AppIcon)" || bad "CFBundleIcons does not reference AppIcon (found '$icon')"
[ -f "$APP/Assets.car" ] && ok "Assets.car present" || bad "Assets.car missing"

echo "== Privacy =="
if [ -f "$APP/PrivacyInfo.xcprivacy" ]; then ok "PrivacyInfo.xcprivacy is in the bundle"; else bad "PrivacyInfo.xcprivacy is not in the bundle"; fi

echo "== Online sign-in configuration =="
if [ -f "$APP/GoogleService-Info.plist" ]; then
  gid="$(get GIDClientID)"
  scheme="$("$PB" -c 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:0' "$INFO" 2>/dev/null)"
  rev="$("$PB" -c 'Print :REVERSED_CLIENT_ID' "$APP/GoogleService-Info.plist" 2>/dev/null)"
  cid="$("$PB" -c 'Print :CLIENT_ID' "$APP/GoogleService-Info.plist" 2>/dev/null)"
  pbid="$("$PB" -c 'Print :BUNDLE_ID' "$APP/GoogleService-Info.plist" 2>/dev/null)"
  ok "GoogleService-Info.plist is bundled (online play will be offered)"
  [ "$pbid" = "$bid" ] && ok "Firebase BUNDLE_ID matches the app" || bad "Firebase BUNDLE_ID '$pbid' differs from the app's '$bid'"
  case "$gid$scheme" in *REPLACE_ME*) strict "Google sign-in IDs are still placeholders; the Google button will be hidden (set Config/Local.xcconfig)";; *)
    [ "$gid" = "$cid" ] && ok "GIDClientID matches CLIENT_ID" || bad "GIDClientID '$gid' differs from CLIENT_ID '$cid'"
    [ "$scheme" = "$rev" ] && ok "URL scheme matches REVERSED_CLIENT_ID" || bad "URL scheme '$scheme' differs from REVERSED_CLIENT_ID '$rev'";;
  esac
else
  if [ "${ALLOW_OFFLINE_RELEASE:-}" = 1 ]; then
    ok "no GoogleService-Info.plist: offline-only build, allowed on purpose (ALLOW_OFFLINE_RELEASE=1)"
  else
    # Version 1.0 ships WITH online play and the store texts promise it, so a build without Firebase must not go out by accident.
    strict "no GoogleService-Info.plist: this is an offline-only build, but 1.0 is meant to ship with online play (docs/RELEASE.md section 1). Add the file (section 4.2), or set ALLOW_OFFLINE_RELEASE=1 to ship offline-only on purpose"
  fi
fi

echo "== SDK =="
xc="$(get DTXcode)"; plat="$(get DTPlatformName)"
if [ "$plat" = "iphoneos" ]; then
  if [ -n "$xc" ] && [ "$xc" -ge 2600 ] 2>/dev/null; then ok "built with Xcode $xc (iOS 26 SDK or newer)"; else bad "built with Xcode '$xc': uploads must use Xcode 26+ (iOS 26 SDK)"; fi
else
  warn "platform is '$plat' (simulator build): the SDK rule is only checked on device archives"
fi

echo "== Repository =="
iconpng="$ROOT/App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
if [ -f "$iconpng" ]; then
  w="$(sips -g pixelWidth "$iconpng" | awk '/pixelWidth/{print $2}')"; h="$(sips -g pixelHeight "$iconpng" | awk '/pixelHeight/{print $2}')"
  a="$(sips -g hasAlpha "$iconpng" | awk '/hasAlpha/{print $2}')"
  [ "$w" = 1024 ] && [ "$h" = 1024 ] && ok "icon is 1024x1024" || bad "icon is ${w}x${h}, must be 1024x1024"
  [ "$a" = "no" ] && ok "icon has no alpha channel" || bad "icon has an alpha channel (App Store rejects it)"
else
  bad "AppIcon-1024.png not found"
fi

# Pages that get published (GitHub Pages) must not still contain {{PLACEHOLDERS}}.
left="$(grep -lE '\{\{[A-Z_]+\}\}' "$ROOT"/docs/*.html 2>/dev/null | sed "s|$ROOT/||" | tr '\n' ' ')"
if [ -n "$left" ]; then
  strict "unfilled {{PLACEHOLDERS}} in the web pages: $left(see docs/RELEASE.md, \"Placeholders\")"
else
  ok "web pages in docs/ have no unfilled {{PLACEHOLDERS}}"
fi
# The paste-ready store texts too (character limits are always checked, placeholders only with --release).
if python3 "$ROOT/Tools/check_store_listing.py" $( [ "$RELEASE" = 1 ] && echo --release ) >/tmp/listing_check.txt 2>&1; then
  ok "the texts in docs/store/LISTING.md and PLAY_LISTING.md fit the limits of both stores"
else
  bad "store texts: $(grep -E '^\s+- ' /tmp/listing_check.txt | head -3 | tr '\n' ' ')"
fi

echo
if [ "$fail" = 0 ]; then echo "PREFLIGHT PASSED"; else echo "PREFLIGHT FAILED"; fi
exit "$fail"
