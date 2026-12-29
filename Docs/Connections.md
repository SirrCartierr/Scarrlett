# Connections and color in Scarrlett 1.4.0

Press ⌘, and choose **Connections** below Account & Sync. All sharing starts off. For each service, use the account you want to receive your activity. Keep secrets in the app’s secure fields. Never paste them into issues, chat or a public repository.

### Spotify

Choose Connect and approve access in your browser. [Spotify Personal access](https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers) covers the Premium app owner and up to five invited accounts.

- **From Spotify** lists playlists you own. Select one and choose Import to Scarrlett.
- **To Spotify** searches Spotify for the songs in a Scarrlett playlist and creates a new private playlist. Check the result before repeating an interrupted export.

### Playlist link

After connecting an eligible account, copy a playlist you own using Spotify’s Share menu. Paste it into Playlist link or drag the full URL onto the panel. Choose Find playlist. Scarrlett checks ownership and shows the available artwork and item count. Choose Find matches to search YouTube Music. Corrections, repeat handling and history work as they do for files.

Supported formats include `https://open.spotify.com/playlist/…` with optional sharing parameters and `spotify:playlist:…`. Use the full playlist address instead of a shortened URL. A public link alone does not grant permission to transfer someone else’s playlist.

### Transfer Your Music

1. Request your account data from [Spotify](https://www.spotify.com/account/privacy/). Extract the ZIP and locate the playlist JSON files, typically Playlist1.json and similar. Listening history exports have a different format.
2. Alternatively use a [CSV](../Site/Playlist.csv) with a header row. Use Track Name or Title and Artist Name(s) or Artist. Album and Playlist Name are optional. Separate columns with commas, tabs or semicolons. Quote fields containing separators. A missing playlist column uses the filename.
3. Go to Settings → Connections → Transfer Your Music → Choose files… and select one or more files. No Spotify or Scarrlett account is needed. Select playlists, then Find matches.
4. Review the results. Show unmatched only highlights items needing attention. Choose Edit to search again by title or artist, select a recording or skip a row.
5. Choose Import matched tracks. Each playlist with matches becomes a new Scarrlett playlist. Repeat imports create new copies. Tracks keep their order. Turn on Skip repeated tracks to keep only the first occurrence of each matched recording per playlist. Unsupported items such as podcasts are skipped.
6. Open Transfer history to see counts. Clear history leaves your playlists intact.

![Match review in Scarrlett](../Site/Review.png)


Import searches YouTube Music using song titles and artists. Only matching tracks are copied. Versions can differ and unavailable tracks are skipped. Neither direction transfers audio. The source playlist stays intact.

### ListenBrainz

Choose Sign in and approve Scarrlett on MetaBrainz. Verify your email if prompted. If authorization expires, choose Sign in again with the same account to preserve pending listens. Existing personal tokens still work.

For manual setup, expand Use a token or custom server. Sign in with MusicBrainz and open [ListenBrainz settings](https://listenbrainz.org/settings/). Copy the user token. Leave Server blank for the official service. For a compatible installation, set the HTTPS server origin first, without the /1 path. Paste a token issued by that server and confirm the destination. The app checks the [token validation endpoint](https://listenbrainz.readthedocs.io/en/latest/users/api/core.html) before saving.

ListenBrainz receives Now Playing and eligible listens. The local meter counts advancing playback, skips pauses and large seeks, and queues a listen after half the duration or four minutes, whichever comes first, for tracks longer than 30 seconds. Failed submissions retry every minute. A server that accepts a request but loses its acknowledgement can still receive a retry.

### Discord

Open the [Discord developer portal](https://discord.com/developers/applications), sign in and select or create a Scarrlett application. Copy **Application ID** from General Information. Keep the client secret and bot token private. Start Discord desktop, allow activity sharing in Discord and enable Rich Presence in Scarrlett. Verify the status above the local preview and check from another account. The registered name determines the real app name. The preview uses Scarrlett as a label.

The app communicates through [Discord desktop RPC](https://docs.discord.com/developers/topics/rpc). Hide details suppresses all track fields. Pause hides activity by default. Available buttons open public YouTube Music items. Artist badges need a matching artist image in the loaded catalogue. The app badge requires an asset named scarrlett in the Discord application. Rendering varies by client. A local preview cannot confirm publication. There is no shared internet listening session or Listen Together invitation.

### Stream Deck

Use a macOS Stream Deck installation supporting Node 24. The [plugin manifest](https://docs.elgato.com/streamdeck/sdk/references/manifest/) and JavaScript are in Companions/com.sirrcartierr.scarrlett.sdPlugin. Quit Stream Deck, copy this folder to ~/Library/Application Support/com.elgato.StreamDeck/Plugins/ and reopen Stream Deck. Add a Scarrlett action. Enable Stream Deck on the Mac and compare the six digits displayed on the key before choosing Allow. Reapprove after reconnecting. The plugin connects only to 127.0.0.1 on port 49371. Use a trusted Mac account.

### Scarrlett Link for iPhone

Open Companions/iPhone/ScarrlettLink.xcodeproj in Xcode. Select a signing team and a unique bundle identifier, choose the connected iPhone and run. This companion is distributed as source. Allow local network access on both devices. Keep both apps in the foreground during testing. Enable Scarrlett Link on the Mac, enter the six digits on the phone within 90 seconds, select the Mac and approve the device in Connections. Forget or switch off to revoke access. Pair again for a new session.

The iPhone can control Mac playback and display progress and up to 20 upcoming titles. For transfer, start playback on the Mac and choose Play on iPhone. The phone needs permission to read its Music library and a playable, unprotected local file with the same title and artist and a duration within two seconds. Return to Mac hands back the position. Streaming credentials, audio files and YouTube Music stream links stay on their originating device. Automatic queue advancement on iPhone and continuous background handoff are outside this build.

### Appearance

Choose Follow artwork, Scarrlett Red or Custom. Follow artwork recalculates the active color for each new cover. Grayscale and unavailable covers fall back to scarlet. Identical artwork can produce the same accent. Manual lyric colors stay fixed.

### Verification

- Mac build, local upgrade, embedded Settings, layout checks and synthetic playback controls passed.
- Live Spotify authorization, private playlist creation, readback and MetaBrainz sign-in passed. ListenBrainz submissions were simulated for this release.
- Discord passed local socket handshake, update, clear and privacy tests. Real profile publication remains unverified.
- Stream Deck passed a local connection, approval and volume test. Hardware and the Elgato host remain unverified.
- The unsigned iPhone app built against the iOS SDK. Physical pairing and audio transfer remain unverified.

Run the local checks with the following commands.

```sh
bash Tests/run.sh
bash Tests/ui.sh Sources Connections137 connections137 -Onone
python3 Tests/Discord137.py
SWIFT_TEST_FLAGS="-D OFFLINE -D PREVIEW5 -D INTEGRATED" bash Tests/ui.sh Sources Scenes scenes137
```
