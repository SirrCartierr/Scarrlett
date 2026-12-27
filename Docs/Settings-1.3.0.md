# Settings coverage in 1.3.0

The original [Aeri settings implementation](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs) inspired the navigation and research list. These are grouped behaviors, platform options and actions. The build brief makes the integrated experience and existing capabilities the release scope. Rows marked deferred have no placeholder toggle. Third-party presence features are excluded throughout.


## [App / General](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L4478-L4667)

| Reference | 1.3.0 decision |
|---|---|
| Interface language | Supported |
| Startup destination | Supported |
| Main window pin | Updated |
| Close to tray | Deferred · A macOS status item and lifecycle handling. |
| Tray click action | Deferred · A macOS status item and lifecycle handling. |
| Start at login | Supported |
| Track notifications | Deferred · A macOS status item and lifecycle handling. |
| System media controls | Adapted · Existing system playback integration, no master switch. |
| Metadata language | Deferred · A macOS status item and lifecycle handling. |
| Metadata country | Deferred · A macOS status item and lifecycle handling. |
| Shared link destination | Deferred · A macOS status item and lifecycle handling. |
| Hidden Home shelves | Deferred · A macOS status item and lifecycle handling. |

## [App / Downloads](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3786-L3979)

| Reference | 1.3.0 decision |
|---|---|
| Storage folder | Supported |
| Download likes | Deferred · A file pipeline with source rights and safe retention rules. |
| Follow downloaded playlists | Deferred · A file pipeline with source rights and safe retention rules. |
| Prune removed tracks | Deferred · A file pipeline with source rights and safe retention rules. |
| Folder per album or playlist | Deferred · A file pipeline with source rights and safe retention rules. |
| Artist folders | Deferred · A file pipeline with source rights and safe retention rules. |
| Embedded lyrics | Deferred · A file pipeline with source rights and safe retention rules. |
| Audio format | Deferred · A file pipeline with source rights and safe retention rules. |
| Missing Opus policy | Deferred · A file pipeline with source rights and safe retention rules. |
| Cache usage and clearing | Adapted · Lyric cache only. Audio files stay under user control. |
| Keep played audio | Deferred · A file pipeline with source rights and safe retention rules. |
| Audio cache quota | Deferred · A file pipeline with source rights and safe retention rules. |
| Listening history recording | Adapted · Optional cloud sync of recent songs. No global local collection switch. |
| Clear history | Adapted · Turning off cloud history removes the synced record only. |
| Export history | Deferred · A file pipeline with source rights and safe retention rules. |
| Sing resources | Excluded · Outside this Mac client’s scope. |

## [App / Keyboard shortcuts](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3036-L3042)

| Reference | 1.3.0 decision |
|---|---|
| Open Settings shortcut | Updated |
| Global shortcuts master | Deferred · A configurable shortcut registry with conflict detection. |
| Focused window only | Deferred · A configurable shortcut registry with conflict detection. |
| Global action bindings | Deferred · A configurable shortcut registry with conflict detection. |
| Binding editor | Deferred · A configurable shortcut registry with conflict detection. |
| Transport key reference | Adapted · Shortcut guide covers the corresponding supported player actions only. |
| Discovery key reference | Adapted · Shortcut guide covers the corresponding supported player actions only. |
| Player key reference | Adapted · Shortcut guide covers the corresponding supported player actions only. |
| Navigation key reference | Adapted · Shortcut guide covers the corresponding supported player actions only. |
| Exit and undo reference | Adapted · Shortcut guide covers the corresponding supported player actions only. |

## [Accounts / Account](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3150-L3271)

| Reference | 1.3.0 decision |
|---|---|
| Guest identity | Supported |
| Google sign-in | Updated |
| Alternative session import | Excluded · Outside this Mac client’s scope. |
| Signed-in identity | Supported |
| Sign out | Supported |
| Channel picker | Excluded · Outside this Mac client’s scope. |
| Channel switch state | Excluded · Outside this Mac client’s scope. |
| Music Premium declaration | Excluded · Outside this Mac client’s scope. |

## [Accounts / Connections](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L5031-L5104)

