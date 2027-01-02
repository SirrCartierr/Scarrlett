# Contributing to Scarrlett

For security issues, use the [private reporting process](SECURITY.md). For everything else, check [existing issues](https://github.com/SirrCartierr/Scarrlett/issues) first. Describe larger changes before starting work so others can help with design and testing.

## Working on the Mac app

1. Fork the repository and create a focused branch. Open Scarrlett.xcodeproj in Xcode 26 or later on an Apple silicon Mac running macOS 26 or later.
2. Select the Scarrlett scheme and press ⌘R. Guest mode works without account credentials. Use your own test backend for [account work](Docs/Accounts.md).
3. Follow the [project guidelines](AGENTS.md). Run the relevant [tests](Tests/README.md) and check the behaviour before and after your change.
4. Open a pull request describing the user-visible change, test steps, results and any untested cases. For interface work, include compact and full-size screenshots with personal data removed.

For guide edits, check links and menu names against the current app. For website edits, preview the Site directory locally and test the Mac download link, keyboard navigation, narrow screens and reduced motion. A documentation-only change does not require an app release.

## What to submit

Submit only work you have the right to share. Original code contributions use [GPL-3.0-only](LICENSE). Covered original documentation contributions use [CC BY-SA 4.0](LICENSE-DOCS.md). Credit outside sources and include applicable notices. See [copyright](COPYRIGHT.md) and [branding](TRADEMARK.md).

Keep credentials, account exports, signing keys and private logs out of commits. Use original or permitted examples for screenshots and tests.
