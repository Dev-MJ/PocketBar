#!/bin/zsh
# Default to a local package. Only --notarize submits an app to Apple.
set -eu
cd "${0:A:h}/.."
cask="$PWD/Casks/pocketbar.rb"
output="$PWD/build/releases"
case "${1:-}" in
  "") ;;
  --notarize)
    output="$output/notarized"
    source Tools/sparkle.sh
    if [[ $("$sparkle/bin/generate_keys" --account com.mj.pocketbar -p) != $(plutil -extract SUPublicEDKey raw Info.plist) ]]; then
      echo "Missing or incorrect PocketBar Sparkle key" >&2
      exit 1
    fi
    if [[ ${NOTARY_USE_ASC:-0} == 1 ]]; then
      command -v asc >/dev/null
    elif [[ -n ${NOTARY_KEY_PATH:-} ]]; then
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
    if [[ ${NOTARY_USE_ASC:-0} != 1 ]]; then
      xcrun notarytool history "${auth[@]}" >/dev/null
    fi
    ;;
  *) echo "Usage: zsh Tools/package.sh [--notarize]" >&2; exit 2 ;;
esac
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
mkdir -p "$output"
stage=$(mktemp -d "$output/stage.XXXXXX")
app="$stage/PocketBar.app"
archive="PocketBar-$version-macOS-arm64.zip"
buildNumber=$(plutil -extract CFBundleVersion raw Info.plist)
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
if [[ ${1:-} == --notarize ]]; then
  export NOTARIZE_BUILD=1 SIGN_IDENTITY="$identity"
else
  export SIGN_IDENTITY=-
fi
APP_PATH="$app" POCKETBAR_TARGET="arm64-apple-macosx$minimum" ./build.sh
test "$(vtool -show-build "$app/Contents/MacOS/PocketBar" | awk '$1 == "minos" {print $2}')" = "$minimum"
codesign --verify --deep --strict "$app"
test "$(lipo -archs "$app/Contents/MacOS/PocketBar")" = arm64
if strings "$app/Contents/MacOS/PocketBar" | grep -Eq -- '--(ux-test|check|menu-test|hover-test|refresh-test|layout-test|login-test|recovery-test)|/Users/'; then
  echo "Unexpected development strings in release" >&2
  exit 1
fi
if [[ ${1:-} == --notarize ]]; then
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
  codesign --verify --deep --strict "$app"
  signature=$(codesign -dv --verbose=4 "$app" 2>&1)
  grep -q '^Authority=Developer ID Application:' <<< "$signature"
  grep -q '^Timestamp=' <<< "$signature"
  grep -q 'flags=.*(runtime)' <<< "$signature"
  ditto -c -k --norsrc --keepParent "$app" "$stage/submission.zip"
  echo "Submission record: $stage/result.json"
  if [[ ${NOTARY_USE_ASC:-0} == 1 ]]; then
    asc notarization submit --file "$stage/submission.zip" --wait --output json > "$stage/result.json"
    cat "$stage/result.json"
  else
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
  fi
  xcrun stapler staple "$app"
fi

# A ZIP cannot carry a ticket itself. Archive the stapled bundle, then
# validate the exact files users will extract before replacing the output.
cd "$stage"
ditto -c -k --norsrc --keepParent "$app" "$archive"
unzip -tq "$archive"
ditto -x -k "$archive" extracted
codesign --verify --deep --strict extracted/PocketBar.app
if [[ ${1:-} == --notarize ]]; then
  xcrun stapler validate extracted/PocketBar.app
  syspolicy_check distribution extracted/PocketBar.app
  mkdir feed
  ln "$archive" "feed/$archive"
  "$sparkle/bin/generate_appcast" --account com.mj.pocketbar \
    --download-url-prefix "https://github.com/Dev-MJ/PocketBar/releases/download/v$version/" feed
  grep -Fq "url=\"https://github.com/Dev-MJ/PocketBar/releases/download/v$version/$archive\"" feed/appcast.xml
  grep -Fq 'sparkle:edSignature=' feed/appcast.xml
  grep -Fq 'sparkle-signatures:' feed/appcast.xml
  mv feed/appcast.xml "$output/appcast.xml"
fi
shasum -a 256 "$archive" > "$archive.sha256"
digest=$(awk '{print $1}' "$archive.sha256")
sed -E -e "s/^  version .*/  version \"$version,$buildNumber\"/" -e "s/^  sha256 .*/  sha256 \"$digest\"/" "$cask" > pocketbar.rb
ruby -c pocketbar.rb
mv "$archive" "$archive.sha256" pocketbar.rb "$output/"
echo "Archive: $output/$archive"
cat "$output/$archive.sha256"
