#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
src=$1
test=$2
name=$3
shift 3
mkdir -p .build/v1
sed '/^@main struct Scarrlett/,/^}/d' "$src/Scarrlett.swift" > ".build/v1/Deck-$name.swift"
files=()
for f in "$src"/*.swift; do [[ "$f" == */Scarrlett.swift ]] || files+=("$f"); done
swiftc -O -whole-module-optimization -parse-as-library -swift-version 6 ${SWIFT_TEST_FLAGS:-} "$@" -module-cache-path .build/modules "${files[@]}" ".build/v1/Deck-$name.swift" "Tests/$test.swift" -o ".build/v1/$name"
NSUnbufferedIO=YES ".build/v1/$name"
