# Scarrlett

macOS 26+ · SwiftUI · Developer preview 0.2

Open Scarrlett.xcodeproj in Xcode 26 or later and press ⌘R. For local files and YouTube, you can also use `swift run`.

## Playback

- **Local** — Press ⌘O to open audio or an M3U/M3U8 playlist. Place a matching UTF-8 file such as Song.lrc beside Song.mp3. Click a lyric to seek. Export writes absolute local paths.
- **Apple Music** — Select a signing team in Xcode and use a registered bundle ID with [MusicKit](https://developer.apple.com/musickit/) enabled. Build the app target, select Apple Music and grant access. Requires a subscription. Live playback is unverified.
- **YouTube** — Paste a public video or playlist URL, including YouTube Music share links. Click Load, then Play. The embedded player requires permission from the content owner to embed. No private library sync.
- **Spotify** — Unsupported under the current [integration policy](https://developer.spotify.com/policy).

No Scarrlett account. The selected source is remembered on this Mac. Loading a YouTube link connects to Google. Switching sources stops or pauses playback.
