#!/bin/bash
# Preserve a publisher binary between releases. Cache no private key material.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
cache=.build/publisher
mkdir -p "$cache"
hash=$(shasum -a 256 Scripts/SignRelease.swift | cut -d' ' -f1)
dir="$cache/$hash"
if [[ ! -d "$dir" ]]; then
  tmp=$(mktemp -d "$cache/build.XXXXXXXX")
  swiftc -swift-version 6 -O Scripts/SignRelease.swift -o "$tmp/SignRelease"
  "$tmp/SignRelease" --test
  (cd "$tmp" && shasum -a 256 SignRelease > checksum)
  mv "$tmp" "$dir"
fi
(cd "$dir" && shasum -a 256 -c checksum && codesign --verify --strict SignRelease)
if [[ $# == 1 && $1 == --test ]]; then exec "$dir/SignRelease" --test; fi
[[ $# == 3 ]] || exit 2
out=$1
version=$2
build=$3
app="$(dirname "$out")/Scarrlett.app"
zip="Scarrlett-$version.zip"
(cd "$out" && shasum -a 256 -c "$zip.sha256")
"$dir/SignRelease" "$out" "$version" "$build" "$(cat Scripts/UpdatePublicKey.txt)"
swift Tests/VerifyUpdate.swift "$app" "$out/appcast.xml" "$out/$zip"
