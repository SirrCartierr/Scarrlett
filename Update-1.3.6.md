# Scarrlett 1.3.6 · Build 34

- Scarrlett monitors decoded AAC before EQ and volume. If the audio drops out while playback advances, it tries another source or reconnects near the interruption. A retry may repeat a few seconds. Sustained intentional silence can also trigger a retry.
- The current song buffers further ahead. Queued songs stay within the smaller preload window.
- Playback uses the media duration to avoid cutting songs short based on estimates. When a decoder reports double the expected length, Scarrlett checks the catalogue and stream durations together to avoid a silent overrun.
- If recovery fails after playback has started, the current song stays selected. Press Play to retry. Some fallback streams have no EQ or level meter.

## Installation

For Apple silicon and macOS 26 or later. Back up your library, quit Scarrlett and replace the application with the extracted copy. Keep your previous ZIP and backup for rollback. The ZIP is ad hoc signed without Apple notarization. Gatekeeper may block first launch. Updates use GitHub notices with manual installation.
