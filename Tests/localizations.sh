#!/bin/zsh
set -eu
cd "${0:A:h}/.."
zsh Tests/build.sh
app=build/tests/PocketBar.app
for language in ko en ja zh-Hans zh-Hant; do
  dir="$app/Contents/Resources/$language.lproj"
  plutil -lint "$dir"/*.strings
  title=$(awk -F '"' '$2 == "settings.title" {print $4}' "$dir/Localizable.strings")
  sleep 2
  result=$("$app/Contents/MacOS/PocketBar" -AppleLanguages "($language)" --check) || { print -r -- "$result"; exit 1; }
  print -r -- "$result" | grep '^locale '
  print -r -- "$result" | grep '^guide '
  print -r -- "$result" | grep -Fq "locale $title "
done
