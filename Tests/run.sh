#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/glass-test
sed '/^@main struct Scarrlett/,/^}/d' Sources/Scarrlett.swift > .build/glass-test/Deck.swift
swiftc -swift-version 6 ${SWIFT_TEST_FLAGS:-} -module-cache-path .build/modules Sources/{PlaylistLink,Migration,Transfers,Connections,Listening,Devices,Presence,Art,Playlists,Updates,AccountPanel,Cloud,Controls,Desktop,CollectionStore,Karaoke,Lyrics,LyricDepot,LyricSources,LyricStyle,LyricLayout,StyleEditor,Player,Preview,Queue,Discovery,LibraryViews,Services,Streaming}.swift .build/glass-test/Deck.swift Tests/main.swift -o .build/glass-test/check
.build/glass-test/check
