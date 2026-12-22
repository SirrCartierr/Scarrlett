#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/glass-test
swiftc -parse-as-library -swift-version 6 ${SWIFT_TEST_FLAGS:-} -module-cache-path .build/modules Sources/{Desktop,CollectionStore,Lyrics,LyricDepot,LyricSources,LyricStyle,Player,Preview,Services,Streaming,Discovery,Queue}.swift Tests/Live.swift -o .build/glass-test/live95
.build/glass-test/live95
