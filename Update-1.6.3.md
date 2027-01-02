# Scarrlett 1.6.3 · Build 64

- Both account unlock buttons share one request. Background session saves stay silent.
- The red monogram now has a dedicated icon resource. Spotlight may still show cached artwork.
- Scarrlett’s native updater uses a staging folder excluded from indexing and removes it before quitting after a successful relaunch. This cleanup applies to updates started from build 64 onward.

## Compatibility and verification

Apple silicon and macOS 26 or newer. The ZIP and feed are signed with the existing update key. The app is ad hoc signed without Apple notarisation. Keychain may ask again after updating.

Twelve simulated session-write cases passed. Live prompt counts and Spotlight refresh remain unverified. The publisher’s signing key may still display its legacy Sparkle label. The app has no Sparkle framework dependency.
