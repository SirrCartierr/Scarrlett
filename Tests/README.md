# Testing Scarrlett

Run these commands from the repository root on macOS 26 or later with Xcode 26 or later installed. [Read the 1.1.8 measurements](../Update-1.1.8.md) for the results and limitations of this build.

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
