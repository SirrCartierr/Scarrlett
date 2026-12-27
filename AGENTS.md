# Scarrlett design and release guidelines

Keep the visual identity and interaction patterns of Scarrlett 1.1.8 (build 17) in every future feature, fix and release. Use the tagged source and `Docs/now-playing.jpg` as the reference. Preserve the user's chosen settings. Change the design direction only at the owner's explicit request.

## Fit additions into the existing player

- Build with the existing SwiftUI components. Use `Deck`, `crystal()`, native glass, rounded system type, SF Symbols, compact spacing and short labels. Reuse the materials, type sizes, button shapes and transitions from the closest existing control. Keep white primary text, quieter secondary text and restrained rose accents.
- Preserve `Aura`, the animated dark red and black startup waves and ambient album colours. Respect motion, accessibility and power settings. Keep the playback area visually continuous. Avoid new opaque panels, competing gradients, advertising banners, permanent sidebars and duplicated navigation.
- Keep the waveform wordmark, permanent search beside it, Home → Explore → Now Playing → Library order, Liked Songs as the initial Library section, top-right controls, translucent trailing queue, clickable bottom artwork and credits, compact transport and floating mini player. Keep the spider lily for app identity surfaces. Do not replace existing player controls with the flower.
- Keep artwork and panel-free lyrics in Now Playing. Preserve Glide + Centre by default, Manual when selected, word timing, language preferences, saved styles, focus mode and the centred editor. Sheets must respect the play bar, hit testing, keyboard focus, Escape and accessibility. Preserve play state, queue, lyric position and navigation across ordinary UI changes.
- Put new controls in existing menus, collection pages, contextual actions or short sheets. Keep account, playlist and update controls out of the transport strip. Use system authentication and update dialogs where required. Adapt what other apps do to Scarrlett’s own controls.
- Keep the same design in guest, signed-in, loading, empty, offline, failed, restored and updated states. Keep accessibility alternatives usable, including higher contrast, reduced motion and keyboard access.

## Check each release

For UI changes, capture the current and candidate builds with the same preview, time, style, appearance and window size. Compare the five playback widths in `Tests/main.swift` at 520 pt high (750, 820, 930, 1096 and 1300 pt), the default 1060 × 686 window and the 490 × 98 mini player. Use `Tests/Scenes.swift` and the deterministic preview. Check normal and compact layouts, the queue, lyric editor, long text, dark and bright covers, offline states and every new surface. Freeze decorative motion for comparisons and test it separately. Fix clipping, invisible click interceptors, layout jumps and unintended restyling. Document intentional differences and any missing evidence. Do not refresh the reference just to make a failed check pass.

For every release, report the marketing version, increasing build number, tests, release notes, signing and notarisation state, GitHub release, update feed and successful upgrade from a previous installed build. Mark unpublished or unverified steps explicitly. Release reminders refer to published, compatible builds. A commit alone does not deliver an update.
