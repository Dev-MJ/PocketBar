#!/bin/zsh
set -eu
cd "${0:A:h}"
app=${APP_PATH:-build/PocketBar.app}
identity=${SIGN_IDENTITY:-"Apple Development"}
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
source Tools/sparkle.sh
embed_sparkle
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
cp -R Resources/PocketBar.icns Resources/*.lproj "$app/Contents/Resources/"
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
target=${POCKETBAR_TARGET:-$(uname -m)-apple-macosx$minimum}
swiftc -target "$target" -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -swift-version 5 -module-cache-path "$PWD/build/modules" -O Sources/*.swift -o "$app/Contents/MacOS/PocketBar"
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"
