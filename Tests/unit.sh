#!/bin/zsh
set -eu
cd "${0:A:h}/.."
mkdir -p build/modules
for suite in IconTransparency CaptureBounds UpdateChecker; do
  swiftc -module-cache-path "$PWD/build/modules" "Sources/$suite.swift" "Tests/${suite}Tests.swift" -o "build/check-$suite"
  "build/check-$suite"
done
plutil -lint Info.plist Resources/*/*.strings