| Reference | 1.3.0 decision |
|---|---|
| Last.fm | Deferred · An authenticated integration and separate consent. |
| ListenBrainz | Deferred · An authenticated integration and separate consent. |
| Stream Deck | Deferred · An authenticated integration and separate consent. |
| Phone link | Deferred · An authenticated integration and separate consent. |
| Pair phone | Deferred · An authenticated integration and separate consent. |
| Per-phone source sharing | Excluded · Outside this Mac client’s scope. |
| Spotify transfer | Deferred · An authenticated integration and separate consent. |
| Spotify account | Deferred · An authenticated integration and separate consent. |
| Linked playlist checks | Deferred · An authenticated integration and separate consent. |
| Discord presence | Excluded · Outside this Mac client’s scope. |

## [Look / Themes](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L4213-L4323)

| Reference | 1.3.0 decision |
|---|---|
| Mode | Adapted · Dark player with saved looks. |
| Accent source | Adapted · Manual accent, champagne default and legacy recovery. |
| Edit palette file | Deferred · A validated theme file format and importer. |
| Custom accent | Supported |
| Tint player controls | Updated |
| Built-in themes | Supported |
| Installed themes | Adapted · Saved personal themes only. |
| Import theme | Deferred · A validated theme file format and importer. |
| Community themes | Deferred · A validated theme file format and importer. |

## [Look / Appearance](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L4324-L4477)

| Reference | 1.3.0 decision |
|---|---|
| App font | Deferred · A responsive layout or rendering option with performance checks. |
| Zoom | Deferred · A responsive layout or rendering option with performance checks. |
| Centered search | Deferred · A responsive layout or rendering option with performance checks. |
| Collapse sidebar | Excluded · Outside this Mac client’s scope. |
| Artist column | Deferred · A responsive layout or rendering option with performance checks. |
| Hide artwork | Adapted · Lyrics and artwork layouts depend on window width. |
| Quality badge | Deferred · A responsive layout or rendering option with performance checks. |
| Persistent seek handle | Updated |
| Waveform seek track | Deferred · A responsive layout or rendering option with performance checks. |
| Classic title controls | Excluded · Outside this Mac client’s scope. |
| Window material | Excluded · Outside this Mac client’s scope. |
| Animated background | Supported |
| Backdrop speed | Deferred · A responsive layout or rendering option with performance checks. |
| Backdrop brightness | Supported |
| Flat backdrop | Updated |
| Flat backdrop color | Deferred · A responsive layout or rendering option with performance checks. |
| Frosted surfaces | Supported |
| Queue beside lyrics | Supported |
| Beat response | Deferred · A responsive layout or rendering option with performance checks. |
| Visualizer | Deferred · A responsive layout or rendering option with performance checks. |
| Bright-cover dimming | Adapted · Adaptive contrast and brightness. |
| Transition speed | Deferred · A responsive layout or rendering option with performance checks. |
| High refresh | Deferred · A responsive layout or rendering option with performance checks. |
| Smooth scrolling | Adapted · Native scrolling and existing lyric motion. |
| Elastic scrolling | Adapted · Native scroll behavior. |
| App icon and preview | Updated |

## [Look / Mini player](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L4878-L4979)

| Reference | 1.3.0 decision |
|---|---|
| Automatic mini mode | Deferred · A mini-window layout and lifecycle implementation. |
| Pill layout | Deferred · A mini-window layout and lifecycle implementation. |
| Snap after dragging | Deferred · A mini-window layout and lifecycle implementation. |
| Pin above windows | Supported |
| All desktops | Updated |
| Swipe to corner | Deferred · A mini-window layout and lifecycle implementation. |
| Wayland pin compatibility | Excluded · Outside this Mac client’s scope. |
| Hide controls | Deferred · A mini-window layout and lifecycle implementation. |
| Next lyric | Updated |
| Translated mini lyrics | Deferred · A mini-window layout and lifecycle implementation. |
| Extended lyric pill | Deferred · A mini-window layout and lifecycle implementation. |
| Artwork backdrop | Supported |
| Artwork blur | Adapted · Existing artwork treatment. |
| Artwork opacity | Adapted · Shared brightness control. |
| Pill opacity | Deferred · A mini-window layout and lifecycle implementation. |

