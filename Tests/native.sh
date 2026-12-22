#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
src=$1
test=$2
name=$3
shift 3
mkdir -p .build/v1
app=".build/v1/$name.app"
mkdir -p "$app/Contents/MacOS"
sed -E 's/@main @MainActor struct [A-Za-z]+/@MainActor struct TestCase/' "Tests/$test.swift" > ".build/v1/$name.swift"
swiftc -O -parse-as-library -swift-version 6 ${SWIFT_TEST_FLAGS:-} "$@" -module-cache-path .build/modules "$src"/{Desktop,CollectionStore,Lyrics,LyricDepot,LyricSources,LyricStyle,LyricLayout,Player,Preview,Services,Streaming,Discovery,Queue}.swift ".build/v1/$name.swift" Tests/NativeRunner.swift -o "$app/Contents/MacOS/$name"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleIdentifier</key><string>com.sirrcartierr.test.$name</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign -f -s - "$app"
