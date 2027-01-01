# Testing Scarrlett

Run these commands from the repository root on macOS 26 or later with Xcode 26 or later installed. [Read the 1.1.8 measurements](../Update-1.1.8.md) for the earlier release.

## 1.4.1 · build 39

Run these on a Mac with an audio output available. Use separate runs for the audio checks.

```sh
bash Tests/run.sh
for test in Connections137 Lyrics131 Regression Library120 Sound135 FullPlayback Playback141; do
  bash Tests/ui.sh Sources "$test" "$test" -Onone || exit 1
done
bash Tests/ui.sh Sources Signal141 signal141 -Onone -D CHECK141
```

Playback141 feeds two extended copies of the built-in preview with delayed reads through the range loader. It checks post-seek line timing, output after 30 seconds and automatic advance. FullPlayback separately injects a silent tail. Signal141 uses a test-only pre-mute tap to compare render timestamps at two local file boundaries with crossfade disabled. The signal test measures the renderer, not speaker latency. None of these tests verifies a live singer or a third-party stream.

## 1.3.1 · build 26

Run `bash Tests/ui.sh Sources Lyrics131 Lyrics131 -Onone -D OFFLINE` for both local cache versions, 18 variant switches, timing trims, priority, a simulated remote style update and persistence. The Regression, Library120, integrated Scenes and Tests/run.sh harnesses passed alongside the new fixtures. The 750 and 1060 pt Lyrics renders show the playback bar. The matched five-width player renders and mini layout were captured. All four lyric boundary checks reported zero differences in 4,884 samples each.

Local tests use synthetic text and injected responses. They do not verify live catalog coverage, a real second Mac, downloaded translation models, physical high-refresh displays, VoiceOver or an in-place upgrade. The release ZIP was extracted and verified with strict ad hoc signature checks.

## 1.3.0 · build 25

Run the existing Library120 harness with -D OFFLINE, then run bash Tests/ui.sh Sources Scenes Scenes130 -D OFFLINE -D PREVIEW5 -D INTEGRATED. The second command renders the player and embedded settings against a synthetic track. It checks playback progress, skipping and returning to the player. The test mutes the preview through the player only.

On the release Mac the Swift build, Release package, bash Tests/run.sh, Library120, Scenes and bash Tests/cloud.sh provider passed. The window harness counted titled windows across 20 opens. The four lyric boundary checks each measured zero changes in 4,884 samples. The Scenes compile-and-run command took 52.7 s with peak resident memory of 1,454,538,752 bytes including compilation. This does not measure the app’s idle memory. Initial release testing confirmed an interactive Google sign-in and sync on one Mac. No personal account data was used in screenshots.

The arm64 ZIP passed strict ad hoc signature verification. No notarization or signed automatic update feed. VoiceOver, multi-Space window interaction, full keyboard traversal, physical two-Mac recovery and replacing an installed app remain unverified. The command-line render harness has no translation bundle and cannot validate the full Malay layout. See the [settings coverage report](../Docs/Settings-1.3.0.md).

## 1.2.0 preview 5 · build 22

The debug and release targets compiled. The extracted arm64 ZIP passed strict ad hoc signature verification and contains the preview 5 flag, macOS 26 minimum, icons and English and Malay strings. The standard playback and lyrics suite passed. The Library120 harness covers profile serialization, image checks, settings routing, update eligibility, isolation and muted local crossfade and gapless handoffs. The profile RPC passed a rolled-back two-owner write, conflict and isolation check. Google provider availability was confirmed. Interactive Google login, live account switching, two-Mac recovery, login at startup and an in-place upgrade remain unverified.

Use the scene harness with `-DOFFLINE -DPREVIEW5` for the five player widths. Build 22 kept the mini player unchanged and the four lyric boundary checks showed no unexpected changes. The avatar intentionally changes the wide header. A muted offline debug run of Profile with `-DOFFLINE` recorded 20 tab switches and 480 updates with no playback stops. UI work took 23.4 ms at p95 and up to 88.8 ms. This run measured local preview playback on one Mac and does not establish streaming or release-build performance.

## 1.2.0 preview checks

Use isolated test profiles and synthetic music metadata. Never use a listener’s library for an upgrade test.

