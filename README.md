# Scarrlett

A native music player for **Apple silicon Macs running macOS 26 or later**. Search YouTube Music, play public tracks directly in Scarrlett and follow the lyrics as each word lights up. You can also play your own audio files and playlists.

**[Download Scarrlett 1.1.8 for Mac](https://github.com/SirrCartierr/Scarrlett/releases/download/v1.1.8/Scarrlett-1.1.8.zip)** · [Release notes](Update-1.1.8.md) · [User guide](Docs/Guide.md)

![Scarrlett showing After Rain in Now Playing, with rose word highlights, album artwork and a glass playback bar](Docs/now-playing.jpg)

*Try this view with **More → Preview**, then select **Lyrics Style → Garnet**.*

## What’s new in 1.1.8

- **More ways to find lyrics.** Better Lyrics joins YouTube Music, LRCLIB and Unison. Scarrlett can also read matching lyrics from an existing local ytm-rs cache while ytm-rs is closed.
- **A better match for each recording.** Scarrlett checks part numbers, artists, versions and duration. Use **Find lyrics** or **Source** to save your preferred match for that recording. **Use automatic** clears the choice.
- **Faster lyrics on first play.** Cached lines appear while online sources finish. Scarrlett can upgrade to word timing when it arrives. This update fixes a spinner that could remain visible after the lyrics had loaded.
- **Garnet.** The new preset pairs rounded lettering with rose highlights and a soft glide. You can still adjust the font, colours, movement and companion text for each language.
- **Playback after a break.** Scarrlett checks prepared audio before using it, replaces expired links and tries to resume from the last position after a connection change.

[See the playback, lyrics and queue test results](Update-1.1.8.md)

## Get started

1. Download the ZIP above, unzip it and drag **Scarrlett.app** into Applications. The build is locally signed and has no Apple notarisation. macOS may block it on first launch. You can also [build it from source](#build-from-source).
2. Choose a song on **Home**, browse **Explore** or press **⌘K** to search. Streaming requires internet access. No separate player, account or pasted URL is required for public tracks.
3. Click the cover, title or credits in the bottom bar to open **Now Playing**. Switch between **Artwork** and **Lyrics**. Press **Esc** to go back.
4. To enable online lyrics, open the sliders menu **Appearance and lyrics** and turn on **YouTube Music and LRCLIB**. You can switch Unison, Better Lyrics and local ytm-rs matching on or off separately.

### Follow the music

**Glide + Centre** keeps the current line near the middle of the panel. Click a timed line to seek. Scroll to read ahead and following resumes after your chosen delay. If you previously selected **Manual**, choose **Resume following** to switch back to Glide.

Use the heart to save a track and its cover in **Liked Songs**. Open the queue to reorder upcoming tracks, choose **Play Next** or turn on **Autoplay** for related music. The mini player keeps the current line and playback controls visible while you work.

| Shortcut | Action |
| --- | --- |
| ⌘K | Search from any tab |
| Space | Play or pause |
| ⌘L | Show or hide lyrics |
| ⌘U | Show or hide the queue |
| ⇧⌘M | Open the mini player |
| ⌘O | Open local audio or an M3U/M3U8 playlist |

## Lyrics and privacy

Online lyrics are optional. Enabled providers can receive recording IDs or song details for the current track and up to two upcoming tracks. Better Lyrics receives title, artist, album and duration when online lookup is enabled. Local ytm-rs matching reads files on your Mac without uploading them. [See what each provider receives](Docs/Guide.md#finding-lyrics).

Timing and translations depend on the recording. Scarrlett uses supplied word, syllable or line timings and displays plain text when timing is unavailable. You can also [import LRC or TTML lyrics](Docs/Guide.md#lyric-files).

Scarrlett is an independent project. It uses an unofficial YouTube Music integration for public recordings. Some tracks require sign-in or are unavailable in certain regions. Service changes can affect playback.

## Build from source

With Xcode 26 or later installed, open `Scarrlett.xcodeproj`, select the **Scarrlett** scheme and press **⌘R**. To create a locally signed release ZIP in the parent directory, run the following from the repository root.

```sh
bash package.sh GCC_GENERATE_DEBUGGING_SYMBOLS=NO
```

Scarrlett uses SwiftUI, AVFoundation and URLSession. Its lyrics and playback design draw inspiration from [ytm-rs](https://github.com/grapedjuice/ytm-rs).

[Testing and diagnostics](Tests/README.md) · [Report an issue](https://github.com/SirrCartierr/Scarrlett/issues)
