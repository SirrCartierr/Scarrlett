#!/bin/bash
# Run on every packaging attempt. Optional argument is a previous git release.
set -euo pipefail
cd "$(dirname "$0")/.."
project=Scarrlett.xcodeproj/project.pbxproj
extract_versions() {
  sed -nE 's/.*CURRENT_PROJECT_VERSION = ([0-9]+); MARKETING_VERSION = ([0-9.]+);.*/\1 \2/p' | sort -u
}
current=$(extract_versions <"$project")
[[ "$current" =~ ^[0-9]+\ [0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Align both Xcode version and build numbers."; exit 1; }
read -r build version <<< "$current"
[[ -s "Update-$version.md" ]] && grep -qF "$version" README.md || { echo "Update the README and Update-$version.md."; exit 1; }
if [[ -n "${1:-}" ]]; then
  previous=$(git show "$1:$project" | extract_versions)
  read -r old prior <<< "$previous"
  [[ $build -gt $old ]] || { echo "Increase the build past $old."; exit 1; }
  awk -v a="$version" -v b="$prior" 'BEGIN {
    split(a,x,".");split(b,y,".");
    for (i=1; i<=3; i++) if (x[i]+0 != y[i]+0) exit !(x[i]+0 > y[i]+0);
    exit 1
  }' || { echo "Increase the release version past $prior."; exit 1; }
fi
echo "Scarrlett $version ($build). Check the icon, migration, playback and update path. Publish a release for friends to be notified."
