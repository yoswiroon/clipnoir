# Changelog

All notable changes to Clipnoir are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.2] - 2026-12-14

### Fixed

- **The panel opens in front of other apps' sign-in windows.** Before, a window such as the Microsoft Teams sign-in prompt could cover the panel, just when you opened Clipnoir to paste a password.

## [1.0.1] - 2026-11-28

No changes in the app. This release checks the in-app update from 1.0.0.

## [1.0.0] - 2026-11-28

The first public release.

### Added

- **Clipboard history** for text, images and files, kept across restarts.
  - Open the panel with ⇧⌘C.
  - Search, including Thai.
  - Filter by All, Text, Images, Files or Secrets.
  - Paste, copy only, or paste as plain text.
- **Pins and names:**
  - pinned items paste with ⌘1 … ⌘9;
  - naming an item pins it.
- **Secrets.** An item becomes a secret when:
  - a password manager marks it as concealed;
  - it comes from an app on the always-secret list;
  - you mark it with ⌥S;
  - it matches a known key or token format.
- **How secrets behave:**
  - they're masked in the list and never searched;
  - revealing one takes Touch ID;
  - unpinned secrets are deleted after 24 hours;
  - after a paste, Clipnoir puts back your previous clipboard;
  - after a copy, it clears the clipboard after 60 seconds.
- **Screen-share protection:**
  - Clipnoir's windows are left out of screen capture;
  - share mode (⌃⇧⌘C) masks every preview for mirrored displays and projectors.
- **Encryption.** All history is encrypted with AES-256-GCM. The key is protected by the Secure Enclave and kept in the login Keychain.
- **Menu bar icon:**
  - it shows share mode and paused capture;
  - ⌥-click pauses capture;
  - ⌥⇧-click ignores the next copy.
- **Settings:** General, Privacy, and History & Data.
- **First-run window,** which also sets up auto-paste with Accessibility.
- **Updates.** Checking for updates is opt-in. Clipnoir checks the signature of each update before installing it.
- **Languages:** English and Thai, following the macOS language.
- **Universal build** for Apple silicon and Intel, on macOS 26 or later.

[Unreleased]: https://github.com/yoswiroon/clipnoir/compare/v1.0.2...HEAD
[1.0.2]: https://github.com/yoswiroon/clipnoir/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/yoswiroon/clipnoir/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/yoswiroon/clipnoir/releases/tag/v1.0.0
