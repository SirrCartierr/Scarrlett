#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash Scripts/check-release.sh
xcodebuild -project Scarrlett.xcodeproj -scheme Scarrlett -configuration Release -derivedDataPath .build/Native CODE_SIGNING_ALLOWED=NO "$@" build
app=.build/Native/Build/Products/Release/Scarrlett.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
if [[ ${SCARRLETT_PREVIEW:-0} == 1 ]]; then
  plutil -replace ScarrlettPreview -bool YES "$app/Contents/Info.plist"
else
  plutil -remove ScarrlettPreview "$app/Contents/Info.plist" 2>/dev/null || true
fi
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "../Scarrlett-$version.zip"
