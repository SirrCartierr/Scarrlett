#!/bin/bash
# Inspect a Scarrlett ZIP against an independently tested local archive hash.
set -euo pipefail
zip=${1:?Supply a ZIP}
expected=${2:?Supply the tested SHA-256}
version=${3:?Supply the expected release version}
build=${4:?Supply the expected build}
mode=${5:-public}
fail() { echo "$1" >&2; exit 1; }
[[ $(shasum -a 256 < "$zip" | awk '{print $1}') == "$expected" ]] || fail "Checksum mismatch"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$zip" "$tmp"
app="$tmp/Scarrlett.app"
[[ $(find "$tmp" -mindepth 1 -maxdepth 1 | wc -l) -eq 1 ]] || fail "Unexpected archive contents"
prop() { plutil -extract "$1" raw "$app/Contents/Info.plist"; }
[[ $(prop CFBundleIdentifier) == com.sirrcartierr.scarrlett && $(prop CFBundleVersion) == "$build" && $(prop CFBundleShortVersionString) == "$version" ]] || fail "Wrong app or build"
[[ $(prop LSMinimumSystemVersion) == 26.0 ]] || fail "Review minimum system requirements"
lipo -verify_arch arm64 "$app/Contents/MacOS/Scarrlett"
codesign --verify --deep --strict "$app"
find "$app" -type f \( -iname '*.p12' -o -iname '*.pem' -o -iname '*.log' -o -iname '*.sqlite*' -o -iname '.env*' -o -iname '*.mobileprovision' \) -print > "$tmp/files"
[[ ! -s "$tmp/files" ]] || fail "Unexpected private file"
# Never print potentially sensitive matches.
pattern='/Users/[^/]+/|BEGIN [A-Z ]*PRIVATE KEY|Bearer [A-Za-z0-9._-]{24,}|scarrlett://soundspace/[a-zA-Z0-9_-]{22}|gh[pousr]_[a-zA-Z0-9]{30,}'
if LC_ALL=C grep -raiEq "$pattern" "$app" "${@:6}" ; then
  fail "Possible private data in package or diagnostics"
else
  [[ $? == 1 ]] || fail "Content scan failed"
fi
echo "Verified checksum, identity, arm64, minimum OS, signature integrity and sensitive-data patterns for $version ($build)"
if [[ $mode == local ]]; then echo "Local inspection only. Distribution approval skipped."; exit 0; fi
[[ $mode == public ]] || fail "Use local or public"
codesign -dv --verbose=4 "$app" 2>&1 | grep '^Authority=Developer ID Application:' || fail "Developer ID required"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"
