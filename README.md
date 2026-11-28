<p align="center">
  <img src="design/logo/kit/appicon/Clipnoir.iconset/icon_128x128@2x.png" width="128" height="128" alt="">
</p>

<h1 align="center">Clipnoir</h1>

<p align="center">
  Clipboard history for macOS that keeps your secrets off the screen.<br>
  Free, open source, no account, no tracking.
</p>

<p align="center">
  <a href="https://github.com/yoswiroon/clipnoir/releases/latest/download/Clipnoir.dmg"><img src="https://img.shields.io/badge/Download_for_macOS-0068d9?style=for-the-badge" alt="Download Clipnoir for macOS"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%2B-30363e?style=flat-square&labelColor=1c1e22" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Mac-Apple%20silicon%20%26%20Intel-30363e?style=flat-square&labelColor=1c1e22" alt="Runs on Apple silicon and Intel Macs">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-30363e?style=flat-square&labelColor=1c1e22" alt="MIT license"></a>
  <a href="https://github.com/sponsors/yoswiroon"><img src="https://img.shields.io/badge/sponsor-GitHub%20Sponsors-30363e?style=flat-square&labelColor=1c1e22&logo=githubsponsors&logoColor=ea4aaa" alt="Sponsor on GitHub"></a>
</p>

<p align="center">
  <img src="docs/media/clipnoir.gif" width="960" alt="Animation of a screen share, split in two by a sliding divider. On your screen, Clipnoir's panel shows a saved password as dots and 20 characters. As the divider slides across the open panel, the panel is missing from the side your viewers see. Return pastes the password, and the viewers see only the filled password field.">
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#updating">Updating</a> ·
  <a href="#using-clipnoir">Using Clipnoir</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#troubleshooting">Troubleshooting</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

## What it does

- **Remembers what you copy.** Text, images and files, kept across restarts. Press **⇧⌘C** to open the panel, type to search, and press Return to paste.
- **Keeps secrets masked.** Passwords from your password manager, API keys and anything you mark with **⌥S** show as `•••• · 24 characters`. Revealing one takes Touch ID, and it hides itself again after 5 seconds. Unpinned secrets are deleted after 24 hours.
- **Stays out of screen shares.** Clipnoir's windows are left out of screen recordings and screen sharing. For mirrored displays and projectors, **share mode** (**⌃⇧⌘C**) turns every preview into dots and blurs images.
- **Encrypts everything it stores.** Every item, not just secrets, is encrypted with AES-256-GCM. The key stays in your Mac's Keychain, protected by the Secure Enclave where available.
- **Stays local and quiet.** No account, no analytics, no logs of your content. Clipnoir only goes online when you allow it to check for updates, or when you choose to install one.
- **Stays fast and light.** A native AppKit app with no third-party code. It targets a panel that appears within 50 ms and less than 40 MB of memory with 500 items.

A one-minute film shows Clipnoir in a screen share. It is an animation with sample data.

https://github.com/user-attachments/assets/cdfdb8b3-8122-4776-b007-07c0b38549bb

## Requirements

- macOS 26 (Tahoe) or later.
- An Apple silicon or Intel Mac.

## Install

