#!/bin/bash
# Build an isolated, muted macOS measurement app. Instrument a temporary
# copy only, so the release does no per-frame diagnostic work.
set -euo pipefail
cd "$(dirname "$0")/.."
label=${1:-FollowProof}
src=${2:-Sources}
out=".build/follow/$label"
mkdir -p "$out"
cp "$src"/*.swift "$out/"
sed '/^@main struct Scarrlett/,/^}/d' "$src/Scarrlett.swift" > "$out/Scarrlett.swift"
sed '/^                  }\.allowsHitTesting(!preview/ s/}\.allowsHitTesting/}.background { FollowMarker(index:i,active:i==current) }.allowsHitTesting/' "$src/Karaoke.swift" > "$out/Karaoke.swift"
grep -q 'FollowMarker(index:' "$out/Karaoke.swift"
app="$out/$label.app"
mkdir -p "$app/Contents/MacOS"
swiftc -j 5 -parse-as-library -swift-version 6 ${SWIFT_TEST_FLAGS:-} -module-cache-path .build/modules "$out"/*.swift Tests/FollowProof.swift -o "$app/Contents/MacOS/$label"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$label</string>
<key>CFBundleIdentifier</key><string>com.sirrcartierr.test.$label</string>
<key>CFBundleExecutable</key><string>$label</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign -f -s - "$app"
