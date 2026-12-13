#!/usr/bin/env bash
# Signs the macOS build with a Developer ID certificate, has Apple notarise it and staples the ticket, so the app
# opens like any other (no right-click → Open). The zip is the one release.yml packs (Open Fire.app beside the
# licence and the credits) and is replaced by the signed one:
#
#   SIGN_IDENTITY=… NOTARY_KEY_FILE=… NOTARY_KEY_ID=… NOTARY_ISSUER_ID=… tools/sign-macos.sh OpenFire-v…-macOS-universal.zip
#
# SIGN_IDENTITY       the Developer ID Application certificate in the keychain: its SHA-1 or its full name
# NOTARY_KEY_FILE     an App Store Connect API key (.p8) for notarytool, with its NOTARY_KEY_ID, and NOTARY_ISSUER_ID
#                     for a team key (an individual key has none). Without a key the app is signed but not notarised,
#                     which macOS still warns about.
#
# Apple's own tools, so it runs on a Mac: release.yml's sign-macos job, or by hand. See docs/DEVELOPMENT.md → Releases.
set -euo pipefail

[ $# -eq 1 ] && [ -f "$1" ] || { echo "usage: tools/sign-macos.sh <OpenFire-v…-macOS-universal.zip>" >&2; exit 2; }
: "${SIGN_IDENTITY:?SIGN_IDENTITY names the Developer ID Application certificate}"
zip="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ditto -x -k "$zip" "$work/stage"
app="$work/stage/Open Fire.app"
[ -d "$app" ] || { echo "$zip has no Open Fire.app" >&2; exit 1; }

# Inside out: the WebRTC framework, then the app, each with the hardened runtime and Apple's timestamp, as
# notarisation asks. No entitlements: Godot's ad-hoc signature carries disable-library-validation so the app may load
# the ad-hoc signed library, but signed by the same team, library validation lets it load.
for code in "$app"/Contents/Frameworks/*; do
  codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$code"
done
codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$app"
codesign --verify --strict --deep --verbose=2 "$app"

# The signed app must still start and load the WebRTC library under the hardened runtime.
status=0
"$app/Contents/MacOS/Open Fire" --headless --quit --no-update-check > "$work/start.log" 2>&1 || status=$?
if [ "$status" -ne 0 ] || grep -qi "dynamic library\|gdextension" "$work/start.log"; then
  cat "$work/start.log"
  echo "The signed app didn't start cleanly (exit $status)" >&2
  exit 1
fi

if [ -z "${NOTARY_KEY_FILE:-}" ]; then
  echo "Signed, not notarised: NOTARY_KEY_FILE isn't set" >&2
else
  : "${NOTARY_KEY_ID:?NOTARY_KEY_ID goes with NOTARY_KEY_FILE}"
  key=(--key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID")
  [ -z "${NOTARY_ISSUER_ID:-}" ] || key+=(--issuer "$NOTARY_ISSUER_ID")
  ditto -c -k --keepParent "$app" "$work/notarise.zip"
  xcrun notarytool submit "$work/notarise.zip" "${key[@]}" --wait --timeout 30m --output-format json \
    > "$work/notary.json" || true
  cat "$work/notary.json"; echo
  result=$(plutil -extract status raw "$work/notary.json" 2>/dev/null || echo "no answer")
  if [ "$result" != Accepted ]; then
    id=$(plutil -extract id raw "$work/notary.json" 2>/dev/null || true)
    [ -z "$id" ] || xcrun notarytool log "$id" "${key[@]}" || true
    echo "Notarisation: $result" >&2
    exit 1
  fi
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
  spctl --assess --type execute --verbose=2 "$app"
fi

rm "$zip"
(cd "$work/stage" && ditto -c -k --norsrc --noextattr --noacl . "$zip")
echo "Signed: $zip"
