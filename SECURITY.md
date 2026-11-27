# Security policy

## Reporting a vulnerability

Please report security problems privately, through GitHub's private vulnerability reporting:

1. Open the [Security tab](https://github.com/yoswiroon/clipnoir/security) of this repository.
2. Click **Report a vulnerability**.

Please don't open a public issue for a security problem.

Include what you can:
- the Clipnoir version (Settings › General) and the macOS version;
- the steps to reproduce;
- what an attacker gains.

**Never send real secrets or real clipboard content.** Use made-up values in your steps and screenshots.

You'll get a reply in the private report. When a fix is released, the advisory is published with it.

## Supported versions

Only the latest release gets security fixes. Update from inside Clipnoir (see the [README](README.md#updating)), or download the [latest release](https://github.com/yoswiroon/clipnoir/releases/latest).

## What Clipnoir protects

- **History at rest.** Every item is encrypted with AES-256-GCM. The data key is wrapped by a Secure Enclave key, where the Mac has one, and kept in the login Keychain for this device only. A copy of the history on another Mac or in a backup can't be decrypted without that key.
- **Secrets in the list.** Secrets are shown masked and are never searched. Their text isn't kept in memory for the list. Revealing one takes Touch ID or the login password, and it hides itself again after 5 seconds.
- **Screen capture.** Clipnoir's windows ask macOS to leave them out of screenshots, screen recordings and screen sharing. Window titles never contain clipboard content. Share mode masks everything on screen for the cases capture hiding can't cover.
- **The clipboard after use.** A secret that Clipnoir puts on the clipboard carries the "concealed" marker. After pasting a secret, Clipnoir puts back your previous clipboard. After only copying one, it clears the clipboard after 60 seconds.
- **Updates.** Clipnoir installs an update only when you choose to. It downloads the release from GitHub over HTTPS, checks that the new app is signed with the same certificate and has the same identifier as the running app, and checks that its version is newer. If any check fails, nothing changes.
- **The network.** Clipnoir goes online only to check for updates, if you allow it, and to download an update you chose. The check is anonymous. Nothing about your content is logged or sent.

## What Clipnoir does not protect against

- **Malware running as your user.** On macOS, every app you run can read the clipboard. Anything you copy is readable by such an app the moment you copy it, before Clipnoir masks it.
- **Mirrored displays, AirPlay mirroring and projectors.** They show your real screen, so capture hiding doesn't apply. Turn on share mode (⌃⇧⌘C) before you present.
- **Changes in macOS.** Apple doesn't guarantee that windows stay out of capture, and a macOS update may change it. Each release notes the result of the capture test on the current macOS. Capture apps can still see that a Clipnoir window exists, with its size and title.
- **The Touch ID prompt.** macOS draws it, so it appears in screen shares and recordings. It says only that Clipnoir wants to reveal or paste a secret, never which one or its content.
- **Someone at your unlocked Mac.** They can open the panel, see items that aren't secrets and paste secrets. To require Touch ID for pasting a secret, turn on **Require Touch ID to paste secrets** in Settings › Privacy.
- **Secrets Clipnoir doesn't recognise.** Pattern detection is built to avoid false alarms, so it covers known formats only. It doesn't detect card numbers, ID numbers or passwords you type yourself. Mark those with ⌥S. Until then they show as normal items.
- **A revealed secret.** While a secret is revealed, anyone who can see your screen, or a camera pointed at it, can read it.
- **A compromised release.** Clipnoir isn't notarized by Apple. Its updates trust the releases in this repository and the maintainer's signing certificate. Someone who controlled both could publish an update that Clipnoir accepts. To check a download yourself, compare its SHA-256 with the release notes, or [build from source](README.md#build-from-source).

## What to report

These are in scope:
- reading history or a secret without the key, Touch ID or the login password;
- clipboard content showing up in logs, diagnostics, window titles, VoiceOver output or anywhere else it shouldn't;
- a Clipnoir window showing up in a screenshot or a screen share while capture hiding is on;
- getting Clipnoir to install an app that isn't signed by the maintainer, or an older version;
- any network request beyond the update check and the update download.

The limits in the section above are known. They aren't vulnerabilities, but tell us if you see a way to narrow one.
