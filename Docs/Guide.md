# Using Scarrlett

[Scarrlett releases](https://github.com/SirrCartierr/Scarrlett/releases) · [Back to the README](../README.md)

## Profile & Settings

Choose **More → Profile & Settings** to see your library counts. Select a count to open that Library tab. **Edit Profile** saves your display name and a resized image. Guest edits stay on this Mac. Saving while signed in syncs both fields to your account. A previous local profile is uploaded only when you save it. Guest and signed-in profiles have separate settings. Clear the name or remove the photo and save to restore the defaults.

Press **⌘,** to open General. Press **/** on the Settings page to search, then use the arrow keys and Return to jump to a result. On narrow windows click the Settings back button to see all categories. Use ⌘W to dismiss Settings. The player controls stay available below the page. **Account & Sync** manages sign-in, guest saves and sync conflicts. **Privacy & Data** controls history and resume sync and includes library export.

**General** selects the opening tab, launch at login and interface language. English and a partial Bahasa Melayu translation are available. **Appearance** saves named combinations of style, brightness, motion and accent. Under **Mini Player**, adjust the width and whether the window floats.

**Downloads** copies files you select to your chosen folder and never overwrites existing files. Choose an item to play or reveal it in Finder to manage it. **Advanced** shows app and library diagnostics and can clear cached lyric lookups. Imported lyrics remain intact.

**Playback** controls recommendation autoplay and gapless preparation. Local crossfade takes priority over gapless mode. The streaming quality preference applies to the next stream and depends on available AAC formats.

### Sound

Open **Settings → Sound**. The playback volume, including mute, is saved on this Mac for the current profile. System volume is independent.

- **Stream levels** shows the incoming YouTube Music AAC signal and the same signal after processing. The numbers are short-term RMS in dBFS before the player volume slider. A less negative number means a higher signal level. The meter is local and saves no audio.
- **Normalize streaming audio** gradually adjusts loudness toward −18 dBFS RMS using a rolling average. Silence is excluded. The available correction ranges from approximately −9 to +6 dB. This is an estimate, not a LUFS measurement.
- **Stream volume boost** adds 0–6 dB. Start with the volume low. Strong peaks are softened, so the measured increase can be smaller than the selected gain.
- **Equalizer** controls bass, midrange and treble for local files and supported streams. Bypass leaves normalization and boost independent. Local normalization uses samples from the file.
- Effects work with mono or stereo AAC on the range-based player. When continuous playback uses HLS, ordinary volume still works and the stream meter indicates unavailable processing.

For a comparison, bypass EQ and turn off streaming normalization and boost. The two readings should match. Turn on one control at a time and compare the two readings during the same passage. This compares the stream within Scarrlett. Other players can apply their own volume or loudness adjustments.

Listening time counts active local and stream playback on this Mac from preview 5 onward. The built-in preview is excluded. The favourite artist ranking counts liked songs per artist.

## First listen

1. Select a Quick Pick on Home. Listen Again, Made for You and Similar Artists appear as listening history and related music become available.
2. Open Explore for music charts, new releases, genres and moods. Select a cover for details or use its hover button to play. Scarrlett uses the Malaysian catalog and offers Malaysian and global charts.
3. Press ⌘K from any tab. Play a suggestion directly or press Return to browse songs, artists, albums and playlists. Press Escape to dismiss suggestions. Clear previous searches individually or all at once from the empty field.
4. Click the artwork, title or credits in the playback bar to open Now Playing. Use Artwork or Lyrics to switch views. Scarrlett remembers the view. Press Escape or click the down arrow to return. The microphone and ⌘L also open lyrics.
5. Use the heart to save a recording with its cover in Liked Songs. Older likes from other services open a search for a matching recording. The sliders menu contains artwork, lyrics, timing and appearance preferences. Press ⇧⌘M for the mini player.

## Your library in 1.2.0 preview 4

Select **Library** in the top bar. On a narrow window it’s the books icon. The first section is **Liked Songs**. Click a song to play it, the list-plus button to add a streaming song to a playlist, or the heart to confirm removal of a like. The search field beside Library filters the current section. The top search bar still searches the online catalogue.

Switch sections with the buttons below the heading. When the queue leaves less space, use the section menu. **Albums**, **Artists** and **Saved Playlists** hold bookmarks. **Playlists** holds your own lists. The app keeps your place while you visit another tab or Now Playing.

Choose **New Playlist** in Library or **Add to Playlist** on a song. Pick an existing list or enter a new name. Choosing a song in a playlist plays it and queues the remaining songs. A track can appear more than once. Drag a handle onto a song to reorder or use Move Up and Move Down. Clear the filter before moving songs. The song menu also lets you set a cover. Use Select to copy several entries to another list or remove them. Use **Back** to return from a playlist. **More → Playlists** is a shortcut to the list. **Undo** restores the last playlist, entry selection or bookmark you removed during this session.

Choose **Save to Library** from a collection menu to bookmark albums, artists or public playlists. A bookmark opens the current online collection. A personal playlist holds the recordings you added.

### Transfer without an account

1. In **Library**, open the three-dot menu beside New Playlist and choose **Export Library**. Keep the JSON file somewhere private.
2. On your other Mac, open the same menu and choose **Import Backup**. Check the count and confirm Merge. Previously removed items stay removed.
3. Compare your likes and playlist order before deleting any copies. CSV export is for reading individual playlists. Use JSON for restoration. Neither format contains audio.

### Optional sign-in

The Google project is in testing. With test access, open **Profile & Settings → Account & Sync → Continue with Google**. This identifies your Scarrlett library. Google’s own playlists and likes are separate. Choose **Merge my saves** to copy your guest saves, or **Keep separate** to use the account library alone. You can return to **Review guest saves** later. The guest copy stays on this Mac and is visible to anyone using this macOS profile.

Use **Sync Now** and check the last successful sync. If you see edits waiting, keep the app open online. When both Macs edit the same item, choose which copy to keep. To continue on another Mac, sign in with the same Google account and wait for sync. Turn on the optional history and resume switches on each Mac where you want those features. Resuming a saved queue loads it paused.

Sign out after the library has synced. Signing out removes this account’s local cache, returns to the guest library and leaves the cloud copy available. Local files and imported lyrics need to be transferred separately. See [Privacy](Privacy.md) for details.

### Getting updates

Install preview 5 manually if you’re on 1.1.8 or previews 1–3. Version 1.1.8 has no checker and the earlier previews only look for stable releases.

Scarrlett 1.3.0 checks GitHub daily for stable releases. Use **More → Updates** to manage checks or **Scarrlett → Check for Updates…** at any time. A gold dot on More points to the release. Download the ZIP and install it manually, or choose **Remind Me Tomorrow**. Notices appear after publication and the next successful check while the app is open.

## Queue and playback

Open a song’s menu to choose Play Next or Add to Queue. Use ⌘U for the queue. Drag a handle onto another row to reorder, use the minus button to remove, or select a queued song to play it immediately. Manual additions stay ahead of the remaining collection in arrival order. Play Next takes precedence. Dragging a row makes the edited order the new baseline. With lyrics open, narrowing the window closes the side panel. Press ⌘U again to open a compact overlay. Hold a filled heart for 0.8 seconds or click and confirm to remove a like. Bright backgrounds automatically dim without changing your lyric colors.

Starting an album or playlist replaces Up Next with the remaining tracks in that collection.

Shuffle changes the remaining order. Turn it off to restore the original order of tracks still waiting. Repeat cycles through All, One and Off. Repeat takes priority over similar songs. Autoplay starts enabled for streaming, remembers its setting and fills the queue with similar music after manual selections. Switch it off to stop after the current queue finishes with Repeat off.

Search history stays on this Mac. Listening history stays local unless you enable account history sync. Scarrlett sends search terms, artist, collection and recording IDs to YouTube Music for results and related music. Personalisation uses local history and public recommendations. No Google sign-in is required.

Scarrlett accesses public tracks without signing in and uses AVQueuePlayer to play audio from Google. This unofficial integration depends on YouTube's web service and can break if it changes. Some recordings require an account or are unavailable in your region. Search for another version if needed.

## Lyrics Style

Timed lyrics follow the current line with **Glide + Centre** by default. If your saved style uses Manual, press **Resume following** to switch to Glide. This keeps your chosen placement. To reset both options, open **Lyrics Style → Customise → Flow** and choose **Use Glide + Centre** while in Manual, then press Done.

Lyrics Style opens in a centred glass panel above the playback bar. The preview background no longer blocks clicks when a song has album artwork. On shorter windows, scroll the options below the tabs while the preview and actions stay visible.

The launch background moves before playback starts. Open the sliders menu and turn on **Animate waves and album colours** to see it. Reduce Motion, low power and serious thermal pressure pause decorative animation. A still, full-window red scene remains available offline. The lyric view has no panel. Background dim and Subtle gradient affect the full Now Playing backdrop.

Scarrlett prepares the next recording as soon as the current buffer is stable. This can use extra bandwidth for one queued song. Opening bytes are held in memory and discarded when the target changes. Click Pause during a slow connection to keep the item paused when it becomes ready.

Choose **Timed example** in Lyrics Style to see genuine cue boundaries in a separate example. Editing an automatic colour switches that palette to Fixed. The previous and following lines have separate colours. Use the style menu to save a named copy. The editor preserves language settings when a visual preset is reset.

Open Now Playing and choose Lyrics Style, or open the sliders menu and choose Lyrics Style. Select Scarrlett, Velvet, Pulse, Afterglow, Ink, Parallel or Garnet. Garnet pairs soft rose word highlights with rounded type and a gentle glide. Customise opens Flow, Colour, Type and Languages. Use the name menu under the preview for Save As, Rename, Duplicate and Delete. Only **Done** saves changes on this Mac, including named styles and swatches. **Cancel**, **Escape** or a click outside the panel restores the opening settings. When naming a style, Escape first cancels the name. Press it again to leave the editor. Outside clicks are consumed without seeking or starting playback.

Glide eases into the next line. Line moves more quickly. Manual keeps your scroll position until you choose to jump or resume following. In either automatic mode, scroll to read ahead. Following resumes four seconds after scrolling settles, or after the delay you choose in Flow. **Resume only when I click** keeps the pause until you return using **Back to current line**, click a timed lyric or seek. Changing tracks starts a fresh view.

A lyric and its translation share the centre when both fit. If a translation makes the group too tall, the original takes priority. For an original longer than the panel, word timing lets the view follow the sung row. Without word timing, the first part stays visible and you can scroll to read the rest. Recording timing stays separate in the sliders menu, in steps of 0.1 seconds.

Timed highlights follow supplied word or syllable boundaries. Lines without those cues use line emphasis. Untimed lyrics scroll manually. The Languages panel can override the default companion text for each language. Pronunciation may be automatic and can be wrong, especially for names, short verses and mixed languages.

## Lyrics settings

Open **Settings → Lyrics**. Presets, named styles, text size, font and weight share the editor’s saved style. Reset Typography keeps your colour and alignment choices. Quick line changes shorten automatic follow transitions. Display refresh mode requests the system animation cadence for timed highlights. The system can reduce it under load.

**Romanized lyrics only** keeps the original where a reading is missing. Timed readings use their own cues when supplied. Use language overrides for exceptions. The fallback target applies when the source and target language are the same. Translation size scales both secondary lines relative to the saved style. For missing translations, optionally enable local translation and install supported language pairs in macOS Language & Region. Retry after downloading. The original stays available if a language is unsupported.

**Timing** uses tenths of a second. A +0.3 s global shift with a −0.1 s line trim delays line-synced text by 0.2 s. A +0.2 s advance for the current recording then cancels that delay. Word timing uses the other trim. Global changes never rewrite imported lyrics.

## Finding lyrics

Use **Lyrics sources** to rank the 18 timing and provider variants. The arrows set winner priority. Enabled providers may run concurrently to reduce waiting. Disabling the last variant for a provider removes it from new automatic requests. NetEase starts off. Ranking syncs with lyric styles. Online access remains a device preference.

Imports take priority, followed by matches you have saved. In the sliders menu, **Online lyric lookup** controls online lookup. The existing online and Unison preferences are preserved.

- YouTube Music receives the video ID. [LRCLIB](https://lrclib.net/) receives song metadata. **Find lyrics** also sends the search terms you enter to LRCLIB.
- [Unison](https://unison.betterlyrics.org/) receives the video ID and can also search by song, artist and duration or album. For metadata matches missing a duration, Scarrlett searches Unison by the returned video ID and checks the title, artist and runtime before accepting approximate timing. The source and submitter links appear when available.
- [Better Lyrics](https://docs.betterlyrics.org/) receives title, artist, album and duration for a public cached TTML lookup. Better Lyrics and its QQ Music gateway can retry with a cleaned title, lead artist and duration without the album. Uncached material may require authorization. Other enabled providers can still respond. No bundled API keys are needed.
- Online lookups include up to two upcoming tracks while music plays. Turning off online lookup stops new online lyric requests. It does not disable audio streaming.
- **BiniLyrics** uses title, artist and duration at lrc.red, followed by the matching ISRC. **KuGou** and **NetEase** use title and performer followed by provider IDs. **QQ Music** uses the Better Lyrics gateway with title, performer, album and duration. If the gateway restricts access, other enabled providers can still supply lyrics.
- **Timed from the original** searches LRCLIB for the original recording of a sped-up or slowed version and scales timestamps to fit. These timings are approximate. Scarrlett no longer reads ytm-rs files.

The first usable result appears while other enabled sources finish. Higher-priority enabled matches can replace it. Exact matches take precedence over approximate recordings. **Source** and **Find lyrics** save your chosen lyrics for that video ID in `~/Library/Application Support/Scarrlett/Matches`. **Use automatic** clears the choice. You can also refresh automatic results. Alternate recordings are marked as approximate. Use the timing stepper for small adjustments.

Automatic matches are reused in memory for up to 30 minutes. Eligible LRCLIB, Better Lyrics and Unison results can be cached on disk for up to 24 hours, with earlier revalidation. Empty matches are kept in memory briefly. Temporary failures are retried. Lyrics, translations and timing quality vary by recording.

## Lyric files

Press ⌘O to open local audio or an M3U/M3U8 playlist. Place a matching UTF-8 file beside the song, such as `Song.lrc` next to `Song.mp3`. For a streaming track, open **Appearance and lyrics → Import LRC or TTML**.

Standard LRC timestamps enable line following. Enhanced tags enable word highlighting. A second line at the same timestamp can carry a translation. Romanisation uses the system transliterator. The app does not generate translations.

```text
[00:02.00]<00:02.00>After <00:03.00>rain
[00:02.00]Selepas hujan
```

Imported lyrics are copied into `~/Library/Application Support/Scarrlett/Lyrics` using the video ID for streaming and a metadata hash for local files. Previous metadata-based imports remain readable. They take precedence over automatic matches. Import again to replace the saved copy. Guest preferences and timing offsets remain on this Mac. Accounts can sync saved styles and recording-specific offsets.

## Scarrlett 1.4.2

Use Settings → Playback to enable Smart shuffle for streaming queues. Suggestions appear after groups of three when matches are available. Drag a suggestion to keep it. Switch the option off to remove the remaining suggestions. Playback also contains chart region, hidden recommendations, skip on dislike and the local waveform switch.

Use the eye icon on a Home shelf to hide it. Restore individual shelves from Home. The song menu can hide an artist or song from recommendations without removing library entries.

In Mini Player, enable automatic switching to see a compact panel while another app has focus. Returning closes the automatic panel. Paired lyrics show both texts when available. Hover for longer lines.

The default lyrics follow the cover. Select a saved style in the lyric editor to recover a prior design. For a fixed accent use Appearance. If playback breaks up, Settings → Sound shows input, output and buffered time. ListenBrainz can temporarily hold listens on this Mac. Switch offline queuing off to resume submissions.

Continuous playback prefers HLS when offered. Regular volume remains available. To use streaming EQ, normalization and boost, turn on **Prefer streaming effects over continuous playback** in Sound before starting the next track. This uses the range-based source when possible and may bring back the interruption on affected songs.
