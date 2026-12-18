# Lyrics Style · control checklist

The test fed the same paused multilingual chorus to Now Playing and the preview. Each row below shows how many distinct images the selected settings produced at the two sizes. A static image can demonstrate placement and colour, while timed motion requires playback. Values were injected through the style model. Each of the 113 variants passed rollback, save, decoding and fresh-process reload from isolated data. The evidence includes the raw style values and rendering counts.

| Control | Inputs | Distinct main / preview | What to check |
| --- | --- | --- | --- |
| Follow | Glide, Line, Manual | 2 / 2 | Glide and Line settle together. Manual leaves the position alone. |
| Place | Top, Centre, Lower | 3 / 3 | Anchor moves vertically. |
| Travel | 0.10, 0.75, 1.40 s | 1 / 1 | Changes duration in motion. Line uses 36% of Glide travel. |
| Easing | Spring, Soft, Precise | 1 / 1 | Changes approach to the same destination. |
| Bounce | 0, 0.20, 0.40 | 1 / 1 | Spring only. |
| Neighbour fade | 0, 0.50, 1 s | 1 / 1 | Affects transition time. |
| Resume | 1, 8, 15 s | 1 / 1 | Starts after momentum. Zero waits for click. Physical scroll timing was not measured. |
| Lift | 0, 1.5, 3 | 3 / 3 | Moves the singing fragment with both inks aligned. Right-to-left cursive runs retain their baseline. |
| Scale | 0, 0.06, 0.12 | 3 / 3 | Neighbour size changes without touching the typesetter. |
| Glow | 0, 0.5, 1 | 3 / 3 | Lit text halo decays near the phrase end. |
| Inactive blur | 0, 1.25, 2.5 | 2 / 2 | At this raster scale two settings produced the same image. |
| Highlight | Timed, Line, Quiet | 3 / 3 | Word cue sweep, whole line, restrained emphasis. |
| Instant | Off, On | 2 / 2 | Decorative motion, glow and blur suppressed. |
| Palette | Album, Fixed, Follow app | 3 / 3 | Album and appearance supply effective colour. Editing an automatic role pins the palette. |
| Active | #88FFFF and opacity 0.15, 0.58, 1 | 3 / 3 | Whole-line colour, tested in Line. |
| Sung | #FF3344 and same opacity range | 3 / 3 | Revealed words. |
| Upcoming | #DFDC20 and same range | 3 / 3 | Future lines and unlit words. |
| Past | #44EE51 and same range | 3 / 3 | Completed lines. |
| Secondary | #768FFF and same range | 3 / 3 | Pronunciation and translation. |
| Hex and picker | #fF648c, 7cd9FF and seven invalid inputs | Parser passed | Invalid entries retain previous colour. A swatch uses the selected effective colour. Picker drag and keyboard focus need hands-on review. |
| Dim | 0, 0.5, 1 | 3 / 3 | Entire Now Playing scene. |
| Gradient | Off, On | 2 / 2 | Across the complete scene. |
| Typeface | System, Rounded, Serif, Mono | 4 / 4 | Shape and wrapping. |
| Weight | Regular through Heavy | 5 / 5 | Distinct stroke weights in the fixture. Installed fonts can use a fallback. |
| Size | 0.65, 1.20, 1.75 | 3 / 3 | Text and wrap count. |
| Width | 0.60, 0.80, 1 | 3 / 3 | Wrap width. |
| Align | Natural, Left, Centre, Right | 3 / 3 | Natural and Left coincide for the sample. |
| Line spacing | 0, 9, 18 | 3 / 3 | Within wrapped rows. |
| Verse gap | 0.18, 0.64, 1.10 | 3 / 3 | Between groups. |
| Edge fade | 0, 0.16, 0.32 | 3 / 3 | Only text near the edges. |
| Show | Original, Pronunciation, Translation, Both | 4 / 4 | Displays available companion text. |
| Pronunciation and translation size | Each 0.40, 0.675, 0.95 | 3 / 3 each | Independent companion size. |
| Pronunciation and translation contrast | Each 0.20, 0.60, 1 | 3 / 3 each | Independent opacity. |
| Six presets | Scarrlett, Velvet, Pulse, Afterglow, Ink, Parallel | 6 / 6 | Every preset produced different images at both sizes. |

The simulated chorus includes Japanese, Malay and English. Separate tests cover Korean, Chinese, Thai, mixed Arabic with Latin and digits, combining accents and Indonesian text. Timed example has no real player connection. Plain lyrics scroll freely. Instant, reduced motion and power-saving modes retain settings while suppressing effects. No word timings are estimated.

The saved Midnight test uses Velvet, Fixed #FF648C, 1.05 seconds of travel, global Original and Japanese Pronunciation. Tests exercised duplicate, rename, delete, visual reset with language preservation, rejected names, partial recovery of a damaged v1 collection and Cancel followed by disappearance. Escape and outside clicks share those handlers. Real keyboard and mouse dismissal were not separately automated.

The final 100 simulated colour-opacity edits took 1.06 ms median, 1.44 ms p95 and 2.30 ms maximum through layout and transaction flush. This excludes display presentation latency.
