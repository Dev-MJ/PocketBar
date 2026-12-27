#!/bin/zsh
# Default to an offline package. Only --notarize submits an app to Apple.
set -eu
cd "${0:A:h}/.."
output="$PWD/build/releases"
case "${1:-}" in
  "") ;;
  --notarize)
    output="$output/notarized"
    if [[ -n ${NOTARY_KEY_PATH:-} ]]; then
      auth=(--key "$NOTARY_KEY_PATH" --key-id "${NOTARY_KEY_ID:?Missing API key ID}")
      if [[ -n ${NOTARY_ISSUER:-} ]]; then auth+=(--issuer "$NOTARY_ISSUER"); fi
    else
      auth=(--keychain-profile "${NOTARY_PROFILE:-PocketBar}")
    fi
    identity=${DEVELOPER_ID:-"Developer ID Application"}
    if ! security find-identity -v -p codesigning | grep '"Developer ID Application:' | grep -Fq -- "$identity"; then
      echo "No matching Developer ID Application signing identity with a private key." >&2
      exit 1
    fi
    xcrun notarytool history "${auth[@]}" >/dev/null
    ;;
  *) echo "Usage: zsh Tools/package.sh [--notarize]" >&2; exit 2 ;;
esac
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
mkdir -p "$output"
stage=$(mktemp -d "$output/stage.XXXXXX")
app="$stage/PocketBar.app"
archive="PocketBar-$version-macOS-arm64.zip"
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
APP_PATH="$app" SIGN_IDENTITY=- POCKETBAR_TARGET="arm64-apple-macosx$minimum" ./build.sh
test "$(vtool -show-build "$app/Contents/MacOS/PocketBar" | awk '$1 == "minos" {print $2}')" = "$minimum"
codesign --verify --strict "$app"
test "$(lipo -archs "$app/Contents/MacOS/PocketBar")" = arm64
if strings "$app/Contents/MacOS/PocketBar" | grep -Eq -- '--(ux-test|check|menu-test|hover-test|refresh-test|layout-test|login-test|recovery-test)|/Users/'; then
  echo "Unexpected development strings in release" >&2
  exit 1
fi
if [[ ${1:-} == --notarize ]]; then
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
  codesign --verify --strict "$app"
  signature=$(codesign -dv --verbose=4 "$app" 2>&1)
  grep -q '^Authority=Developer ID Application:' <<< "$signature"
  grep -q '^Timestamp=' <<< "$signature"
  grep -q 'flags=.*(runtime)' <<< "$signature"
  ditto -c -k --norsrc --keepParent "$app" "$stage/submission.zip"
  echo "Submission record: $stage/result.json"
  submit_code=0
  xcrun notarytool submit "$stage/submission.zip" "${auth[@]}" \
    --wait --output-format json > "$stage/result.json" || submit_code=$?
  cat "$stage/result.json"
  if [[ $(plutil -extract status raw "$stage/result.json") != Accepted || $submit_code != 0 ]]; then
    id=$(plutil -extract id raw "$stage/result.json")
    xcrun notarytool log "$id" "${auth[@]}" "$stage/log.json"
    echo "Notarization failed. See $stage/log.json" >&2
    exit 1
  fi
  xcrun stapler staple "$app"
fi

# A ZIP cannot carry a ticket itself. Archive the stapled bundle, then
# validate the exact files users will extract before replacing the output.
cd "$stage"
ditto -c -k --norsrc --keepParent "$app" "$archive"
unzip -tq "$archive"
ditto -x -k "$archive" extracted
codesign --verify --strict extracted/PocketBar.app
if [[ ${1:-} == --notarize ]]; then
  xcrun stapler validate extracted/PocketBar.app
  syspolicy_check distribution extracted/PocketBar.app
fi
shasum -a 256 "$archive" > "$archive.sha256"
mv "$archive" "$archive.sha256" "$output/"
echo "Archive: $output/$archive"
cat "$output/$archive.sha256"
