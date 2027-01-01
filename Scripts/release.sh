#!/bin/bash
# Signed Sparkle feeds for Developer ID or local ad hoc distribution.
set -euo pipefail
cd "$(dirname "$0")/.."
path="$PWD/.build/distribution"
mkdir -p "$path"
archive="$path/Sparkle-2.11.0.zip"
if [[ ! -f "$archive" ]]; then
  curl -fLsS --proto '=https' --proto-redir '=https' https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-for-Swift-Package-Manager.zip -o "$archive"
fi
echo "f5328479d1cc4474e22ee872b4bba05f1db736490aedf9edfa50cf07f98a6c15  $archive" | shasum -a 256 -c -
stage=$(mktemp -d "$path/stage.XXXXXXXX")
ditto -x -k "$archive" "$stage"
tools="$stage/bin"
frameworks="$stage/Sparkle.xcframework/macos-arm64_x86_64"
mode=public
account=com.sirrcartierr.scarrlett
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
  key=$("$tools/generate_keys" --account "$account" -p)
  [[ $key == "$(cat Scripts/SparklePublicKey.txt)" ]] || { echo "Wrong Sparkle key"; exit 1; }
  [[ -n $key ]] || exit 1
  bash Scripts/check-release.sh
fi
xcodebuild -project Scarrlett.xcodeproj -scheme Scarrlett -configuration Release \
  -derivedDataPath "$path/Native" CODE_SIGNING_ALLOWED=NO \
  "FRAMEWORK_SEARCH_PATHS=\"$frameworks\"" 'LD_RUNPATH_SEARCH_PATHS=@executable_path/../Frameworks' \
  'OTHER_LDFLAGS=-framework Sparkle' "$@" build
app="$stage/Scarrlett.app"
ditto "$path/Native/Build/Products/Release/Scarrlett.app" "$app"
fw="$app/Contents/Frameworks/Sparkle.framework"
ditto "$frameworks/Sparkle.framework" "$fw"
ditto "$stage/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE"
otool -L "$app/Contents/MacOS/Scarrlett" | grep -F '@rpath/Sparkle.framework/'
nm -u "$app/Contents/MacOS/Scarrlett" | grep -F 'SPUStandardUpdaterController'
if (( check )); then
  echo "Updater linked. No signing, notarisation, feed or public build requested."
  exit 0
fi
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
repo='https://github.com/SirrCartierr/Scarrlett/releases'
plutil -replace SUFeedURL -string "$repo/latest/download/appcast.xml" "$plist"
plutil -replace SUPublicEDKey -string "$key" "$plist"
for prop in SUEnableAutomaticChecks SUVerifyUpdateBeforeExtraction SURequireSignedFeed SURequireFeedBundleIdentifier; do
  plutil -replace "$prop" -bool YES "$plist"
done
plutil -replace SUAllowsAutomaticUpdates -bool YES "$plist"
plutil -replace SUAutomaticallyUpdate -bool NO "$plist"
plutil -replace SUScheduledCheckInterval -integer 86400 "$plist"
sign_component() {
  if [[ $mode == local ]]; then codesign --force --sign - "$1"
  else codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$1"; fi
}
contents="$fw/Versions/B"
# Scarrlett is not sandboxed. Avoid shipping the optional sandbox services.
rm -rf "$contents/XPCServices" "$fw/XPCServices"
sign_component "$contents/Autoupdate"
sign_component "$contents/Updater.app"
sign_component "$fw"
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
"$tools/generate_appcast" --account "$account" --embed-release-notes --maximum-deltas 0 --download-url-prefix "$repo/download/v$version/" \
  --release-notes-url-prefix "$repo/download/v$version/" "$out"
"$tools/sign_update" --account "$account" --verify "$out/appcast.xml"
grep -q 'sparkle:edSignature=' "$out/appcast.xml"
grep -q 'com.sirrcartierr.scarrlett' "$out/appcast.xml"
grep -q "$repo/download/v$version/$file.zip" "$out/appcast.xml"
swift Tests/VerifyUpdate.swift "$app" "$out/appcast.xml" "$out/$file.zip"
echo "Review the signed files in $out and test the upgrade before publishing."
