#!/bin/zsh
set -eu
cd "${0:A:h}/.."
out="$PWD/build/tests"
app="$out/PocketBar.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
identity=${SIGN_IDENTITY:-"Apple Development"}
source Tools/sparkle.sh
embed_sparkle
cp Info.plist "$app/Contents/"
cp -R Resources/PocketBar.icns Resources/*.lproj "$app/Contents/Resources/"
swiftc -parse-as-library -module-cache-path "$PWD/build/modules" Tests/MenuFixture.swift -o "$out/MenuFixture"
swiftc -D UX_TEST -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -swift-version 5 -module-cache-path "$PWD/build/modules" Sources/*.swift Tests/UX.swift Tests/SelfCheck.swift Tests/Layout.swift -o "$app/Contents/MacOS/PocketBar"
codesign --force --sign "${SIGN_IDENTITY:-Apple Development}" "$app"
