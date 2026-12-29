# Scarrlett integration review brief

This is a draft for the owner. Business verification and Spotify review are pending. No organization or approval is claimed.

## Product and data flow

Scarrlett is a macOS music player with YouTube Music search and playback, local files, lyrics and optional library sync. The user initiates a playlist transfer. The Spotify integration does not access Spotify audio. The file path works without a Spotify connection.

Direct sign-in uses authorization code with PKCE and a loopback callback at `http://127.0.0.1:43817/spotify`. The app stores credentials per profile in macOS Keychain. The playlist-read-private scope supplies the list of owned playlists and their tracks. The playlist-modify-private scope enables export to newly created private playlists. Import sends title and artist queries to YouTube Music. Export searches Spotify with user-selected titles and artists. The user can disconnect locally and revoke app access on Spotify.

## Demonstration

1. Start in guest mode and import the [sample CSV](../Site/Playlist.csv). Show selection, review, replacement search and confirmation. Check the new playlist and the local history.
2. With an invited test account, choose Spotify → Connect. Show the consent screen, choose an owned playlist and review song matches before creating a new playlist.
3. Select To Spotify and export a small playlist. Verify a new private playlist and unchanged source. Disconnect and clear transfer history.
4. Include the [review screenshot](../Site/Review.png), [privacy notice](Privacy.md) and [usage terms](Terms.md). Use synthetic test data and keep credentials out of recordings.

## Before submission

Provide the registered organization’s verified identity and authorized contact through the [Spotify dashboard](https://developer.spotify.com/dashboard). Ask Spotify to review the metadata-transfer use case alongside the player’s other services under [Developer Policy](https://developer.spotify.com/policy). Keep direct access restricted until Spotify approves the integration. Do not provide tokens or confidential company records in this repository.
