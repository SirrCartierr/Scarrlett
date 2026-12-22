#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/glass-test
case "${1:-Regression}" in
  Regression|Sample|Audit|Transition|Continuous) check=${1:-Regression} ;;
  *) echo "Choose Regression, Sample, Audit, Transition or Continuous"; exit 1 ;;
esac
if [[ "$check" == Audit || "$check" == Transition || "$check" == Continuous ]]; then
  if [[ ! -f .build/catalog-sample.json ]]; then
    echo "Run bash Tests/check.sh Sample first to collect live catalogue results."
    exit 1
  fi
fi
swiftc -parse-as-library -swift-version 6 ${SWIFT_TEST_FLAGS:-} -module-cache-path .build/modules Sources/{Desktop,CollectionStore,Lyrics,LyricDepot,LyricSources,LyricStyle,LyricLayout,Player,Preview,Services,Streaming,Discovery,Queue}.swift "Tests/$check.swift" -o ".build/glass-test/$check"
NSUnbufferedIO=YES ".build/glass-test/$check"
