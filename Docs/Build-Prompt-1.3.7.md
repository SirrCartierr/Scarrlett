# Scarrlett 1.3.7 · Connections and adaptive accents

Implement the next Scarrlett macOS build, targeting 1.3.7 build 35 after checking the current version. Use the five ytm-rs screenshots as a reference for control order and behavior. Keep Scarrlett’s native SwiftUI layout, Liquid Glass surfaces, flower icon, waveform wordmark and ambient background. Make every connection opt-in. The app should feel coordinated from the moment a new cover appears.

## 1. Integrate Connections into Settings

Read AGENTS.md and inspect the existing settings, playback, artwork and account code before editing. Extend SettingsPage and SettingItem in Sources/AccountPanel.swift. Place **Connections** directly below Account in the Accounts group with a chain icon. Support Settings search, Command-comma, keyboard navigation, Escape, VoiceOver and English and Malay labels.

Keep the sidebar, Settings › Connections header, close control and player bar in place while the content scrolls. Use the existing glass card treatment, fine dividers, left-aligned labels and short descriptions. Align controls on the right. Let token and server fields span the card. Stack controls below labels at narrow widths. Preserve focus, scroll position and unsaved input when the song changes. Keep the page inside the main window with no separate draggable panel.

Arrange the following groups in order.

### Listening services and controls

**Last.fm** — “Save the songs you listen to on your Last.fm profile.”

- Show Connect. Open the official authorization flow in the browser, handle cancellation and verify the session before showing the account name and Disconnect.
- Send Now Playing at playback start. Submit eligible listens according to the service’s current rules. Count time actually played. Exclude pauses, buffering and skipped intervals. A playback recovery must preserve the same listening session. A genuine repeat starts a new one.
- Queue eligible offline submissions by account, preserve original timestamps and avoid duplicates on retry. Stop submissions immediately on disconnect and clear pending sends for that connection.

**ListenBrainz** — “Send your listening history to ListenBrainz or a compatible server.”

- Provide Connect, a masked **User token** field, a **Get your token on listenbrainz.org** link and an optional **Server** field. Blank uses the official service.
- Validate the HTTPS API address and token before saving. Display the destination host before sending a token to a custom server. Require fresh authorization when the origin changes. Never forward credentials across origins.
- Show the verified identity, connection state, Retry and Disconnect as appropriate. Support current playback and completed listens with independent retry and deduplication.

**Stream Deck** — Off by default. Allow an authorized plugin on this Mac to control play/pause, previous, next, mute and volume. Route actions through Scarrlett’s existing controls and return current state. Supply a working plugin or verify compatibility with a documented one. Limit access to this computer, require pairing and close the control channel when disabled.

### Scarrlett on your phone

Adapt Aeri Link as **Scarrlett Link**, off by default. Explain that paired devices must be on the same local network.

- Offer a short-lived QR code or pairing code, require approval on the Mac and list trusted devices with connection state and Forget actions.
- Provide a working phone companion or compatible client. Show the active playback device and support control in both directions. Synchronize track, artwork, queue, play state and position. Transfer playback only after the destination confirms readiness. Keep one active audio output and one listening session.
- Use authenticated, encrypted local communication. Revoke access immediately when a device is forgotten. Stop discovery and close listeners when disabled. Keep Google cookies, credentials and private stream URLs on their originating device.
- Verify playback on each device with its own authorized player. Report remote control and playback transfer separately if either capability is unavailable. Avoid claiming Aeri compatibility without a successful interoperability test.

### Discord · optional module

Keep **Rich Presence** off until explicitly enabled. Show a short explanation of what will be shared. Check the current official integration capabilities before exposing controls. Keep the rest of Connections usable without Discord installed.

- **Show when paused** defaults off. Clear presence on pause unless enabled. When enabled, keep the card visible with no running timer. Recalculate progress on resume and seek.
- **Hide details** defaults off. When enabled, publish only a generic listening activity. Remove title, artist, album, artwork, badges, timestamps, URLs and buttons from both the outgoing activity and preview. Clear stale activity immediately.
- Clear presence on stop, sign-out, profile switch, disable and quit. Reconnect gracefully if Discord restarts.

#### Preview

Show Playing, Paused, Hidden or Disconnected and distinguish a local preview from confirmed publication. Place **Profile card** and **Member list** side by side, stacking on compact windows. Use the current song and permitted profile data. Use a neutral placeholder while idle. Never hardcode names, avatars or track details from the screenshots. Explain when a card is hidden and when buttons are visible only to other viewers. Build both previews from the same privacy-filtered data used for publishing.

#### Discord status

- **Status text** defaults to Line 1 · Song title. Allow supported alternatives for the member list.
- **App name** defaults to the registered Scarrlett name. Offer an override only if supported by the integration. Explain any platform limitation inline.

#### Discord card

