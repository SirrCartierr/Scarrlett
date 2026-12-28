# Scarrlett 1.3.3 · Build 28

Better Lyrics and QQ Music can now match tracks when an album label differs or the title includes a video suffix. Unison can verify an alternate recording even if its detail response omits the runtime. Alternate timings remain marked approximate. Existing lyric preferences and saved choices stay in place.

## Live checks

Scarrlett tested each service alone in a fresh temporary lyric directory using the traditional carol O Holy Night. Better Lyrics and QQ Music used the Mariah Carey recording. Unison used the Tinashe recording.

| Source | Lines | Timing cues |
| --- | ---: | ---: |
| Better Lyrics | 31 | 153 |
| QQ Music via Better Lyrics | 32 | 198 |
| Unison | 12 | 108 |

The first two also passed with an added Official Audio suffix. Unison passed by video ID and by metadata. These checks verified retrieval and parsing without audio playback. No ytm-rs files or private extension keys were used. The [Better Lyrics gateway](https://github.com/better-lyrics/api#rate-limiting-and-access) can still restrict uncached requests. [Unison](https://github.com/better-lyrics/unison) depends on community coverage.

## Installation

For Apple silicon and macOS 26 or later. Back up your library, quit Scarrlett and replace the application with the extracted copy. Keep your previous ZIP and backup for rollback. The ZIP is ad hoc signed without Apple notarization. Gatekeeper may block first launch. Updates use GitHub notices with manual installation.
