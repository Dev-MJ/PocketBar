#!/bin/zsh
set -eu
cd "${0:A:h}/.."
app=build/PocketBar.app
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
mkdir -p "$app/Contents/Resources"
cp -R Resources/PocketBar.icns Resources/*.lproj "$app/Contents/Resources/"
args=(--ux-test)
if [[ "${1:-}" == "--refresh-test" ]]; then
  args=(--refresh-test)
  swiftc -parse-as-library -module-cache-path build/modules Tests/MenuFixture.swift -o build/MenuFixture
fi
if [[ "${1:-}" == "--hover-test" ]]; then
  args=(--hover-test)
  swiftc -parse-as-library -module-cache-path build/modules Tests/MenuFixture.swift -o build/MenuFixture
fi
if [[ "${1:-}" == "--menu-test" ]]; then
  args=(--menu-test)
  if [[ "${2:-}" == "--window" ]]; then args+=(--window); fi
  swiftc -parse-as-library -module-cache-path build/modules Tests/MenuFixture.swift -o build/MenuFixture
fi
swiftc -module-cache-path "$PWD/build/modules" Sources/IconTransparency.swift Tests/IconTransparencyTests.swift -o build/check-transparency
build/check-transparency
swiftc -D UX_TEST -swift-version 5 -module-cache-path "$PWD/build/modules" Sources/*.swift Tests/UX.swift -o build/ux-executable
if pgrep -x PocketBar >/dev/null; then osascript -e 'tell application id "local.mj.PocketBar" to quit'; sleep 0.5; fi
mv build/ux-executable "$app/Contents/MacOS/PocketBar"
codesign --force --sign "Apple Development" "$app"
open --stderr "$PWD/build/ux.log" "$app" --args "${args[@]}"
sleep 16
tail -21 build/ux.log
if pgrep -x PocketBar >/dev/null; then osascript -e 'tell application id "local.mj.PocketBar" to quit'; sleep 0.5; fi
./build.sh
open "$app"
