# Sourced from the repository root by build and release scripts.
sparkle="$PWD/build/Sparkle-2.11.1"
archivePath="$sparkle.tar.xz"
if [[ ! -f "$archivePath" ]]; then
  mkdir -p build
  curl --fail --location --silent --show-error --retry 3 --proto '=https' \
    https://github.com/sparkle-project/Sparkle/releases/download/2.11.1/Sparkle-2.11.1.tar.xz \
    -o "$archivePath.tmp"
  mv "$archivePath.tmp" "$archivePath"
fi
echo "d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98  $archivePath" | shasum -a 256 -c -
if [[ ! -f "$sparkle/.ready" ]]; then
  mkdir -p "$sparkle"
  tar xf "$archivePath" -C "$sparkle"
  touch "$sparkle/.ready"
fi

embed_sparkle() {
  local framework="$app/Contents/Frameworks/Sparkle.framework"
  local version="$framework/Versions/B"
  local options=(--force --sign "$identity")
  if [[ ${NOTARIZE_BUILD:-0} == 1 ]]; then
    options+=(--options runtime --timestamp)
  fi
  mkdir -p "$app/Contents/Frameworks"
  ditto "$sparkle/Sparkle.framework" "$framework"
  cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
  local component
  for component in "$version"/XPCServices/*.xpc "$version/Autoupdate" "$version/Updater.app" "$framework"; do
    codesign "${options[@]}" "$component"
  done
}
