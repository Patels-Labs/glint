#!/bin/zsh
# Build Glint.app with Xcode (Glint.xcodeproj, generated from project.yml). Usage: ./build.sh [run|release]
set -euo pipefail
cd "${0:A:h}"
# Xcode writes Make-style dependency files, which can't hold a ':' in a path.
[[ "$PWD" != *:* ]] || { echo "Xcode can't build in a folder whose path has a ':' ($PWD). Rename the folder." >&2; exit 1; }

# Regenerate the project when project.yml changed (xcodegen: brew install xcodegen). CI builds the committed project.
if command -v xcodegen >/dev/null && [[ project.yml -nt Glint.xcodeproj/project.pbxproj ]]; then xcodegen -q; fi
xcodebuild -project Glint.xcodeproj -scheme Glint -configuration Release -derivedDataPath build/DerivedData \
  -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build -quiet 2> >(grep -v -e "AppIntents" -e "\[MT\]" >&2)
APP=build/Glint.app
rm -rf "$APP"
cp -R build/DerivedData/Build/Products/Release/Glint.app "$APP"

# Sparkle: Xcode embeds the framework. Glint isn't sandboxed, so Sparkle's XPC helpers aren't needed; dropping them
# leaves only Autoupdate and Updater.app to sign.
rm -rf "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" "$APP/Contents/Frameworks/Sparkle.framework/XPCServices"

# A stable signing identity keeps the Screen Recording grant across rebuilds.
# `release` signs with Developer ID + hardened runtime instead, which notarization requires.
KIND="Apple Development"; [[ "${1:-}" == release ]] && KIND="Developer ID Application"
IDENTITY="${CSX_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -v k="$KIND" 'index($0, k) {print $2; exit}')}"
if [[ "${1:-}" == release ]]; then
  [[ -n "$IDENTITY" ]] || { echo "No Developer ID Application certificate in the keychain" >&2; exit 1; }
  SIGN=(codesign --force --options runtime --timestamp --sign "$IDENTITY")
else
  SIGN=(codesign --force --sign "${IDENTITY:--}")
fi
# Inside out: Sparkle's helpers, then the framework, then the app.
SPK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
"${SIGN[@]}" "$SPK/Autoupdate" "$SPK/Updater.app"
"${SIGN[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
"${SIGN[@]}" "$APP"
echo "Built $APP (signed: ${IDENTITY:-ad-hoc})"

if [[ "${1:-}" == run ]]; then
  pkill -x Glint || true
  open "$APP"
fi

# ./build.sh release → build/Glint-<version>.dmg, notarized and stapled.
# Locally it uses the notarytool keychain profile "notary" (xcrun notarytool store-credentials notary --key … --key-id … --issuer …);
# in CI it uses the App Store Connect API key from NOTARY_KEY_PATH / NOTARY_KEY_ID / NOTARY_ISSUER_ID.
if [[ "${1:-}" == release ]]; then
  VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)
  DMG="build/Glint-$VERSION.dmg"
  rm -rf build/dmg "$DMG"
  mkdir -p build/dmg
  cp -R "$APP" build/dmg/
  ln -s /Applications build/dmg/Applications
  hdiutil create -volname Glint -srcfolder build/dmg -ov -format UDZO "$DMG" >/dev/null 2>&1
  rm -rf build/dmg
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"

  if [[ -n "${NOTARY_KEY_ID:-}" ]]; then
    AUTH=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
  else
    AUTH=(--keychain-profile "${NOTARY_PROFILE:-notary}")
  fi
  # Upload, then poll: a long --wait dies on any network blip, and first submissions can take an hour.
  ID=$(xcrun notarytool submit "$DMG" "${AUTH[@]}" --output-format json | plutil -extract id raw -)
  echo "Submitted $DMG to Apple's notary service ($ID); waiting…"
  STATUS=""
  while [[ -z "$STATUS" || "$STATUS" == "In Progress" ]]; do
    sleep 30
    STATUS=$(xcrun notarytool info "$ID" "${AUTH[@]}" --output-format json 2>/dev/null | plutil -extract status raw - 2>/dev/null || true)
  done
  if [[ "$STATUS" != Accepted ]]; then
    echo "Notarization $STATUS:" >&2
    xcrun notarytool log "$ID" "${AUTH[@]}" >&2 || true
    exit 1
  fi
  xcrun stapler staple "$DMG"
  xcrun stapler staple "$APP"
  spctl --assess --type open --context context:primary-signature -v "$DMG"
  echo "Notarized $DMG"
fi
