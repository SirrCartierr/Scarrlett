# Scarrlett 1.3.4 · Build 30

In Timed mode, the current word or syllable brightens as soon as its cue begins. The highlight then moves at a steady rate across the text. The active line no longer fades in over the first word. Line-only lyrics and saved timing adjustments are unchanged.

The fix addresses visual delay. Timing accuracy still depends on the recording and the timestamps supplied by the source.

## Verification

The rendering test checks brightness before, at and after a cue and after a backward seek. The streaming test sends Scarrlett’s original piano preview through the AAC streaming player with simulated network delay and checks pause, forward seek, backward seek and resume. It does not measure singer alignment on commercial recordings.

## Installation

For Apple silicon and macOS 26 or later. Back up your library, quit Scarrlett and replace the application with the extracted copy. Keep your previous ZIP and backup for rollback. The ZIP is ad hoc signed without Apple notarization. Gatekeeper may block first launch. Updates use GitHub notices with manual installation.
