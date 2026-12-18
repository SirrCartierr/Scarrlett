# Scarrlett 1.1.8 · Build 17

Tested 17 December 2026 · Apple silicon · macOS 26 or later

[GitHub release](https://github.com/SirrCartierr/Scarrlett/releases/tag/v1.1.8) · [How to run the checks](Tests/README.md)

## What changed

- Now Playing displays fast local lyric matches on first launch. A cancelled layout can no longer leave an empty result in the cache.
- Better Lyrics joins YouTube Music, LRCLIB and Unison. A separate read-only option finds matching lyrics on your Mac. Both new switches start on. Your existing online setting still controls all online lyric requests.
- Scarrlett tries title and credit variations, checks the recording, shows a usable result early and can upgrade the timing. You can refresh, select a source, save a manual match or choose **Use automatic**. The optional **Garnet** preset adds soft rose highlights and rounded type. Existing saved styles remain in place.
- The player checks the age of queued work, signed link expiry, opening audio and player health. It discards stale preparation, retries failed selections, reacts to wake and network changes and restores the playback position when it can. A paused queue no longer keeps requesting the rest of a song.

## Fly Away Pt. 2 · Wale & Summer Walker

The catalogue returned two 224-second recordings. In 1.1.1, both came back empty. YouTube Music supplied no usable lyrics. LRCLIB returned no Part 2 match even with Wale alone or the spelling “Part 2”. Its six broader results were about 175–177 seconds long. Unison supplied no usable match by metadata or video ID. Better Lyrics had no usable public cache hit during this check. These observations establish a coverage gap for these recordings. They do not establish why an individual service lacks a submission.

The exact video ID **7YkO0tNnvZM** had a matching BiniLyrics entry in the test Mac’s local ytm-rs cache. The updated player displayed **57 rows, 55 with word cues**, on first load. An earlier build received the correct rows but stayed on the spinner. The SwiftUI view now reads the completed layout before its conditional content and publishes the recording identity and rows together. The optimized player displayed the words after a seek, resize and recording change.

The other ID **kSWGPxFDCuk** had no direct match. Choose **Use other release** if offered. The title, artist credits, album and duration must agree. Scarrlett marks this choice approximate because edits can differ. The shorter original **F7JB71hwjeU** stayed separate. The alternate selection and a manual LRCLIB selection for the original both persisted when the isolated test app reopened. The app reads the cache locally. Downloads do not include it, so results can differ on another Mac.

## Coverage and centring

In a separate live sample of 22 recordings, 16 returned word timing and four returned line timing. One was marked instrumental and one was the second unmatched Part 2 ID. Median time to a first usable result among the 20 successes was 0.139 seconds. The sample included Malay, Japanese and Korean tracks, hip-hop, R&B, pop, a remix and a First Take performance. This small sample cannot predict catalogue-wide coverage.

YouTube Music uses the recording ID. LRCLIB uses metadata. Unison checks the video ID and can fall back to metadata. Better Lyrics receives the title, artist, album and duration for the current song and up to two upcoming songs when online lookup is enabled. The local reader checks compatible ytm-rs version 1 files. You can disable either new option in **Appearance and lyrics**. Scarrlett accepts TTML, LRC, enhanced LRC and plain provider results. It uses word and syllable timing, pronunciation and translations where supplied, with optional system romanisation. Untimed text stays untimed.

The muted native test passed **153 of 153** position checks. Glide and Line each followed 32 consecutive lines in playback and another 32 with a controlled clock. Settled automatic positions were within **0.50 pt** of centre. Manual remained stationary as intended. Checks also covered resuming, seeks in both directions, long wrapped text, translation, track changes and window sizes. The test suite reopened 129 style variants in a fresh process and checked eight writing-system fixtures, cancellation, early results, expired and corrupt caches, and saved choices.

## Playback measurements

Timing runs used the same ordered public recordings, muted playback, the native audio engine and a 21-second deadline per action. Timing ended when the requested recording was playing with a positive audio position. Artwork and online lyrics were disabled in these comparison runs. Each next track had up to 1.1 seconds of preparation time.

| Live check | 1.1.1 | 1.1.8 first run | 1.1.8 final run |
|---|---:|---:|---:|
| Cold selection | 1.088 s | 0.819 s | 0.850 s |
| Median of 20 skips | 0.324 s | 0.310 s | 0.316 s |
| Slowest skip | 0.613 s | 0.466 s | 0.544 s |
| Previous | 0.431 s | 0.381 s | 0.346 s |
| Failed or timed out | 0 of 22 | 0 of 22 | 0 of 22 |

The first updated run also paused for 300 real seconds with no observed clock drift. The next selection advanced in 0.110 seconds and was still advancing three seconds later. In the optimized Now Playing test with artwork and lyrics, Part 2 resolved in 0.549 seconds. The first audio bytes arrived by 0.617 seconds, the player reported ready by 0.970 seconds and the clock advanced by 1.019 seconds. Switching to the second release and back took 0.775 and 0.539 seconds.

### What caused the idle delay

The previous player could inherit an unfinished background lookup indefinitely from a queued selection without checking its age. A controlled test reproduced this path with a delayed lookup, real AVQueuePlayer and simulated idle time. With an injected three-second delay, switching after five simulated minutes took **3.115 seconds before and 0.116 seconds after**. The updated player discarded the stale lookup and made a fresh request. This is one confirmed failure path. The original intermittent live stall could also have other causes.

| Controlled idle | 1.1.1 | 1.1.8 final |
|---|---:|---:|
| 5 min, unfinished lookup | 3.115 s | 0.116 s |
| 15 min, prepared item | 0.151 s | 0.128 s |
| 30 min, prepared item | 0.133 s | 0.139 s |
| 60 min, prepared item | 0.144 s | 0.139 s |

The longer tests verified revalidation. The older player reused its existing item and did not stall in those three cases. The final checks also passed simulated sleep and wake, paused wake, disconnect and reconnect, expiry, a decoder failure, a failed preload, 21 rapid selections and position recovery.

A separate muted queue test played **90 two-second PCM recordings** in order, including one interrupted request that succeeded on retry. Across 89 boundaries the median interval from the observed transition to clock progress was 22.4 ms and the maximum was 48.1 ms. Resident memory for that test process measured 71.05 MiB at track 10 and 71.77 MiB at track 90.

## Limits and verification

- An initial 1.1.1 diagnostic received audio bytes but was still at zero after about 16 seconds. One unoptimized development run also stopped at zero. The optimized UI and comparative runs subsequently passed. The cause of that individual development stall is unconfirmed. Network conditions vary and the small differences in live skip times are not guarantees.
- Playback was muted. Clock progress does not establish audible gaplessness. Physical sleep, Wi-Fi toggling, output-device switching and uninterrupted multi-hour listening were not tested. The 90-track run stressed transitions over three minutes.
- The release is locally signed and has no Apple notarisation. The extracted app passed strict macOS signature verification and its executable matched the Release build. The repository includes the Xcode project, build instructions, test code and the measurements linked below. The example artwork and lyrics come from Scarrlett’s built-in preview.

## Measurement files

[Lyric sources](Tests/Coverage-1.1.8.tsv) · [Centring](Tests/Follow-1.1.8.tsv) · [Playback](Tests/Playback-1.1.8.tsv) · [Idle recovery](Tests/Idle-1.1.8.tsv) · [Queue transitions](Tests/Endurance-1.1.8.tsv)

## Implementation references

The review covered [ytm-rs playback and lyrics](https://github.com/grapedjuice/ytm-rs/tree/main/src), [Better Lyrics](https://docs.betterlyrics.org/), [Unison](https://docs.betterlyrics.org/unison) and [LRCLIB](https://lrclib.net/docs.txt). Scarrlett uses its own Swift implementation. No private relay, shared key or running ytm-rs process is required.
