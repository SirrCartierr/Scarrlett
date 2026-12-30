# Scarrlett 1.4.3 · Build 43

- Search by title and artist together. See the credited artist beside a recording, open collaborators and browse more songs when the catalogue supplies matching IDs.
- Choose **Covers** in song results or Liked Songs. Scroll horizontally on a trackpad, use the mouse wheel over the covers or use arrow keys with the strip focused. Select a row to browse. Choose Play or press Return with the strip focused to start listening. Choose List to restore one-click playback.
- Browse fewer images at once. Scarrlett keeps up to five covers on either side of the selection, uses a 12 MiB decoded artwork cache target and drops inactive search views. Back keeps up to eight detail pages per tab.
- Refined glass edges and contrast across navigation, settings, playback controls, queue and mini player. The background uses a smaller blurred copy while the main cover stays sharp.

This Apple silicon build requires macOS 26 or later. It is ad hoc signed and has not been notarized by Apple. The companion archive is optional.

### Checks on this Mac

Three optimized runs per version with muted preview audio and generated artwork gave these median app process footprints in MiB. The baseline was build 42. These tests used the candidate before the final compact toolbar and local cover adjustments. Results can vary with artwork and streams.

| Measurement | 1.4.2 | 1.4.3 candidate |
| --- | ---: | ---: |
| Launch | 6 | 6 |
| After two minutes | 81 | 71 |
| Highest browsing sample | 220 | 206 |
| One minute after returning Home | 111 | 103 |

Checked live catalogue metadata for a song, artist and duet. Local checks covered 1,000 results, navigation, cover selection, queue isolation, offline and empty states, playback widths, the mini player, HLS handoff and two 80-second AAC streams with lyric timing. Instruments could not attach. A separate leaks sample reported about 20 KB in system XPC connection cycles. Physical trackpad and VoiceOver interactions and live streaming memory were not separately measured.
