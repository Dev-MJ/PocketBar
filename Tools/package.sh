#!/bin/zsh
# Build a clean, ad hoc signed Apple Silicon archive for direct distribution.
set -eu
cd "${0:A:h}/.."
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
mkdir -p build/releases
stage=$(mktemp -d "$PWD/build/releases/stage.XXXXXX")
app="$stage/PocketBar.app"
archive="PocketBar-$version-macOS-arm64.zip"
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
APP_PATH="$app" SIGN_IDENTITY=- POCKETBAR_TARGET="arm64-apple-macosx$minimum" ./build.sh
test "$(vtool -show-build "$app/Contents/MacOS/PocketBar" | awk '$1 == "minos" {print $2}')" = "$minimum"
codesign --verify --strict "$app"
test "$(lipo -archs "$app/Contents/MacOS/PocketBar")" = arm64
if strings "$app/Contents/MacOS/PocketBar" | grep -Eq -- '--(ux-test|check|menu-test|hover-test|refresh-test|layout-test)|/Users/'; then
  echo "Unexpected development strings in release" >&2
  exit 1
fi
cd build/releases
ditto -c -k --norsrc --keepParent "$app" "$archive"
unzip -tq "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
cat "$archive.sha256"
