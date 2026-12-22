# Scarrlett

A native music player for **Apple silicon Macs running macOS 26 or later**. Search public YouTube Music tracks, play your own audio, and follow word-timed lyrics over animated glass. Listening works without an account.

**[Download 1.1.8 stable](https://github.com/SirrCartierr/Scarrlett/releases/download/v1.1.8/Scarrlett-1.1.8.zip)** · **[Try 1.2.0 preview](https://github.com/SirrCartierr/Scarrlett/releases/tag/v1.2.0-beta.3)** · [Guide](Docs/Guide.md) · [Release notes](Update-1.2.0.md)

![Scarrlett showing After Rain in Now Playing, with rose word highlights, album artwork and a glass playback bar](Docs/now-playing.jpg)

*Try this view with **More → Preview**, then select **Lyrics Style → Garnet**.*

## What’s new in the 1.2.0 preview

<img src="Sources/Scarrlett.xcassets/AppIcon.appiconset/icon_128x128.png" align="right" width="88" alt="Scarrlett’s scarlet spider lily on black">

- **Your playlists.** Open **More → Playlists** or choose **Add to Playlist** on a song. Reorder tracks, include repeats, pick a cover and keep albums, artists and public playlists together.
- **Take a copy to another Mac.** Export your library to JSON, then import it on the other Mac. You can also export individual playlists to CSV.
- **Optional accounts.** Google sign-in and initial library sync have been verified on a Mac in preview 3 (build 20). Access is still in testing. Open **More → Account → Continue with Google**. Choose **Merge my saves** to copy guest likes and playlists. Keep a JSON backup while recovery on a second physical Mac is being verified. Public playback and local playlists work without an account.
- **Update reminders.** Once you install this preview, Scarrlett checks GitHub daily for stable releases. A small dot on **More** lets you review a new version after your song ends. Installation is manual in this preview.

[What’s in 1.1.8](Update-1.1.8.md) · [Privacy and storage](Docs/Privacy.md) · [Release process](Docs/Releasing.md)

## Get started

1. Choose the stable ZIP or the preview ZIP, unzip it and drag **Scarrlett.app** into Applications. Both builds are locally signed and have no Apple notarisation. macOS may block it on first launch. You can also [build it from source](#build-from-source).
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

The default build uses SwiftUI, AVFoundation, URLSession, Keychain and SQLite. See [account setup](Docs/Accounts.md) before connecting a fork to your own backend. The distribution build adds Sparkle. Its lyrics and playback design draw inspiration from [ytm-rs](https://github.com/grapedjuice/ytm-rs).

[Testing and diagnostics](Tests/README.md) · [Report an issue](https://github.com/SirrCartierr/Scarrlett/issues)
