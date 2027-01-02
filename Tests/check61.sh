#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test=${1:-Audio61}
case "$test" in main|Views61|Audio61|Sound135|Beta62|Queue63|Access64|Playback65) ;; *) exit 2 ;; esac
mkdir -p .build/check61 .build/glass-test
sed '/^@main struct Scarrlett/,/^}/d' Sources/Scarrlett.swift > .build/check61/Deck-$test.swift
files=()
for file in Sources/*.swift; do
  if [[ $file != Sources/Scarrlett.swift ]]; then files+=("$file"); fi
done
swiftc -j 6 -DCANDIDATE -swift-version 6 "${@:2}"  -module-cache-path .build/check61/cache "${files[@]}" .build/check61/Deck-$test.swift "Tests/$test.swift" -o ".build/check61/$test"
NSUnbufferedIO=YES ".build/check61/$test"