1. **Download.** [Download Clipnoir.dmg](https://github.com/yoswiroon/clipnoir/releases/latest/download/Clipnoir.dmg), the latest version. Its release notes are on the [releases page](https://github.com/yoswiroon/clipnoir/releases/latest).
2. **Copy.** Open the disk image and drag **Clipnoir** onto **Applications**.
3. **Open it the first time.** Open Clipnoir from Applications. macOS shows **"Clipnoir" Not Opened**. Click **Done**, then:
   1. Open **System Settings › Privacy & Security**.
   2. Scroll down to **Security**, where it says Clipnoir was blocked, and click **Open Anyway**.
   3. Confirm with Touch ID or your password, then click **Open**.

   <img src="docs/media/gatekeeper-not-opened.png" width="260" alt="The macOS alert “Clipnoir” Not Opened. It says Apple could not verify “Clipnoir” is free of malware, and has Move to Trash and Done buttons.">

   <img src="docs/media/gatekeeper-open-anyway.png" width="480" alt="The Security section of System Settings › Privacy & Security. It says “Clipnoir” was blocked to protect your Mac, next to an Open Anyway button.">

   You only do this once. Updates installed from inside Clipnoir skip it (see [Updating](#updating)).

4. **Turn on auto-paste.** The welcome window asks for **Accessibility** access. Clipnoir needs it only to press ⌘V for you. It doesn't read your screen or your keystrokes. If you skip this step, Clipnoir copies the item instead, and you paste it yourself.

<details>
<summary>Why does macOS block it?</summary>

Apple only lets apps through without these steps if they're notarized, which requires a paid Apple Developer membership. Clipnoir is a free project without one, so it is signed with the maintainer's own certificate instead.

The signature still proves that every update comes from the same source. Clipnoir checks it before installing anything.

If you'd rather not trust a download, [build it from source](#build-from-source).

To check the download, compare its SHA-256 with the one in the release notes:

```sh
shasum -a 256 ~/Downloads/Clipnoir.dmg
```
</details>

## Updating

1. **Turn on update checks.** Use the welcome window, or **Settings › General**. Clipnoir then asks GitHub for the latest version once a day.
2. **When an update is found,** the menu shows **Update Available**, and Settings › General shows an **Update to …** button. Choose either one, then **Install and Relaunch**.
3. **Clipnoir installs it.** It downloads the update, checks that it's signed by the same developer, replaces itself and opens again.

After each update, macOS asks once for your login password so that Clipnoir can use its key in the Keychain. Enter it and choose **Always Allow**. It won't ask again until the next update.

This happens because Clipnoir isn't signed with a paid Apple Developer ID. Without one, the Keychain ties **Always Allow** to one exact build. Your history, pins and Accessibility permission carry over without asking.

## Using Clipnoir

### Global shortcuts

You can change every shortcut in **Settings › General**.

| Shortcut | Action |
|---|---|
| ⇧⌘C | Open the panel. If another app already uses it, Clipnoir uses ⌥⇧⌘V and tells you. |
| ⌃⇧⌘C | Turn share mode on or off |
| (not set) | Pause or resume capture |
| (not set) | Ignore the next copy |

You can also use the menu bar icon:
- **⌥-click** pauses or resumes capture.
- **⌥⇧-click** ignores the next copy.
- **Its colour shows the state:**
  - amber means share mode is on;
  - dimmed means capture is paused;
  - dimmed amber means both are on.

### In the panel

| Key | Action |
|---|---|
| Type | Search, including Thai |
| ↑ ↓ | Move the selection |
| Return or click | Paste into the app you were using |
| ⌘Return or ⌘-click | Copy only |
| ⇧Return | Paste as plain text |
| ⌘1 … ⌘9 | Paste a pinned item |
| Tab / ⇧Tab | Filter: All, Text, Images, Files, Secrets |
| ⌥P | Pin or unpin |
| ⌥R | Name an item, which also pins it |
| ⌥S | Mark or unmark as secret |
| ⌘Y | Reveal a secret, or peek at one item in share mode |
| ⌥⌫ | Delete. A pinned item needs ⌥⌫ twice. |
| Esc | Clear the search, then close |

Right-click any item to see all of these in a menu.

### Secrets

An item becomes a secret when:
- it comes from a password manager. Clipnoir respects the "concealed" marker that password managers put on the clipboard;
- it comes from an app on your **always secret** list. Passwords and Keychain Access are on it by default;
- you press **⌥S**;
- it matches a known secret format:
  - OpenAI and Anthropic API keys;
  - GitHub tokens;
  - AWS access key IDs;
  - JWTs;
  - PEM private keys;
  - database URLs with a password;
  - `.env` lines such as `API_KEY=…`.

A secret's text is never shown in the list and never searched; search finds secrets by name or app only. When Clipnoir pastes a secret, it puts your previous clipboard back half a second later. When it only copies a secret, it clears the clipboard after 60 seconds.

### Screen sharing

- **Share one window, not the whole screen,** when you can.
- **Clipnoir's windows are left out of screen capture.** Apple doesn't guarantee this, so each release is tested on the current macOS, and the result goes in the release notes.
- **The Touch ID prompt does show up in a share.** macOS draws it, so Clipnoir can't hide it. It only says that Clipnoir wants to reveal or paste a secret, never which one or what it says.
- **Mirrored displays, AirPlay and projectors** show your real screen, so capture hiding can't help there. Turn on **share mode** before you present.

## Language

Clipnoir is in English and Thai, and it follows your Mac's language. To choose a language for Clipnoir alone, open **System Settings › General › Language & Region**, add Clipnoir under **Applications**, and pick a language. Then quit and reopen Clipnoir.

## Privacy

- **Where your history lives:** `~/Library/Application Support/Clipnoir/`, encrypted. The key is in your login Keychain and works only on this Mac.
- **Moving to another Mac:** a backup restored there can't decrypt the old history. Your history stays with the Mac it was copied on.
- **What Clipnoir skips:**
  - copies made while capture is paused;
  - anything an app marks as temporary;
  - items over 100 MB;
  - copies from password managers, if you turn off **Keep copies from password managers**.
- **What stays on your Mac:** nothing about your content is logged or sent anywhere. **Copy Diagnostics** in Settings gives versions, settings and counts only.

## Troubleshooting

<details>
<summary>Auto-paste stopped working</summary>

This happens after switching between a copy you built yourself and a downloaded release, because they have different signatures. Open **System Settings › Privacy & Security › Accessibility**, select Clipnoir, remove it with **−**, then turn auto-paste on again from Clipnoir.
</details>

<details>
<summary>macOS asks for my password after an update</summary>

Enter your login password and choose **Always Allow**. See [Updating](#updating).
</details>

<details>
<summary>"History Unavailable"</summary>

Clipnoir couldn't unlock your saved history.
- **If macOS denied access to the key for a moment,** for example while the screen was locked, Clipnoir tries again by itself.
- **If the key is gone,** for example after restoring onto another Mac, the history can't be read. **Reset History…** starts fresh. It asks twice, because it can't be undone.
</details>

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`) on macOS 26.

```sh
git clone https://github.com/yoswiroon/clipnoir.git
cd clipnoir
make install   # builds and copies Clipnoir.app to /Applications
make test      # runs the tests
```

- **Signing:** a build you make yourself is ad-hoc signed, so macOS doesn't block it.
- **Rebuilding often:** macOS forgets the Accessibility permission after each rebuild. To keep it, create your own signing identity once with `scripts/signing-cert.sh create`. It doesn't need to match the release certificate.

## Uninstall

**With a copy of this repository:** quit Clipnoir from its menu, then run `make uninstall`.
- It removes the app, your history including pins, its key in the Keychain, its settings, the login item and the Accessibility entry.
- It lists what it will remove and asks before deleting anything.
- To see the list without deleting anything, run `scripts/uninstall.sh --dry-run`.

**By hand:**
1. Quit Clipnoir from its menu.
2. Move **Clipnoir** from Applications to the Trash.
3. Delete `~/Library/Application Support/Clipnoir/`.
4. In **Keychain Access**, search for `clipnoir` and delete what it finds.
5. Delete its settings. In Terminal, run `defaults delete io.github.yoswiroon.clipnoir`.
6. Remove Clipnoir from **System Settings › Privacy & Security › Accessibility**, and from **General › Login Items & Extensions** if it's still listed.

## Contributing and security

- **Bugs and ideas:** open an [issue](https://github.com/yoswiroon/clipnoir/issues). See [CONTRIBUTING.md](CONTRIBUTING.md).
- **Security problems:** report them privately. See [SECURITY.md](SECURITY.md), which also lists what Clipnoir does not protect against.

## Support

Clipnoir is free. If it's useful to you, you can sponsor its development on GitHub.

<a href="https://github.com/sponsors/yoswiroon"><img src="https://img.shields.io/badge/Sponsor%20Clipnoir-30363e?style=for-the-badge&logo=githubsponsors&logoColor=ea4aaa" alt="Sponsor Clipnoir on GitHub"></a>

## License

[MIT](LICENSE).

Some secret-detection rules are adapted from [gitleaks](https://github.com/gitleaks/gitleaks) (MIT). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