- `bash Tests/ui.sh Sources Library120 Library120` checks legacy likes migration, distinct video IDs with identical metadata, repeated entries, ordering, backup exclusions, SQLite relaunch, pending writes, in-flight edits, conflict choices and update eligibility. It checks Library navigation and renders all five sections, the compact section menu, a long playlist, empty states, and the account, new playlist and update sheets without opening Keychain.
- `bash Tests/ui.sh Sources Scenes Screens -D OFFLINE` captures preview, compact window, mini player, dark and bright covers, high contrast and editor views. Run both this harness and the motion-frozen main.swift harness against the previous and candidate Sources directories.
- `Tests/SyncIsolation.sql` runs inside a rollback-only test transaction. Verify that guest access and direct table access are denied, retries stay idempotent, stale revisions conflict and the two test identities see independent records.
- `bash Scripts/release.sh --check` checks the native updater build and exercises the release signer. For a release, also perform the signed upgrade test in [Releasing](../Docs/Releasing.md).

Build 18 passed the local library, rendering, regression and queue checks. The five transport widths and twelve scene captures matched the same frozen 1.1.8 fixtures at the pixel level. The four lyric boundary probes had zero unexpected changes. The new icon and menu actions are intentional differences. On the dedicated database the isolation test and the 251-record paging and replay check passed. A Swift-encoded nine-record library went through the real sync RPC inside a rolled-back transaction and restored into a clean profile. The Swift client also confirmed Google availability. The initial authorization redirect went to Google with the registered callback and only email and profile scopes. The release archive was extracted and verified with codesign. The optional updater compiled and linked. Follow-up Google sign-in results are below. Recovery between two physical Macs, signed installation, notarisation and upgrade from an installed previous version still need live verification.

### Repeating the database round trip

1. Run `bash Tests/cloud.sh provider` to check Google availability without signing in. Run `bash Tests/cloud.sh request > .build/request.json` to generate the nine synthetic records. Use only this fixture for the SQL step.
2. In a test database use the same rollback-only transaction and temporary authenticated user pattern as [SyncIsolation.sql](SyncIsolation.sql). Pass the fixture’s `since` and `edits` to `public.scarrlett_sync_v1`. With the same test identity, pull from cursor zero with an empty edit array. Capture just the returned object containing changes and conflicts in `.build/restore.json`. Roll back the transaction.
3. Run `bash Tests/cloud.sh restore < .build/restore.json`. It must recover the playlist and both copies of the same recording in order, a like, a dislike, the saved style, offset and autoplay setting. Use [SyncPaging.sql](SyncPaging.sql) for the separate pagination test.

### Build 19 sign-in fix

The first preview assumed the browser reply ran on the UI thread. A real Safari reply arrived on a background queue, and the app exited before exchanging the authorization code. Build 19 forwards the result to the main actor, checks the active attempt and completes the login once. The Library120 regression test delivers the reply from a separate queue and asserts main-actor handling. Safari returned to preview 2 without a crash. The app still rejected a sign-in reply before exchanging the code.

### Build 20 Google sign-in and first sync

The callback parser now checks the exact destination and accepts a single query code with auxiliary fields or an empty browser fragment. Its fixtures reject duplicate codes, credential fragments, errors, an unexpected route and embedded user information. The verifier remains bound to the original login attempt. The app displays a specific failure stage without logging credentials.

On 22 December 2026 a tester completed Google consent from the running Mac app. The account sheet displayed the signed-in state. Supabase recorded a successful token exchange and a successful initial call to the library sync function, both HTTP 200. The background callback test, library fixtures, regression tests and restore of the earlier database fixture passed. This verifies login and first sync on one Mac. Keep the separate two-Mac acceptance test open.

### Build 21 Library and preview reminders

On 27 December 2026, the build 20 → 21 relaunch on one Mac kept the Google session and synced library. The five sections opened in the running app. New Playlist opened and was cancelled without adding data. The live GitHub check completed. Automated fixtures covered the Playlists shortcut, tab and Now Playing returns, playlist back navigation, saved collection types, restoration from the earlier nine-record database response, update channel separation, numeric preview ordering, missing ZIPs and drafts.

