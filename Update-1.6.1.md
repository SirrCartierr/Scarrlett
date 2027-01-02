# Scarrlett 1.6.1 · Build 62

This release includes the 1.6.0 preview features. Try the ten-band EQ, per-song presets, smart shuffle interval, compact Mini Player and local crossfade. Artist portraits now load from autocomplete. Escape now has a dedicated Settings shortcut. Custom EQ presets can be renamed without replacing another preset. An active volume fade is cancelled when playback stops. A malformed song curve falls back to the global EQ. The AAC silence detector avoids reading preferences on every clock tick.

For Apple silicon on macOS 26 or later. The ZIP and update feed are signed with the existing updater key. The app is ad hoc signed and has no Apple notarisation. macOS may block a first install or request Keychain approval again. HLS bypasses the AAC effects processor.

## Verification on 2 January 2027

- Opened Drake directly from autocomplete on build 61. On 62, matched artist identifiers and artwork URLs against full search for Drake, Taylor Swift and Coldplay.
- Reproduced Escape failing in Equalizer on 61. On 62, Escape closed Settings and restored search focus.
- Played two local 45-second WAV test signals in Guest mode with speed at 0.8×, reverb at 20% and crossfade set to three seconds. Playback advanced automatically. Restored the settings and verified the Mini Player round trip retained 0:12 while paused.
- Automated checks passed for ten EQ bands, mono, volume, queue order, lyrics, stopping during a pause fade and malformed EQ data. Simulated idle periods through 60 minutes, wake and reconnect passed.
- Twelve layouts matched build 61 at the sampled pixels. This covers six window sizes, mini, pill and four settings panels. Motion, accessibility variants and the full scene matrix still need review.
- Manual replacement of 1.5.7 succeeded. The installed executable matched the release and the feed and archive signatures passed verification. Automatic installation and Keychain continuity remain unverified. Physical route changes, multi-device sessions, real network playback and extended real-time idle still need testing.
- Two 80-second local AAC fixtures passed pause, backward seek, delayed range reads and 3,019 lyric timing checks.
- The three-deck signal probe produced no recorded measurements. Gapless timing remains unverified.
