<div align="center">
  <img src="Site/Monogram.png" alt="Scarrlett app icon" width="96">
  <h1><img src="Site/signature.svg" width="260" alt="Scarrlett"></h1>
  <p><strong>A native music player for Mac with word-synced lyrics.</strong></p>
  <p>Search YouTube Music, play local files, and keep the current lyric in view while you work.<br>Built with SwiftUI and AVFoundation. You can start as a guest.</p>
  <p>
    <a href="https://github.com/SirrCartierr/Scarrlett/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/SirrCartierr/Scarrlett?style=flat-square&amp;color=e82948"></a>
    <a href="https://github.com/SirrCartierr/Scarrlett/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/SirrCartierr/Scarrlett/total?style=flat-square&amp;color=333"></a>
    <img alt="macOS 26+ on Apple silicon" src="https://img.shields.io/badge/macOS_26+-Apple_silicon-333?style=flat-square">
    <a href="LICENSE"><img alt="GPL-3.0-only" src="https://img.shields.io/badge/license-GPL--3.0--only-333?style=flat-square"></a>
    <a href="LICENSE-DOCS.md"><img alt="Documentation CC BY-SA 4.0" src="https://img.shields.io/badge/docs-CC_BY--SA_4.0-333?style=flat-square"></a>
  </p>
  <p>
    <a href="https://sirrcartierr.github.io/Scarrlett/">Website</a> ·
    <a href="https://github.com/SirrCartierr/Scarrlett/releases/latest">Download</a> ·
    <a href="#features">Features</a> ·
    <a href="#installation">Installation</a> ·
    <a href="Docs/Guide.md">Guide</a> ·
    <a href="CHANGELOG.md">Changelog</a>
  </p>
  <a href="https://sirrcartierr.github.io/Scarrlett/#player"><img src="Site/preview.jpg" width="900" alt="After Rain playing in Scarrlett with highlighted lyrics beside the cover"></a>
  <p><a href="https://sirrcartierr.github.io/Scarrlett/#player">Watch the 14-second player demo</a></p>
</div>

## Why Scarrlett

Follow a verse without losing your place. Scarrlett highlights each word when timing is available, keeps the current line centred and lets you jump back by clicking a lyric. When you switch to another app, a floating mini player can keep that line beside your work.

## Table of contents

