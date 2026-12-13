# Scarrlett

A lyrics-first music player for Mac by SirrCartierr. The first developer preview pairs a Liquid Glass queue and playback controls with large, time-synced lyrics.

## Run on your Mac

Use macOS 26 or later with Xcode 26 or later installed. Open Package.swift in Xcode and press Run, or use Terminal.

```sh
git clone https://github.com/SirrCartierr/Scarrlett.git
cd Scarrlett
swift run
```

This preview builds from source. There is no signed installer yet.

## Play your first song

1. Put a local song such as Midnight.mp3 and a UTF-8 file named Midnight.lrc in the same folder. Use lyrics you have permission to use. To test timing, paste these lines into the LRC file.

   ```text
   [00:00.00]The last train leaves the bay
   [00:04.50]My window fills with rain
   [00:09.00]The streetlights spell your name
   ```

2. Press Command-O and select the audio file. Press Space to play or pause. Click a lyric to seek to it.
3. Select multiple songs or a local M3U or M3U8 playlist to replace the queue. Export playlist saves an M3U8 with absolute local paths. Keep it private if paths include personal details. Moving the audio files breaks those references.

## Service support

Open externally launches Apple Music, Spotify or YouTube Music in the default browser. Scarrlett does not receive credentials, read accounts, fetch lyrics or play streaming audio. The queue lives in memory until you export it or close the app.

### Roadmap

- Evaluate [MusicKit](https://developer.apple.com/musickit/) for authorized Apple Music library access and subscription playback.
- Test which user playlists are available through the [YouTube Data API](https://developers.google.com/youtube/v3/docs/playlists/list) with read-only consent. Verify YouTube Music coverage separately.
- Keep Spotify external under the [Spotify Developer Policy](https://developer.spotify.com/policy), which restricts integrations with other services and lyrics.
- Add a compact floating player, accessibility testing and signed macOS distribution.
