# Your library and privacy

Lyrics and diagnostics. Scarrlett can send a second metadata query to Better Lyrics or its QQ Music gateway and check a returned video ID with Unison. With online lyric lookup enabled, previously local sources may now send song details to BiniLyrics, KuGou, NetEase or the Better Lyrics QQ gateway. Review enabled sources in Settings → Lyrics. Lyric display options, source priority, language choices and timing adjustments travel with signed-in style sync. Missing-line translation uses installed macOS language models. It does not submit lyric text to Google or any other online translation service. Advanced → Export diagnostics writes the app and OS versions, pending edit count and library availability to a text file you choose. It sends nothing.

## Listening without an account

You can listen as a guest. Your guest library, artwork, search history, local file references, playback history and preferences are saved on your Mac. Other people with access to the same macOS user profile may see them. Use separate macOS users on a shared computer. Music searches, playback and artwork requests still contact the relevant providers. The [list of lyrics providers](Guide.md#finding-lyrics) explains what each one receives. The app has no advertising or analytics SDK.

## Optional account

Guest profile details stay on this Mac. Saving a signed-in profile sends the display name and a resized JPEG to the Scarrlett Supabase project. The account’s other Macs can retrieve them. Clear the name, remove the photo and save to sync a blank profile. Profile details are separate from the library export. Signing out clears this account’s local preferences.

Listening time is stored locally. Favourite artists are calculated from liked songs. Downloads copies your selected audio files into the folder you choose. The files remain there after sign-out and are accessible to anyone with access to that folder.

Opening Account checks whether Google sign-in is enabled on the Scarrlett Supabase project. During testing, your browser handles Google authentication. Supabase receives the identity information returned by Google, including your email address and account identifier. The app uses the Supabase user ID to separate accounts. The local session is kept in macOS Keychain. Scarrlett never asks for your Google password or for access to your Gmail, Google Drive or private YouTube library.

The library database is hosted by Supabase in Singapore. Signed-in edits can include public recording IDs, titles, artists, album metadata, artwork references, reactions and timestamps, playlist names and order, saved collections, lyric styles, timing corrections and appearance, lyrics visibility and autoplay choices. Cloud access is limited by the signed-in account. Project administrators can administer the database. This is not end-to-end encryption.

- **Guest saves** are copied only if you approve a merge. The original stays in the guest library.
- **Recent songs and playback position** have separate opt-in controls. Enabling them can upload recent public songs or your current queue. Turning a control off queues removal of that cloud record. Turn it off on every Mac to prevent later saves from another device.
- **Local audio, lyric files, search terms, session credentials and audio stream links** are excluded from library sync. Artwork and lyric caches can remain on disk. Cloud saves do not guarantee a recording will stay playable.
- **Export Library** saves an unencrypted file with transferable library data. It excludes recent history and resume state. Keep it somewhere private. A backup merge preserves existing removals.

## Signing out and deleting data

Wait for sync before signing out. Sign Out on This Mac clears the local session and attempts to remove this account’s local library and preferences. The guest library and cloud records remain. Sign Out Everywhere also requests revocation of other refresh sessions. An already issued access token can remain valid until it expires.

Remove individual items from your library and sync the changes. The server retains removal markers and operation IDs to keep disconnected Macs from replaying old edits. Account records remain until the account is deleted. The app has no self-service account deletion. During testing, contact the person who invited you privately for account removal. Do not post your email, library, logs containing tokens or sign-in links in a public issue. Removing the Scarrlett account removes its live database rows. Provider backups, downloaded exports, other Macs and your Google account have separate lifetimes.

## Update checks

With automatic checks enabled the app contacts GitHub for release information. GitHub receives ordinary connection information such as the IP address and app version. No library or sign-in information is sent to the updater. Turn off automatic checks in **Settings → General → Check for updates**. Opening a release link uses your browser.

## Optional connections in 1.4.0

Playlist links are parsed locally. Scarrlett sends the playlist ID to Spotify after you request a preview, checks ownership against the connected account and may load artwork from Spotify. Sharing parameters are excluded. Spotify authorization grants read access to private playlists and permission to modify private playlists. Scarrlett creates new private playlists on export. Imports send titles and artists to YouTube Music for matching. Exports send those fields to Spotify. JSON and CSV files are parsed on your Mac. Matching and manual searches send song titles, artist names or the search terms you enter to YouTube Music. The last 50 transfer summaries, including playlist name, date, direction and counts, stay in local profile preferences. Clear them in Connections → Transfer history. No sign-in is required for file import. Imported playlists follow your library sync settings. Disconnect removes local Spotify credentials. Revoke access separately in Spotify account settings.

Connecting ListenBrainz shares current and eligible past plays, including track metadata and timestamps, with the selected service. A custom ListenBrainz server receives the token you enter. Session credentials are stored per profile in the Mac Keychain. Pending listens stay in local profile preferences until accepted or disconnected. Disconnect clears the local queue and credentials. Previously submitted activity stays with the service.

Discord activity can expose track details, public links, cover URLs and progress to other people. Hide details sends generic listening activity. Disable Rich Presence to close the session. The Stream Deck bridge accepts approved loopback controls and reports playback and volume. Scarrlett Link uses an encrypted nearby session with a paired iPhone and sends titles, artist, artwork addresses, progress and upcoming titles. The iPhone may load cover images from their hosts. Pairing expires on disconnect. Accent settings travel with saved styles. Service credentials and device pairing stay local.

## Playback and shared rooms

Searching and streaming contact YouTube Music and media hosts with queries or recording IDs. Guest mode still uses the network. For offline use, play local files with online lyrics and automatic checks disabled.

Starting or joining Soundspace connects to Supabase Realtime. The relay sees connection metadata and a room identifier. Participants receive encrypted room messages including display names, shared track information, queue and playback controls. Each player retrieves its own audio. Anyone with the invitation can join. Leave the room to stop participating and use a new invitation if one leaks.

The Advanced diagnostics export includes app version, build, OS version, pending edit count and library availability. Sharing it is optional. The [connections guide](Connections.md) describes optional device integrations.
