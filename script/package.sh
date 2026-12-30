#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./script/build.sh
stage=$(mktemp -d "$PWD/build/dmg.XXXXXX")
ditto build/EBServer.app "$stage/EBServer.app"
ln -s /Applications "$stage/Applications"
cp LICENSE README.md "$stage/"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
cd build
image="EBServer-$version-universal.dmg"
hdiutil create -ov -quiet -volname EBServer -srcfolder "$stage" -format UDZO "$image"
hdiutil verify "$image" >/dev/null
shasum -a 256 "$image" > SHA256SUMS