Across the five 520-point-high playback windows and twelve offline scenes, all pixel changes from build 20 were confined to the header, where the shorter Library label and books icon changed spacing. Both editor views, the mini player and four lyric backgrounds matched entirely. Four lyric boundary probes each reported zero changed samples out of 4,884. The compact Library was also rendered at 388 points, the space left beside the queue at minimum width. The optional Sparkle build linked. A signed in-place install, two physical Macs and a future live preview notification still need verification.

## Playback and lyric tests

Run `bash Tests/run.sh` for rendering at five window widths, lyric parsing and timing, local playback, artwork, navigation and queue checks. Run `bash Tests/live.sh` for an online test with muted playback. It requests public catalog data, audio and lyrics from the enabled online sources. It uses a temporary cover directory and a separate likes store. It seeks near the end of recordings to check automatic transitions, Repeat One and stopping with Autoplay off.

Run `bash Tests/check.sh` to exercise style storage, script shaping, queue changes, simulated failures and cancellation. For an optional live audit, run `bash Tests/check.sh Sample` then `bash Tests/check.sh Audit`. The Sample command collects public search results. Review them before running Transition or Continuous, which use the second, thirteenth and twenty-eighth results in the sample and require at least 28 entries. The online tests contact the same services as the player.

Run `bash Tests/profile.sh Sources local window` to build the muted window benchmark. Open the generated Profile-local app inside .build/perf. The results are written alongside it. Timings depend on the test Mac and the available catalogue.

## Lyric positioning and live diagnostics

Run `bash Tests/follow.sh` and open `.build/follow/FollowProof/FollowProof.app`. Press Run. The test uses muted on-device audio and an isolated settings domain. It measures rendered lyric positions in scroll-view coordinates, independently of the scroll destination. It records the signed distance in points below or above centre in `positions.tsv` beside the test app. Positive values are below centre. In Manual, the test expects the line to move out of view until following resumes.

The test plays 32 lines in each automatic mode, then repeats them with a controlled clock at the opposite panel sizes. It checks seeks, resizes, word-timed rows in oversized verses, translations and changes between local tracks. For pointer checks, scroll the lyrics and try Seek or click a lyric during the pause. Press Sample after settling. Press Delay to enable click-only recovery and Click to restore the four-second delay. Use Quit to close the test.

## Checking the style editor

Run `bash Tests/profile.sh Sources LyricsUI window LyricsWindow` and open `.build/perf/Profile-LyricsUI.app`. Its preview starts muted and the style store is isolated. Test with pointer clicks, since accessibility activation can bypass an oversized hit area.

1. Choose Lines and open Lyrics Style. Click a preset, switch to the timed example and open Customise. Check each tab and drag Travel time in Flow. Scroll to the bottom of the list.
2. In Colour, save a swatch, enter an invalid hex value and revert it. Check that the last valid colour stays put. Resize between Small and Default with the panel open.
3. Test the name menu, Escape twice, Cancel and Done. Reopen after each. Click outside over Play or a lyric and confirm the original style, position and play state.
4. Test the expanded player, plain lyrics and No song through Appearance and lyrics. Check that the example remains available without audio.

## Rendering and playback checks

Run the following from the project folder with Xcode installed.

- `bash Tests/ui.sh Sources StyleProof StyleProof` followed by `.build/v1/StyleProof reload` checks the renderer and saved styles.
- `bash Tests/ui.sh Sources Scenes Screens` produces the static screenshots. `bash Tests/ui.sh Sources Waves Waves` exports one native wave cycle to the parent folder.
- `bash Tests/profile.sh Sources Motion window Motion` builds an isolated window check under .build/perf. Launch Profile-Motion.app to compare motion on and off.
- `bash Tests/native.sh Sources Handoffs Boundaries` builds a muted player test at .build/v1/Boundaries.app. To explicitly enable a quiet 400 Hz test signal, append `-D TONE` when building and click Play soft test tone after opening the test. This check generates original linear PCM in M4A containers. Output recording is separate.
- `bash Tests/native.sh Sources Early EarlyCheck` builds the muted early-skip test using the catalog sample described above. `bash Tests/native.sh Sources Live LiveCheck` builds the live test. Both require internet access.

## Additional 1.1.8 checks

Each command builds a separate test application. Open it from .build/v1 to begin and read its adjacent .log file once it finishes. Benchmarks are muted by default.

```sh
bash Tests/native.sh Sources Lifecycle118 IdleCheck -D UPDATED
bash Tests/native.sh Sources Handoffs QueueCheck -D ENDURANCE
```