## [Listening / Playback](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3272-L3581)

| Reference | 1.3.0 decision |
|---|---|
| Autoplay | Supported |
| Queue from other devices | Adapted · Optional queue sync and manual recovery. |
| Resume on open | Deferred · An audio engine or queue policy with transition tests. |
| Shuffle unplayed album tracks | Adapted · Standard queue shuffle only. |
| Smart shuffle | Deferred · An audio engine or queue policy with transition tests. |
| Keep screen awake | Deferred · An audio engine or queue policy with transition tests. |
| Double-click playback | Deferred · An audio engine or queue policy with transition tests. |
| Queue additions first | Deferred · An audio engine or queue policy with transition tests. |
| Gapless handoff | Supported |
| Crossfade | Supported |
| Overlap length | Supported |
| Overlap curve | Deferred · An audio engine or queue policy with transition tests. |
| Fade on forward skip | Deferred · An audio engine or queue policy with transition tests. |
| Trim silent endings | Deferred · An audio engine or queue policy with transition tests. |
| Speed and effects master | Deferred · An audio engine or queue policy with transition tests. |
| Song rate | Deferred · An audio engine or queue policy with transition tests. |
| Podcast rate | Deferred · An audio engine or queue policy with transition tests. |
| Pitch lock | Deferred · An audio engine or queue policy with transition tests. |
| Transpose | Deferred · An audio engine or queue policy with transition tests. |
| Bass enhancement | Adapted · Local low band EQ. |
| Reverb mix | Deferred · An audio engine or queue policy with transition tests. |
| Room type | Deferred · An audio engine or queue policy with transition tests. |
| Remember current song | Deferred · An audio engine or queue policy with transition tests. |
| Saved overrides | Deferred · An audio engine or queue policy with transition tests. |
| Custom audio sources | Excluded · Outside this Mac client’s scope. |
| Source priority | Excluded · Outside this Mac client’s scope. |
| Download from sources | Excluded · Outside this Mac client’s scope. |

## [Listening / Sound](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3650-L3722)

| Reference | 1.3.0 decision |
|---|---|
| Track normalization | Supported |
| Logarithmic slider | Deferred · Output routing or signal processing per playback source. |
| Volume increments | Adapted · Native accessibility adjustments, fixed increments. |
| Pause fade | Deferred · Output routing or signal processing per playback source. |
| High-quality playback | Supported |
| Headphone crossfeed | Deferred · Output routing or signal processing per playback source. |
| Mono | Deferred · Output routing or signal processing per playback source. |
| Balance | Deferred · Output routing or signal processing per playback source. |
| Playback destination | Supported |
| Pinned devices A and B | Deferred · Output routing or signal processing per playback source. |
| Network discovery | Deferred · Output routing or signal processing per playback source. |

## [Listening / Equalizer](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L6052-L6099)

| Reference | 1.3.0 decision |
|---|---|
| EQ power | Updated |
| Preset selector | Updated |
| Band sliders | Supported |
| Prevent clipping | Supported |
| Remember for this song | Deferred · A per-track EQ model and persistence. |

## [Listening / Lyrics](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3980-L4178)

| Reference | 1.3.0 decision |
|---|---|
| Independent lyric style | Supported |
| Main size | Supported |
| Line weight | Supported |
| Lyric typeface | Supported |
| Quick transitions | Deferred · Provider support, timing metadata and lyric layout tests. |
| Display-rate lyrics | Deferred · Provider support, timing metadata and lyric layout tests. |
| Romanization | Supported |
| Romanization exclusions | Adapted · Language-specific reading preferences. |
| Romanization only | Deferred · Provider support, timing metadata and lyric layout tests. |
| Translation | Deferred · Provider support, timing metadata and lyric layout tests. |
| Target language | Deferred · Provider support, timing metadata and lyric layout tests. |
| Fallback language | Deferred · Provider support, timing metadata and lyric layout tests. |
| Translation exclusions | Deferred · Provider support, timing metadata and lyric layout tests. |
| Secondary text scale | Adapted · Existing lyric styling controls. |
| Global offset | Adapted · Per-recording timing adjustment only. |
| Word timing trim | Deferred · Provider support, timing metadata and lyric layout tests. |
| Line timing trim | Deferred · Provider support, timing metadata and lyric layout tests. |
| Source enablement | Supported |
| Source priority | Adapted · Existing per-song lyric choice only. |

