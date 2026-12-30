#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
work=$(mktemp -d "$PWD/build/work.XXXXXX")
app="$work/EBServer.app"
icons="$work/EBServer.iconset"
mkdir -p "$icons" "$app/Contents/"{MacOS,Resources}
cp Info.plist "$app/Contents/"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [[ $scale == 2 ]]; then suffix="@2x"; fi
    sips -Z "$((size*scale))" assets/logo.png --out "$icons/icon_${size}x${size}${suffix}.png" >/dev/null
  done
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/EBServer.icns"
for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macosx14.0" *.swift -o "$work/$arch"
done
lipo -create "$work/arm64" "$work/x86_64" -output "$app/Contents/MacOS/EBServer"
codesign --force --sign - --options runtime "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/EBServer" selftest
ditto "$app" build/EBServer.app
