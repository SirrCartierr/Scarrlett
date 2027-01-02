#!/bin/bash
# Native signed updates with a backwards-compatible release feed.
set -euo pipefail
cd "$(dirname "$0")/.."
path="$PWD/.build/distribution"
mkdir -p "$path"
stage=$(mktemp -d "$path/stage.XXXXXXXX")
mode=public
if [[ ${1:-} == --adhoc ]]; then
  mode=local
  shift
fi
if [[ ${1:-} == --check ]]; then
  check=1
  shift
else
  check=0
  if [[ $mode == public ]]; then
  : "${DEVELOPER_ID:?Set your Developer ID Application identity}"
  : "${NOTARY_PROFILE:?Set the notarytool Keychain profile name}"
  [[ "$DEVELOPER_ID" == "Developer ID Application: "* ]] || exit 1
  else
    DEVELOPER_ID=-
  fi
  key=$(cat Scripts/UpdatePublicKey.txt)
  [[ -n $key ]] || exit 1
  bash Scripts/check-release.sh
fi
xcodebuild -project Scarrlett.xcodeproj -scheme Scarrlett -configuration Release \
  -derivedDataPath "$path/NativeDirect" CODE_SIGNING_ALLOWED=NO "$@" build
app="$stage/Scarrlett.app"
ditto "$path/NativeDirect/Build/Products/Release/Scarrlett.app" "$app"
if otool -L "$app/Contents/MacOS/Scarrlett" | grep -q Sparkle || [[ -e "$app/Contents/Frameworks/Sparkle.framework" ]]; then
  echo "Unexpected updater framework" >&2
  exit 1
fi
if (( check )); then
  bash Scripts/sign-update.sh --test
  echo "Native updater built. No production key used."
  exit 0
fi
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
repo='https://github.com/SirrCartierr/Scarrlett/releases'
# Build 59 checks this public key field before accepting a replacement.
plutil -replace SUPublicEDKey -string "$key" "$plist"
sign_component() {
  if [[ $mode == local ]]; then codesign --force --sign - "$1"
  else codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$1"; fi
}
strip -S "$app/Contents/MacOS/Scarrlett"
sign_component "$app"
codesign --verify --deep --strict "$app"
if [[ $mode == public ]]; then
ditto -c -k --keepParent "$app" "$stage/notarize.zip"
xcrun notarytool submit "$stage/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl -a -t exec -vv "$app"
fi
out="$stage/public"
mkdir "$out"
file="Scarrlett-$version"
ditto -c -k --keepParent "$app" "$out/$file.zip"
build=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
(cd "$out" && shasum -a 256 "$file.zip" > "$file.zip.sha256")
bash Scripts/audit-share.sh "$out/$file.zip" "$(cut -d " " -f1 "$out/$file.zip.sha256")" "$version" "$build" "$mode"
cp "Update-$version.md" "$out/$file.txt"
if ! bash Scripts/sign-update.sh "$out" "$version" "$build"; then
  printf 'Resume signing with bash Scripts/sign-update.sh %q %q %q\n' "$out" "$version" "$build" >&2
  exit 1
fi
grep -q 'sparkle:edSignature=' "$out/appcast.xml"
grep -q 'com.sirrcartierr.scarrlett' "$out/appcast.xml"
grep -q "$repo/download/v$version/$file.zip" "$out/appcast.xml"
swift Tests/VerifyUpdate.swift "$app" "$out/appcast.xml" "$out/$file.zip"
echo "Review the signed files in $out and test the upgrade before publishing."
