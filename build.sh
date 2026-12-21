#!/bin/zsh
set -eu
cd "${0:A:h}"
app=${APP_PATH:-build/PocketBar.app}
identity=${SIGN_IDENTITY:-"Apple Development"}
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
mkdir -p "$app/Contents/Resources"
cp -R Resources/PocketBar.icns Resources/*.lproj "$app/Contents/Resources/"
target=()
if [[ -n "${POCKETBAR_TARGET:-}" ]]; then target=(-target "$POCKETBAR_TARGET"); fi
swiftc "${target[@]}" -swift-version 5 -module-cache-path "$PWD/build/modules" -O Sources/*.swift -o "$app/Contents/MacOS/PocketBar"
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"