[Features](#features) · [Screenshots](#screenshots) · [Installation](#installation) · [Usage](#usage) · [Building from source](#building-from-source) · [Notes](#notes) · [Contributing](#contributing) · [License](#license) · [Branding](TRADEMARK.md) · [Acknowledgements](#acknowledgements) · [Star history](#star-history) · [Contributors](#contributors)

## Features

| Area | What you can do |
| --- | --- |
| Discover | Find tracks and artists, open profiles and explore albums without interrupting playback. |
| Lyrics | Pick timing, alignment and colours. Enable individual online sources and use translations where available. |
| Playback | Start a fresh queue from search, play a track next or let autoplay recommend music. |
| Sound | Adjust ten EQ bands, store per-song settings and fine-tune balance or headphone crossfeed. |
| Appearance | Use artwork colours that stay consistent across the album. Switch between a full window, floating card and pill. |
| Library | Keep likes and playlists locally, transfer playlists from files or opt into account sync. |
| System controls | Use macOS Now Playing commands. Optional lyric artwork is visible to anyone who can see system media artwork. |

## Screenshots

| Equalizer | Sound |
| --- | --- |
| ![Equalizer](Site/Equalizer.jpg) | ![Sound preferences](Site/Sound.jpg) |

<p align="center"><img src="Site/mini.png" width="490" alt="Scarrlett mini player"></p>

## Installation

**[Download Scarrlett 1.6.5 for Mac](https://github.com/SirrCartierr/Scarrlett/releases/download/v1.6.5/Scarrlett-1.6.5.zip)** · [Build 66 release notes](Update-1.6.5.md) · [First install](Docs/Friends.md)

Requires Apple silicon and macOS 26 or later. This build is ad hoc signed without Apple notarisation. If macOS blocks the app, keep your security settings intact and [report the warning](https://github.com/SirrCartierr/Scarrlett/issues).

Extract the ZIP and move Scarrlett to Applications. Launch it there. For subsequent updates, open **Settings → General → Check for Updates**. The independent updater verifies the signed feed and archive. Build 66 adds a single-instance check across desktops.

**Windows** is planned after the Mac version is complete. No Windows installer is available yet.

## Usage

1. Choose a song on **Home**, browse **Explore** or press **⌘K** to search. Streaming requires internet access. No separate player, account or pasted URL is required for public tracks.
2. Click the cover, title or credits in the bottom bar to open **Now Playing**. Switch between **Artwork** and **Lyrics**. Press **Esc** to go back.
3. To enable online lyrics, open the sliders menu **Appearance and lyrics** and turn on **Online lyric lookup**. Choose individual sources in Settings → Lyrics.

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

## Building from source

With Xcode 26 or later installed, open `Scarrlett.xcodeproj`, select the **Scarrlett** scheme and press **⌘R**. To create a locally signed release ZIP in the parent directory, run the following from the repository root.

```sh
bash package.sh GCC_GENERATE_DEBUGGING_SYMBOLS=NO
```

The default build uses SwiftUI, AVFoundation, URLSession, Keychain and SQLite. See [account setup](Docs/Accounts.md) before connecting a fork to your own backend. The distribution build includes a pinned Ed25519 public key. Its lyrics and playback design draw inspiration from [ytm-rs](https://github.com/grapedjuice/ytm-rs).

[Testing and diagnostics](Tests/README.md) · [Report an issue](https://github.com/SirrCartierr/Scarrlett/issues)

## Notes

Use only files and services you have permission to access. Availability depends on the provider and your region. See [Privacy](Docs/Privacy.md), [Terms](Docs/Terms.md) and [Connections](Docs/Connections.md) before linking an account.

## Contributing

Read the [contributing guide](CONTRIBUTING.md) before submitting changes. For security concerns, [report privately](SECURITY.md).

Check [open issues](https://github.com/SirrCartierr/Scarrlett/issues) first. For bugs, include your macOS version, Scarrlett build and steps to reproduce. Remove private library data and tokens. For a pull request, describe what changed and include the tests you ran.

> Use your own backend and credentials for independent deployments. The source code license does not provide access to hosted accounts, private services or signing keys.

## License

Copyright © 2026–2027 Ammar Azali and Scarrlett contributors.

Scarrlett’s original code is licensed under the [GNU General Public License, version 3 only](LICENSE) (GPL-3.0-only), without warranty. Third-party music, lyrics, artwork and trademarks remain with their respective owners.

Original documentation and website guide text are licensed under [CC BY-SA 4.0](LICENSE-DOCS.md). See [copyright and scope](COPYRIGHT.md) and [third-party notices](NOTICE.md) before reusing material.

### Branding and trademarks

The Scarrlett name, red monogram and cursive wordmark identify official releases. See the [branding and trademark policy](TRADEMARK.md) for examples of how to credit Scarrlett, share official builds and brand an independent fork.

## Acknowledgements

- [Aeri](https://github.com/grapedjuice/aeri), formerly ytm-rs, inspired the listening preferences, lyrics experience and README structure.
- [LRCLIB](https://lrclib.net/) and the [other lyric providers](Docs/Guide.md#finding-lyrics) supply timing and lyrics when available.
- [Supabase](https://supabase.com/) supports optional account sync.
- [Expand Marketing](https://www.expandmarketing.io/) inspired the download website layout.

## Star History

[![Scarrlett star history](https://api.star-history.com/chart?repos=SirrCartierr/Scarrlett&type=date&legend=bottom-right)](https://www.star-history.com/#SirrCartierr/Scarrlett&Date)

## Contributors

[![Scarrlett contributors](https://contrib.rocks/image?repo=SirrCartierr/Scarrlett)](https://github.com/SirrCartierr/Scarrlett/graphs/contributors)

[See everyone who contributed](https://github.com/SirrCartierr/Scarrlett/graphs/contributors).
