# Scarrlett 1.6.0 · Build 61 · Local preview

Open Settings with ⌘, and select Equalizer. Choose a preset or adjust the ten bands from 31 Hz through 16 kHz. The line joins gain settings, not a measured response. Click a value to reset it. Remember bands for this song saves an override on this Mac. Preamp and headroom stay global. Legacy three-band settings remain active until the first edit.

Use Sound to adjust balance, change the volume curve and choose the Mac output. Mono and crossfeed apply to AAC. HLS does not run the audio tap. To prioritise AAC, choose streaming effects before starting a new track. Output changes affect the whole Mac.

Playback includes a recommendation interval, an artist-spacing option, manual queue preferences, display wake and speed controls. Transposition, reverb, bass enhancement and equal-power crossfade are local-deck features. In Soundspace, stream speed returns to normal.

Mini Player includes Pill and Lyrics modes with background opacity, hover controls, snapping and scroll actions. The Style menu in Now Playing keeps the existing view choices. Artist suggestions and profiles can recover missing portraits by matching the exact artist ID.

This build is for local testing. It has no public update feed entry. An ad-hoc build may require Keychain approval again.

## Verification on 2 January 2027

| Check | Status | Evidence |
| --- | --- | --- |
| Native Release build | PASS | Apple silicon, macOS 26 minimum, bundle com.sirrcartierr.scarrlett. Checksum, signature integrity and sensitive-pattern scan passed. |
| Ten-band processing | PASS | Synthetic stereo PCM through StreamProcessor, 48 kHz. Each +6 dB band measured within 0.001 dB at its centre. Zero signal stayed silent on the other channel. Global flat fallback, per-song isolation and peak compensation passed. |
| Volume, mono and queue | PASS | Mono convergence, round trip volume mapping, recommendation interval, append and priority tests passed. |
| Existing regression suite | PASS | Lyrics, local file changes, seeking, artwork, saved likes, queue order, repeat, shuffle, navigation and multilingual layouts passed. |
| Window rendering | PASS | Compared 750, 820, 930, 1096 and 1300 pt at 520 pt high, 1060 × 686 and 490 × 98. Main-window dimensions match. Style label and mini-player material changed intentionally. Rendered the pill and four settings pages. |
| Artist lookup, streaming and audio routes | BLOCKED | No end-to-end live artist, provider, Bluetooth or AirPlay test. Matching requires artwork for the same artist ID. Network quality and transport can affect availability. |
| Native local effects | BLOCKED | The test environment cannot enumerate Audio Units. The original build also crashed creating AVAudioPlayerNode. Basic local playback fallback passed. Actual speed, transpose, reverb, balance, bass, fades and seamless switching require playback verification on a Mac with available units. |
| Session and account behaviour | BLOCKED | No live Google login, cloud handoff or Soundspace multi-device tests. Restoration uses the current streaming queue schema. Remote pickup requires sync consent and an empty player. |
| Keychain and upgrade | BLOCKED | Installed build is ad hoc. No valid signing identity available. No upgrade over an installed copy or notarisation performed. No public release or feed update. |
| Performance | BLOCKED | No sustained idle, energy, Instruments, latency, frame-rate or sleep/wake measurements. Render comparison is not a performance benchmark. |
| Remaining scope | NOT IMPLEMENTED | Direct Chromecast discovery, a custom network speaker browser, cloud sync for new DSP presets, full HLS effects, crossfade on streams, configurable output hotkey, additional named colour themes, preset rename and full queue handoff of shuffle/repeat/device metadata. |

To reproduce the offline checks, run bash Tests/check61.sh followed by the test name Audio61, main, Views61 or Sound135. Preview captures use the deterministic player. Authentication, external device controls and production sync are not exercised.

## Keychain continuity

The local package script accepts SCARRLETT_SIGN_IDENTITY. Leaving it unset produces an ad-hoc build. For distribution, use the existing Developer ID and notarisation flow in Scripts/release.sh. Keep the bundle and signing team stable and compare designated requirements across two successive releases before testing an in-place upgrade. Test account and connection items independently. A migration from ad-hoc signing may prompt once again. No tokens, access controls or saved credentials were changed by this test.