The following **online** checks use the same network services and local matching as the app. The sample includes only public catalogue metadata. It can be replaced with fresh results using Sample. For comparable skips, keep the supplied order.

```sh
mkdir -p .build
cp Tests/Sample-1.1.8.json .build/catalog-sample.json
bash Tests/native.sh Sources Coverage118 CoverageCheck
bash Tests/native.sh Sources Skip118 SkipCheck -D REAL_IDLE
bash Tests/profile.sh Sources LiveLyrics window PlayerWindow118
```

Open Profile-LiveLyrics.app inside .build/perf for the muted Now Playing check. It starts on the Part 2 recording. The controls below the player switch between two releases and the shorter original, seek, resize and exit. The test keeps its saved matches and lyric cache in a test folder under the temporary directory. Successful results depend on local cache availability and current upstream responses.

### 1.3.2 lyric checks

Run `bash Tests/ui.sh Sources Direct132 Direct132 -Onone` for offline decoding, priority and retiming checks. Prefix with `SCARRLETT_LIVE_132=1` to request public-domain carol text using a temporary depot. Inspect each provider status and timing count separately. A passing live process requires at least one valid result and does not certify every service.

### 1.3.3 isolated live checks

Run `SCARRLETT_LIVE_133=1 bash Tests/ui.sh Sources Providers133 Providers133 -Onone`. Each run selects only the expected provider with a temporary depot. The test checks timing, attribution and approximate status for exact and alternate queries. Network access is required. No audio is requested or lyric text printed.

### Sound and streaming in 1.3.5

Run `bash Tests/ui.sh Sources Sound135 Sound135 -Onone -D OFFLINE` to verify saved volume, mute, frequency response, bypass, normalization and overdrive protection. Run `bash Tests/ui.sh Sources StreamLyrics StreamLyrics -Onone -D OFFLINE` to send original AAC through the streaming resource loader and verify that the audio tap receives frames, responds to a live boost and retains lyric timing across seeks. Use Settings → Sound → Stream levels to compare live YouTube Music input with processed output.

### Playback recovery in 1.3.6

Run `bash Tests/ui.sh Sources FullPlayback FullPlayback -Onone -D OFFLINE`. The test streams original AAC through the queue and simulates silence after 20 seconds. It checks that a replacement with an underestimated duration plays through the final seconds and that the next item ends despite a doubled decoder timeline.

## 1.4.2 · build 41

Run Medium142 with the same command as Library120. Playback141 now checks decoded frames and clock progress independently from 25 to 36 seconds. For Continuous142, generate a segmented local tone with FFmpeg and serve it on loopback. Run the commands below from the repository root. Stop the temporary server after the test.

```sh
mkdir -p .build/tone142
ffmpeg -f lavfi -i 'sine=frequency=440:duration=42' -c:a aac -b:a 128k -hls_time 4 -hls_list_size 0 -f hls .build/tone142/media.m3u8
python3 -m http.server 49426 --bind 127.0.0.1 --directory .build/tone142
```

In a second terminal, run `bash Tests/ui.sh Sources Continuous142 continuous142 -Onone`. This verifies routing and progress through a handoff. It does not measure loudspeaker output.

### Search and artwork browsing (1.4.3)

Run `bash Tests/ui.sh Sources Search143 search143` on a Mac. The test checks title and artist ranking, credited collaborators, navigation, selection bounds and queue isolation. It renders the compact and full search states. The optional `.build/v1/search143 --live` checks catalogue metadata only and depends on the provider's current results. Use `bash Tests/ui.sh Sources Layout143 layout143` against each source tree for identical player, settings and mini player frames. Copy the first set of PNGs before running the second.

For an optimized fixture comparison, extract the previous Sources directory and run `bash Tests/footprint143.sh control143 .build/base143` and `bash Tests/footprint143.sh candidate143 Sources` from the repository root. Use fresh output names. The script instruments disposable copies of the source to replace network artwork and results with generated pixels and 1,000 synthetic records. It runs three staggered processes per build. Each instance plays a muted preview and samples its own physical footprint in MiB at launch, at two minutes, during ten browsing cycles, and one minute after returning Home. Peak means the largest sample. This is a controlled comparison, not a prediction of total system memory or real streaming usage.
