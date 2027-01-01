# Shipping a Mac release

## Before every update

Changes to the app on main trigger the read-only Release reminder workflow. Its summary and annotations flag outstanding steps for the maintainer. It does not publish builds.

- Increase the build number in both Xcode configurations. Increase the marketing version for each stable release. Refresh the README, repository description if the scope changed and `Update-VERSION.md`. Run `bash Scripts/check-release.sh v1.1.8` with the previous stable tag substituted.
- Run the [test checklist](../Tests/README.md) and [design checks](../AGENTS.md). Review the privacy page when data handling changes. Confirm a clean backup before a real upgrade.
- A commit makes source available. Preview 4 and later check the 30 most recent GitHub releases for a newer preview or stable release with the matching Mac ZIP. Anyone on 1.1.8 or previews 1–3 needs to install preview 4 manually to receive preview notices. The preview checks on launch when due and about daily while open, and offers a manual check in the app menu. A non-preview build without Sparkle checks only the latest stable release. It cannot validate future hardware or OS changes. Keep the same requirements for this channel or implement explicit compatibility metadata first.

## Manual previews

Increase `ScarrlettPreviewNumber` in `package.sh` for each preview of the same marketing version. Match it to the positive integer in the GitHub prerelease tag `vVERSION-beta.N`. Use the base marketing version in the asset name `Scarrlett-VERSION.zip`. Run `SCARRLETT_PREVIEW=1 bash package.sh` for an ad hoc ZIP. Extract it and verify its signature, version, build, resources and executable architecture. Publish a GitHub **prerelease** with release notes, the exact ZIP and checksum. Keep the last stable version marked Latest. Never place an ad hoc build on the automatic installation feed. The preview flag allows a final stable release with the same marketing version to be offered.

## Signed distribution

For the free release channel run `bash Scripts/release.sh --adhoc`. Use the same Keychain account `com.sirrcartierr.scarrlett` for every version. The public value must match Scripts/SparklePublicKey.txt. Never commit or share the private key. Keep a secure offline backup. A lost key may require users to reinstall manually.

Keep the generated appcast.xml and ZIP byte-for-byte unchanged. Release notes are embedded. Upload the ZIP, checksum and appcast.xml together before marking a GitHub release Latest. Download the latest appcast.xml and ZIP and run `swift Tests/VerifyUpdate.swift /Applications/Scarrlett.app appcast.xml Scarrlett-VERSION.zip` on the matching installation. Verify the feed itself with the pinned sign_update tool and the same account. Never use package.sh for the update channel.

### Developer ID channel

The distribution script pins [Sparkle 2.11.0](https://sparkle-project.org/documentation/) and checks its archive digest. Use `bash Scripts/release.sh --check` for the compile and link check. This produces no installable release. The normal local package has no Sparkle dependency.

1. On a trusted release Mac, prepare a Developer ID Application identity, an Apple notarytool Keychain profile and a persistent Sparkle EdDSA key. Use the pinned Sparkle generate_keys utility for the first setup, back up the private key securely and retain it across updates. Only the public key goes in the app.
2. Set `DEVELOPER_ID` and `NOTARY_PROFILE` to the identity and profile names. Run `bash Scripts/release.sh`. The script signs the embedded helpers, framework and app with the hardened runtime, submits for notarisation, staples and validates, then creates the final ZIP and signed feed. No credentials belong in the repository. The full signing path needs a real identity and a rehearsal.
3. Review the ZIP, embedded notes and appcast in the printed public directory. Confirm the bundle ID, build, minimum OS, signature and HTTPS asset URLs. Check the extracted app with codesign and Gatekeeper on a clean Mac. Test upgrade from a prior signed build on an isolated feed. Check dismissal, failed downloads, offline retry, playback, library migration and paused recovery. Do not publish on a failed rehearsal.
4. Upload the signed files together to a draft release tagged `vVERSION`, with `Scarrlett-VERSION.zip` and `appcast.xml`. Publish as Latest only after the checks pass. The feed URL is `https://github.com/SirrCartierr/Scarrlett/releases/latest/download/appcast.xml`. Verify the downloaded bytes, redirects and update check on a previous installation. Keep earlier signed builds available. Use a higher build number for a corrective release.

The 1.2.0 preview has no active signed installation feed. The signed and notarised process, including real replacement of an installed app, is unverified.

## Before sharing with friends

Keep the tested ZIP digest separately. Run the following on a fresh download, using the tested digest, version and build. Append a diagnostics text file after public to scan it as well. The local mode skips Developer ID, stapling and Gatekeeper and cannot approve distribution.

    bash Scripts/audit-share.sh "$download" "$digest" "$version" "$build" public

Inspect service permissions, licenses for fonts, artwork, lyrics and bundled dependencies, and provider limits before inviting testers. Hold distribution for unresolved permissions. A pattern scan cannot replace manual review.

Use two independent testers and disposable Mac profiles. Record only tester A/B, chip, macOS, build, outcome and retest. Each follows [First listen](Friends.md) unaided. Check guest imports, then account A, relaunch, sign out and confirm account B sees no A data. Interrupt a staged upgrade from 1.4.6, restore the old copy and verify library, settings and queue before retrying.

Run the following during one hour of queued playback. Keep the same process. Alternate search and Cover Flow with returns to Home. Compare Home samples after warmup. Investigate sustained increases and repeat with the same queue.

    bash Scripts/listening-memory.sh > .build/listening.csv

Listen through five full tracks, especially seconds 29–30. Separately seek, switch Bluetooth output, disconnect and restore Wi-Fi, sleep and wake. Record any gaps, duplicate audio, queue changes and position loss. At 750 × 520 and full screen try long titles, keyboard navigation, Reduce Motion, both lyric layouts and skipping tracks.
