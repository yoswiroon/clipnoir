# Releasing Clipnoir

This is the maintainer's runbook. Release builds are made only on the maintainer's Mac, with the `Clipnoir Self-Signed` identity (SPEC §14). CI never signs or publishes anything.

## 1. Check before cutting a release

### Automated
- [ ] CI is green on `main`.
- [ ] `make test` passes locally.
- [ ] `make app`, then `scripts/capture-test.sh` prints `capture_test=pass`. Note the macOS version and build (`sw_vers`) for the release notes (SPEC §7).
- [ ] `scripts/perf.sh --paste` passes every SPEC §13 row.
  - Quit the daily Clipnoir and open a disposable TextEdit document first. Then leave the Mac untouched for about 5 minutes.
  - Keep the table for the release notes.

### By hand (SPEC §15)
Use made-up text and made-up secrets only.

- [ ] **Screen sharing.** In Microsoft Teams, share the whole screen to a second device or a recording. Zoom and Google Meet are optional (SPEC §7); name the apps you tested in the release notes.
  - Open the panel (⇧⌘C) and reveal a test secret (⌘Y).
  - Open Settings and the menu.
  - The viewer must see none of Clipnoir's windows.
- [ ] **Share mode.** With share mode on (⌃⇧⌘C), every preview is dots or blurred, and ⌘Y peeks one item.
- [ ] **Password fields.** In Safari, focus a password field (Secure Input on), open the panel and press Return. The item is pasted.
- [ ] **Thai layout.** Switch the input source to Thai and check that every panel shortcut works:
  - ⇧⌘C, ↑ ↓, Return, ⌘Return, ⇧Return and ⌘1–9;
  - ⌥P, ⌥R, ⌥S, ⌘Y and ⌥⌫;
  - Tab and Esc.
- [ ] **VoiceOver.** The behaviour must match SPEC §12 › Accessibility:
  - Rows are read in visible order.
  - A frosted secret is read as "Secret, N characters".
  - Share mode reads metadata only.
  - The filter and footer notices are announced.
  - ⌘1–3 switch the Settings tabs.
- [ ] **Daily-use items:**
  - Ignore Next Copy, including ⌥⇧-click on the menu bar icon;
  - launch at login after a real log out and log in.

## 2. Cut the release
1. **Version.** Set `CFBundleShortVersionString` in `Resources/Info.plist.template` to `X.Y.Z` (SemVer, SPEC §14).
2. **Changelog.** In `CHANGELOG.md`, rename `[Unreleased]` to `[X.Y.Z] - YYYY-MM-DD`, start a new empty `[Unreleased]`, and update the links at the bottom.
3. **Commit and push.** Commit "Release X.Y.Z", push, and wait for CI.
4. **Build.** Run `make release`. It refuses a dirty tree, an existing output and a wrong signature, and writes `dist/Clipnoir-X.Y.Z.dmg` and its `.sha256`.
   - The first run asks to let the terminal control Finder. Allow it.
5. **Recheck.** Run `scripts/release.sh verify dist/Clipnoir-X.Y.Z.dmg`.
6. **Tag.** The release script never tags.
   ```sh
   git tag -a vX.Y.Z -m "Clipnoir X.Y.Z"
   git push origin vX.Y.Z
   ```
7. **Publish.**
   ```sh
   cp dist/Clipnoir-X.Y.Z.dmg "$TMPDIR/Clipnoir.dmg"
   gh release create vX.Y.Z dist/Clipnoir-X.Y.Z.dmg "$TMPDIR/Clipnoir.dmg" --title "Clipnoir X.Y.Z" --notes-file notes.md
   ```
   - **The release needs both assets.**
     - **`Clipnoir-X.Y.Z.dmg`:** the in-app update looks for exactly this name. The tag may be `vX.Y.Z` or `X.Y.Z`.
     - **`Clipnoir.dmg`:** the same file under a fixed name. The README's download link, `releases/latest/download/Clipnoir.dmg`, needs it, or the link breaks.
     - Say in the notes that the two files are the same, and give one SHA-256 for both.
   - **Publish a normal release,** not a draft or a pre-release. The update check reads `/releases/latest`, which skips both.
   - **The release notes contain:**
     - the changes, from `CHANGELOG.md`;
     - the SHA-256 from the `.sha256` file;
     - the capture-test result with the macOS version and build;
     - the SPEC §13 performance table;
     - a reminder that the first install needs Open Anyway, and that macOS asks once for the login password after an update (Always Allow).

## 3. After publishing
- [ ] **Direct link.** Signed out, `https://github.com/yoswiroon/clipnoir/releases/latest/download/Clipnoir.dmg` downloads this version. Its SHA-256 matches the notes.
- [ ] **Fresh install.** Download the DMG from the release page in a browser and compare its SHA-256. Install it, then check that **Open Anyway** opens it.
- [ ] **In-app update.** From the previous release, use **Install and Relaunch** through the real GitHub path. History and pins carry over, and the Keychain asks once.
- [ ] **Update the daily install** with the in-app update, so that it stays on the release build.

## First public release (once)
1. README media is done: the GIF, the one-minute film and the two Gatekeeper screenshots (macOS 26.6.2, 2026-11-28). The GIF and film come from the Remotion project in `../clipnoir-media`, outside this repository. Retake the screenshots if a macOS update changes the "Not Opened" alert or the Security section of Privacy & Security.
2. Release 1.0.0 (sections 1–2) while the repository is still private, so the README's download link works for the first visitors.
3. Do a clean install on the maintainer's Mac:
   - run `make uninstall` (history and pins are lost);
   - download the DMG from the release page in a browser signed in to GitHub;
   - follow the README's Install steps exactly, and check the "Not Opened" alert against `docs/media/gatekeeper-not-opened.png`.
4. Add the repository topics.
5. Make the repository public. Then:
   - turn on **Private vulnerability reporting** in Settings › Security right away. `SECURITY.md` and the issue form's "Report a security problem" link rely on it;
   - open the README in a private browser window. Check that the GIF and the film play, and that the download link opens the release. The film is a GitHub attachment uploaded while the repository was private.
6. Release a small 1.0.1 and update the 1.0.0 install through GitHub before announcing. The anonymous update check can't see a private repository's releases, so this is the first time that path can run.
7. Add Clipnoir to Featured work on the Sponsors profile, then announce.
