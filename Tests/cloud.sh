#!/bin/bash
# Only 'provider' checks provider settings and the Google redirect. No session is created.
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/v1
name=.build/v1/CloudRoundTrip
if [[ ! -x $name ]] || [[ "$0" -nt $name ]] || [[ Tests/CloudRoundTrip.swift -nt $name ]] || [[ -n "$(find Sources -name '*.swift' -newer "$name" -print -quit)" ]]; then
  sed '/^@main struct Scarrlett/,/^}/d' Sources/Scarrlett.swift >.build/v1/Deck-Cloud.swift
  files=()
  for f in Sources/*.swift; do [[ "$f" == */Scarrlett.swift ]] || files+=("$f"); done
  swiftc -parse-as-library -swift-version 6 ${SWIFT_TEST_FLAGS:-} -module-cache-path .build/modules "${files[@]}" .build/v1/Deck-Cloud.swift Tests/CloudRoundTrip.swift -o "$name"
fi
case "${1:-}" in
  request|restore|provider) "$name" "$1" ;;
  *) echo "Use request, restore or provider." >&2; exit 1 ;;
esac
