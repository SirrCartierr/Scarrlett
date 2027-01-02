#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash Scripts/check-release.sh
derived=${SCARRLETT_DERIVED_DATA:-.build/Native}
output=${SCARRLETT_OUTPUT_DIR:-..}
mkdir -p "$output"
xcodebuild -project Scarrlett.xcodeproj -scheme Scarrlett -configuration Release -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO "$@" build
app="$derived/Build/Products/Release/Scarrlett.app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
if [[ ${SCARRLETT_PREVIEW:-0} == 1 ]]; then
  plutil -replace ScarrlettPreviewNumber -integer 1 "$app/Contents/Info.plist"
  plutil -replace ScarrlettPreview -bool YES "$app/Contents/Info.plist"
else
  plutil -remove ScarrlettPreviewNumber "$app/Contents/Info.plist" 2>/dev/null || true
  plutil -remove ScarrlettPreview "$app/Contents/Info.plist" 2>/dev/null || true
fi
strip -S "$app/Contents/MacOS/Scarrlett"
codesign --force --sign "${SCARRLETT_SIGN_IDENTITY:--}" "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$output/Scarrlett-$version.zip"
archive="$output/Scarrlett-$version.zip"
build=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
bash Scripts/audit-share.sh "$archive" "$(shasum -a 256 < "$archive" | awk '{print $1}')" "$version" "$build" local
(cd "$output" && shasum -a 256 "Scarrlett-$version.zip" > "Scarrlett-$version.zip.sha256")
