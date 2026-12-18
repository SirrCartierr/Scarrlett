#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
src="$1"
label="$2"
mkdir -p .build/perf
sed '/^@main struct Scarrlett/,/^}/d' "$src/Scarrlett.swift" > ".build/perf/Deck-$label.swift"
files=()
for f in "$src"/*.swift; do [[ "$f" == */Scarrlett.swift ]] || files+=("$f"); done
swiftc -O -whole-module-optimization -parse-as-library -swift-version 6 ${SWIFT_TEST_FLAGS:-} -module-cache-path .build/modules "${files[@]}" ".build/perf/Deck-$label.swift" "Tests/${4:-Profile}.swift" -o ".build/perf/profile-$label"
if [ "${3:-}" = window ]; then
  app=".build/perf/Profile-$label.app"
  mkdir -p "$app/Contents/MacOS"
  cp ".build/perf/profile-$label" "$app/Contents/MacOS/Profile-$label"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Profile-$label</string>
<key>CFBundleIdentifier</key><string>com.sirrcartierr.test.profile$label</string>
<key>CFBundleExecutable</key><string>Profile-$label</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
  codesign -f -s - "$app"
else
  NSUnbufferedIO=YES ".build/perf/profile-$label"
fi
