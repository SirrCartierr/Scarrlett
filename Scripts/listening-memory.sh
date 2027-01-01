#!/bin/bash
# Read-only. Redirect stdout to a private CSV. Use --once for a baseline.
set -euo pipefail
pid=$(pgrep -x Scarrlett)
[[ $pid =~ ^[0-9]+$ ]] || { echo "Run one Scarrlett instance" >&2; exit 1; }
echo 'minute,rss_mib'
for minute in 0 10 20 30 40 50 60; do
  if (( minute )); then sleep 600; fi
  [[ $(pgrep -x Scarrlett) == "$pid" ]] || { echo "Player changed" >&2; exit 1; }
  ps -p "$pid" -o rss= | LC_ALL=C awk -v m="$minute" 'NF {printf "%d,%.1f\n",m,$1/1024} END {if (!NR) exit 1}'
  if [[ ${1:-} == --once ]]; then break; fi
done
