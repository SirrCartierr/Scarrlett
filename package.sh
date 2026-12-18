#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild -project Scarrlett.xcodeproj -scheme Scarrlett -configuration Release -derivedDataPath .build/Native CODE_SIGNING_ALLOWED=NO "$@" build
app=.build/Native/Build/Products/Release/Scarrlett.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
codesign --force --sign - "$app"
codesign --verify "$app"
ditto -c -k --keepParent "$app" "../Scarrlett-$version.zip"
