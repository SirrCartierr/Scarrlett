# Scarrlett

**[1.6.5 · build 66](Update-1.6.5.md)** keeps one player open during launches and updates. The update feed is signed. The Mac app is ad hoc signed and has no Apple notarisation.

A native music player for **Apple silicon Macs running macOS 26 or later**. Search public YouTube Music tracks, play your own audio, and follow word-timed lyrics over animated glass. Listening works without an account.

**[Download Scarrlett 1.6.5](https://github.com/SirrCartierr/Scarrlett/releases/download/v1.6.5/Scarrlett-1.6.5.zip)** · [First install](Docs/Friends.md) · [Guide](Docs/Guide.md) · [Release notes](Update-1.6.5.md)

![Profile and Settings inside the player with a working playback bar](Docs/Settings-1.3.0.gif)

*Press ⌘, to open Settings while a song plays.*

## What’s new in 1.6.5 · build 66

Updates wait for Scarrlett to close before reopening it. Duplicate launches activate the running player.

## Earlier in 1.6.4 · build 65

The background stays consistent across an album. Under Playback, enable optional lyric artwork for system media controls. Anyone who sees that artwork may see the current line.

## Earlier in 1.6.3 · build 64

Both account unlock buttons share one request. Background session saves stay silent. The red monogram now uses its own asset name, and the native updater cleans up its staging folder before quitting.

## Earlier in 1.6.2 · build 63

Choose a different song from Home or Search to replace the previous album and manual requests. With Autoplay enabled, recommendations follow your new pick. Choosing a track inside the queue keeps the rest of the queue intact.

## Earlier in 1.6.1 · build 62

Adjust ten EQ bands, save a preset for a song, and use speed, reverb and crossfade with local tracks. Choose a compact pill or card for Mini Player. Artist portraits now load from search suggestions, and Escape returns from Settings.

## Earlier in 1.5.7 · build 60

A red handwritten Home button, artwork-inspired colour gradients and a native signed updater. From 1.5.2 or later, choose Scarrlett → Check for Updates… to install and relaunch.


## What’s new in 1.5.2 · build 55

- Install this version manually once. Future signed releases can download and install in Scarrlett. Choose Scarrlett → Check for Updates… or enable installation on quit in Settings.
- Artist profiles and exact artist searches load the full Albums list, including separate deluxe editions when available.
- Open credited artists and albums from Now Playing and the play bar. Missing links open a focused search.
- Lyrics match more live performance titles. One service denying access no longer labels a missing recording as restricted.

## What’s new in 1.5.1 · build 54

- Both lyric views wait for the first timed word and fill missing word endings progressively.
- Settings no longer puts a red focus outline around whole groups. Search results use a subtle highlight.
- Release packaging removes local build paths and checks the archive for sensitive data.
- Added a first-install guide and a memory sampling script for testers.

## What’s new in 1.5.0 · build 53

- Search stays visible in Cinematic. Click the field or use ⌘K while listening.
- Open credited artists directly from song suggestions. Cover Flow no longer takes keyboard focus when it appears.
- Artist profiles show up to five Top Songs, followed by available albums, playlists and related artists. Choose See All for more songs.

## What’s new in 1.4.9 · build 52

- Search shows the artist profile above Cover Flow. Play follows the selected song and stays beside List.
- Open Mood in Now Playing to choose Artwork, Split View or Cinematic. Lyrics Style now applies to both lyric views, including the preview.
- The profile picture opens settings, playlists, updates and file actions.
- The album background stays centred and waves pause with playback. The small line beside fading lyrics is gone.

## What’s new in 1.4.8 · build 51

Soundspace lets friends choose YouTube Music songs together over the internet. Open the two-person tab beside Library, start a room and send the private invite to friends running 1.4.8. Keep the host Mac awake. Each listener plays their own stream.

## What’s new in 1.4.7 · build 50

In Now Playing, select Cinematic for centered lyrics over dimmed artwork. Choose Split View to return to the side-by-side layout. Search results now feature larger artist photos, titles and controls.

## What’s new in 1.4.6 · build 49

Album colours carry through the background, lyrics and controls. Made for You reuses recent recommendations at launch. Click the Scarrlett signature to return to the top of Home. The app loads the Gothic S directly for the Dock.

## What’s new in 1.4.5 · build 46

Scarrlett has a new crimson S icon and a handwritten wordmark. Recommended Albums fills more of Home on wide displays. Search covers respond immediately while the song list catches up after scrolling settles.

## What’s new in 1.4.4 · build 45

Browse Recommended Albums with Cover Flow on Home while your music keeps playing. Artwork uses a smaller cache and the ambient waves render at lower resolution.

## What’s new in 1.4.3 · build 43

Search for a song and its artist together. Open the credited profile or browse matches using Covers. Scroll over the artwork or use the arrow keys to select a track, then choose Play. The same view is available in Liked Songs. The player uses less space for cached artwork and releases inactive search screens.

## What’s new in 1.4.2 · build 42

Lyrics follow the cover with a crisp word sweep. Playback reads farther ahead across short network requests. Under Playback, try smart shuffle, chart regions, hidden recommendations, skip on dislike and a local waveform. Mini Player adds automatic switching and paired lyrics.

## What’s new in 1.4.1 · build 39

Queue requests stay ahead of the remaining album. Open Up Next beside live lyrics with ⌘U. Bright covers dim automatically. Hold a filled heart to remove a like or click to confirm.

## What’s new in 1.4.0 · build 38

[Import a playlist by link](Docs/Connections.md#playlist-link) from your connected Spotify account. Preview it, review matches and choose whether to skip repeats. Direct access remains limited to invited accounts. JSON and CSV imports work for everyone.

## What’s new in 1.3.9 · build 37

Anyone can [import Spotify playlists](Docs/Connections.md#transfer-your-music) from JSON or CSV in guest mode. Select multiple playlists, fix matches and check transfer history. Direct Spotify connections remain invitation-only.

[Privacy](Docs/Privacy.md) · [Terms of use](Docs/Terms.md) · [Sample CSV](Site/Playlist.csv)

## What’s new in 1.3.8 · build 36

[Connections](Docs/Connections.md) now starts with Spotify playlist transfers. Spotify limits direct connections to the owner and five invited accounts. Anyone with a Spotify playlist JSON export can import it. This release also adds ListenBrainz browser sign-in, removes Last.fm and reorganizes the Discord preview and controls.

## What’s new in 1.3.7 · build 35

Settings → Connections adds optional listening services, Discord activity, Stream Deck controls and Scarrlett Link for iPhone. Settings → Appearance can follow each cover or keep a fixed scarlet or custom accent. [Setup, companion requirements and verification limits](Docs/Connections.md).

## What’s new in 1.3.6 · build 34

Scarrlett buffers more of the current song and retries a silent AAC stream near the point where the audio dropped out. Improved duration checks help prevent early skips and silent overruns.

[Playback fixes and release notes](Update-1.3.6.md)

## Highlights from 1.3.0

<img src="Sources/Scarrlett.xcassets/ScarrlettMonogram.appiconset/icon_128x128.png" align="right" width="88" alt="Scarrlett’s red monogram">

- **Settings inside the player.** Press **⌘,** for General or click your avatar for Profile. Search across sections, edit your profile and check for updates while the playback bar stays available. On narrow windows use the Settings back button to browse categories.
- **Appearance.** Champagne highlights complement the crimson waves. Customize the accent in Appearance.
- **More controls.** Pin the main window, put the mini player on all desktops, see the next lyric, keep the seek handle visible or try a local EQ preset.
- **Liquid Glass profile.** The profile and editor now use glass controls, a framed portrait and Scarrlett’s crimson waves. Library shortcuts adapt to narrow windows.
- **Profile & Settings.** Click the avatar or press **⌘,**. Edit your profile, view listening time and favourite artists, search settings and create themes. Signed-in profile edits sync separately from your library.
- **Listening controls.** Tune local audio with a three-band equalizer, level normalization and crossfade. Choose a streaming quality preference, set the mini player width and manage offline audio in Downloads.
- **Library replaces the Liked Songs tab.** Your hearts are the first thing you see. Switch between Liked Songs, Playlists, Albums, Artists and Saved Playlists. Search within any section while your music keeps playing.
- **Your playlists.** Choose **New Playlist** in Library or **Add to Playlist** beside a liked streaming track. Reorder songs, include repeats and pick a cover. **More → Playlists** jumps straight to your lists.
- **Take a copy to another Mac.** Export your library to JSON, then import it on the other Mac. You can also export individual playlists to CSV.
- **Optional accounts.** Google sign-in and sync were confirmed on one Mac with build 25. Access is still in testing. Open **More → Profile & Settings → Account & Sync → Continue with Google**. Choose **Merge my saves** to copy guest likes and playlists. Keep a JSON backup while recovery on a second physical Mac is being verified. Public playback and local playlists work without an account.
- **Updates.** Manage daily GitHub update checks in Settings → General. The native updater verifies signed releases before installation.

[What’s in 1.1.8](Update-1.1.8.md) · [Privacy and storage](Docs/Privacy.md) · [Release process](Docs/Releasing.md)

## Get started

1. Download the ZIP, unzip it and drag **Scarrlett.app** into Applications. This build is locally signed and has no Apple notarisation. macOS may block it on first launch. You can also [build it from source](#build-from-source).
2. Choose a song on **Home**, browse **Explore** or press **⌘K** to search. Streaming requires internet access. No separate player, account or pasted URL is required for public tracks.
3. Click the cover, title or credits in the bottom bar to open **Now Playing**. Switch between **Artwork** and **Lyrics**. Press **Esc** to go back.
4. To enable online lyrics, open the sliders menu **Appearance and lyrics** and turn on **Online lyric lookup**. Choose individual sources in Settings → Lyrics.

### Follow the music

**Glide + Centre** keeps the current line near the middle of the panel. Click a timed line to seek. Scroll to read ahead and following resumes after your chosen delay. If you previously selected **Manual**, choose **Resume following** to switch back to Glide.

Use the heart to save a track and its cover in **Library → Liked Songs**. Open the queue to reorder upcoming tracks, choose **Play Next** or turn on **Autoplay** for related music. The mini player keeps the current line and playback controls visible while you work.

| Shortcut | Action |
| --- | --- |
| ⌘K | Search from any tab |
| Space | Play or pause |
| ⌘L | Show or hide lyrics |
| ⌘U | Show or hide the queue |
| ⇧⌘M | Open the mini player |
| ⌘O | Open local audio or an M3U/M3U8 playlist |

## Lyrics and privacy

Online lyrics are optional. Enabled providers can receive recording IDs or song details for the current track and up to two upcoming tracks. [See what each provider receives](Docs/Guide.md#finding-lyrics).

Timing and translations depend on the recording. Scarrlett uses supplied word, syllable or line timings and displays plain text when timing is unavailable. You can also [import LRC or TTML lyrics](Docs/Guide.md#lyric-files).

Scarrlett is an independent project. It uses an unofficial YouTube Music integration for public recordings. Some tracks require sign-in or are unavailable in certain regions. Service changes can affect playback.

## Build from source

With Xcode 26 or later installed, open `Scarrlett.xcodeproj`, select the **Scarrlett** scheme and press **⌘R**. To create a locally signed release ZIP in the parent directory, run the following from the repository root.

```sh
bash package.sh GCC_GENERATE_DEBUGGING_SYMBOLS=NO
```

The default build uses SwiftUI, AVFoundation, URLSession, Keychain and SQLite. See [account setup](Docs/Accounts.md) before connecting a fork to your own backend. The distribution build includes a pinned Ed25519 public key. Its lyrics and playback design draw inspiration from [ytm-rs](https://github.com/grapedjuice/ytm-rs).

[Testing and diagnostics](Tests/README.md) · [Report an issue](https://github.com/SirrCartierr/Scarrlett/issues)