## [Listening / Music videos](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3723-L3785)

| Reference | 1.3.0 decision |
|---|---|
| Prefer album recordings | Deferred · A licensed video source and playback pipeline. |
| Video playback | Deferred · A licensed video source and playback pipeline. |
| Resolution ceiling | Deferred · A licensed video source and playback pipeline. |
| Ambient light | Deferred · A licensed video source and playback pipeline. |
| Moving album covers | Deferred · A licensed video source and playback pipeline. |
| Hide search videos | Deferred · A licensed video source and playback pipeline. |
| Home video shelves | Deferred · A licensed video source and playback pipeline. |
| Wide Home thumbnails | Deferred · A licensed video source and playback pipeline. |
| Skip non-music segments | Deferred · A licensed video source and playback pipeline. |

## [Listening / Content & ratings](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L3582-L3649)

| Reference | 1.3.0 decision |
|---|---|
| Explicit filter | Deferred · Catalog flags and persisted moderation rules. |
| Podcasts | Deferred · Catalog flags and persisted moderation rules. |
| Playlist suggestions | Deferred · Catalog flags and persisted moderation rules. |
| Comments | Deferred · Catalog flags and persisted moderation rules. |
| Restricted Mode | Excluded · Outside this Mac client’s scope. |
| Hidden artists | Deferred · Catalog flags and persisted moderation rules. |
| Hidden songs | Deferred · Catalog flags and persisted moderation rules. |
| Player dislike button | Supported |
| List rating icons | Deferred · Catalog flags and persisted moderation rules. |
| Dim dislikes | Deferred · Catalog flags and persisted moderation rules. |
| Skip after dislike | Deferred · Catalog flags and persisted moderation rules. |
| Dislike notifications | Deferred · Catalog flags and persisted moderation rules. |
| Unlike notification | Deferred · Catalog flags and persisted moderation rules. |
| Protect liked songs | Deferred · Catalog flags and persisted moderation rules. |
| Hold duration | Deferred · Catalog flags and persisted moderation rules. |

## [More / Advanced](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L4819-L4877)

| Reference | 1.3.0 decision |
|---|---|
| Title bar selection | Excluded · Outside this Mac client’s scope. |
| Graphics backend | Excluded · Outside this Mac client’s scope. |
| RTSS overlay compatibility | Excluded · Outside this Mac client’s scope. |
| Export preferences | Adapted · Library backup includes supported preferences only. |
| Import preferences | Adapted · Library backup import only. |
| Fallback stream | Excluded · Outside this Mac client’s scope. |
| Proxy mode | Deferred · A compatible networking or configuration backend. |
| Proxy address | Deferred · A compatible networking or configuration backend. |
| Encrypted DNS | Deferred · A compatible networking or configuration backend. |
| Custom resolver URL | Deferred · A compatible networking or configuration backend. |
| Test connectivity | Deferred · A compatible networking or configuration backend. |

## [More / About](https://github.com/grapedjuice/aeri/blob/b9038ef37100dd25b154ea6a0fbebe7258e6ec1d/src/ui/pages.rs#L5105-L5224)

| Reference | 1.3.0 decision |
|---|---|
| Automatic checks | Supported |
| Update channel | Adapted · Stable releases use the stable GitHub endpoint. |
| Status and manual check | Updated |
| Download, restart and package guidance | Adapted · Manual ZIP installation. |
| Release notes | Adapted · GitHub release link when an update is offered. |
| Version copy | Deferred · A distribution or reporting service. |
| Log folder | Deferred · A distribution or reporting service. |
| Credits | Deferred · A distribution or reporting service. |
| Download counter | Excluded · Outside this Mac client’s scope. |