| Control | Initial value | Behavior |
|---|---|---|
| Line 1 | Song title, link on | Bold primary text with an independent link switch |
| Line 2 | Artist, link off | Secondary text with its own link switch |
| Album art | On, link off | Optional artwork link opens the album, falling back to the song |
| Badge | None | Offer artist photo or Scarrlett flower icon when available |
| Line 3 | Album | Show with artwork and use for artwork hover text where supported |
| Time | On | Reflect actual playback progress and hide while paused |

Offer title, artist, album and appropriate empty choices for configurable lines. Resolve links to the corresponding public YouTube Music item. Omit unavailable links and disable dependent settings with a clear explanation.

#### Discord buttons

Default **Buttons** to on within enabled Rich Presence. Default **First button** to Song and **Second button** to None. Show up to two distinct valid actions, including “Listen on YouTube Music” for the current song. Offer Listen together only during a compatible active session. Never expose private pairing links.

## 2. Give Scarrlett a subtle red that follows each song

In Settings › Appearance, add **Accent** with **Follow artwork** as the default for users without an explicit preference, **Scarrlett Red** for a fixed accent and any existing custom options. Show a live swatch and a brief explanation. Preserve existing manual choices during migration.

Start with muted scarlet #C6534D for controls, warm red #F07B70 for small foreground details on dark glass and deep oxblood #522422 at low opacity for ambient depth. Tune these values against the rendered background. Avoid pink, neon red, bright orange and heavy full-window color washes. Keep the flower logo red.

In Follow artwork mode, let the artwork determine the active hue. Keep the glass mostly neutral and a faint scarlet undertone behind it. A navy cover should produce a soft steel-blue accent, a green cover muted jade, and a warm cover ember red. Missing, monochrome or unusable artwork should settle on Scarrlett Red. Covers sharing a palette can look alike.

1. Trace DecodedArt, Player.selectionID, p.accent, Palette.gold and the existing background renderer. Reuse the decoded cover and derive a single shared palette off the main thread. Downsample, ignore transparent pixels and extreme highlights or shadows, then select a representative color. Limit saturation and adjust brightness against the actual surface.
2. Cache by artwork identity. On each track change, associate work with the current selection and discard stale results. Hold the previous tint briefly while loading, then crossfade directly to the new palette over about 500 ms. Avoid a red flash between covers. Handle late artwork, rapid skips, repeated tracks and failed loads. Pause and seek should retain the current colors.
3. Update the ambient background, sidebar selection, active icons, toggles, links, focus rings, seek and volume fills, queue highlight, Now Playing, automatic lyric highlights, Settings and Mini Player together. Use separate foreground, fill and translucent tint values from the same palette. Preserve explicit lyric colors, neutral body text and semantic warning or error colors.
4. Aim for at least 4.5:1 contrast for normal text and 3:1 for essential controls against their rendered surroundings. Support Reduce Motion, Reduce Transparency and Increase Contrast. Use shape or labels alongside color for connection states. Avoid repeated artwork analysis on progress ticks.

## 3. Protect playback and account boundaries

Observe the existing player’s track, pause, seek, recovery and queue events. Keep network calls and palette computation away from audio processing. Preserve the 1.3.6 silent-playback fix, volume processing, all lyric sources, word timing, Google login, guest separation and library sync. Never restart playback to apply an accent or connection setting.

Store secrets in macOS Keychain scoped to profile, service and destination. Keep device trust local. Sync only appropriate appearance preferences through existing profile settings. Never sync credentials or automatically enable sharing on another Mac. On account changes, cancel pending work from the previous profile. Log only sanitized diagnostics.

## 4. Verify before calling the build complete

- Run the project’s documented build and test commands. Add deterministic tests for listening eligibility, retries, duplicate playback events, revoked access, privacy filtering, palette fallback and out-of-order artwork responses.
- Test a full user-started YouTube Music track past the previous 20–30 second cutoff through the next song. Check audible output, advancing playback, lyric timing, pause, seek, repeat, queue changes and recovery. Confirm no duplicate listens.
- Skip rapidly across contrasting covers while Connections is open and a field is focused. Confirm the last track wins everywhere, the page stays in place and the Mini Player matches. Repeat with grayscale art, no art, fixed red and accessibility settings.
- Check the main window at 750, 820, 930, 1096 and 1300 points wide at 520 points high, plus 1060 × 686 and the 490 × 98 Mini Player. Capture screenshots showing warm and cool covers, the fallback red and compact settings.
- Test each service with authorized test accounts or devices. Verify actual receipt, disconnect, invalid credentials, offline recovery and privacy behavior. Never post real listening history or presence without permission. Distinguish automated tests from live verification. Report missing credentials, hardware, companion software or unsupported API features precisely. Never substitute a decorative switch or simulated success for a working connection.
- Deliver the code changes, build result, screenshots, setup instructions, privacy documentation and a short verification table for each feature. Leave publication and installation for explicit approval.
