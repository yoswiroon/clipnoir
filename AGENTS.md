# Clipnoir — engineering rules (for every agent)

Native macOS clipboard manager that hides secrets from screen shares.
**`docs/SPEC.md` is the source of truth.** Read the sections your task cites before writing code. If the spec and a task brief disagree, stop and report it — don't guess.
For any UI work, also follow **`DESIGN.md`** (visual system: tokens, components, rules) and match the approved mocks in `design/mocks/`.

## How work arrives
- Tasks come as briefs in `.handoff/<id>.md` (written by the lead agent, Claude Code). Do exactly the brief's scope; note anything else you notice under "Follow-ups" in your report instead of doing it.
- **Do not commit, push, or create branches.** The lead reviews the diff and commits.
- **Do not install software, add packages, or download code.** Zero third-party dependencies.
- **Do not touch signing identities, the Keychain, TCC/privacy settings, or anything outside this repo.** Signing, granting permissions and launching the GUI app for manual checks are done by the lead/user.
- End with a report in this shape:
  ```
  ## Done
  ## Files changed
  ## How I verified (commands + results)
  ## Not verified / needs the lead (e.g. signing, permissions, GUI checks)
  ## Follow-ups
  ```

## Hard rules
- System frameworks only (AppKit, SwiftUI, CryptoKit, Security, LocalAuthentication, ServiceManagement, Carbon, libsqlite3). Borrowed snippets (e.g. gitleaks regexes) must be credited in `THIRD_PARTY_NOTICES`.
- **Never log, print, or persist clipboard content in plain text** — not in logs, diagnostics, test output, or error messages. Use `Logger` and keep content `privacy: .private`; numbers/timings may be `.public`.
- **No network code** except the opt-in update check (M4+).
- Images and files are **never** pattern-detected as secrets. They become secrets only by an explicit signal: the source's concealed marker, an always-secret app, or the user's ⌥S (SPEC §6).
- Panel shortcuts use **physical key codes** (`kVK_*`), so the Thai layout works.
- Until M3 the open-panel hotkey is **⌥⇧⌘V** (user still runs Maccy on ⇧⌘C).
- `ClipnoirCore` must not import AppKit/SwiftUI so it stays unit-testable.
- Swift 6 language mode, strict concurrency; UI code is `@MainActor`.
- English for code, comments, docs and UI strings (Thai goes in `th.lproj`).
- **No personal email addresses** in any file. Point people to GitHub issues or private vulnerability reporting instead.

## Environment & build notes
- macOS 26, **Command Line Tools only (no Xcode)**, Swift 6.3, **Swift Testing** (no XCTest).
- Build with SwiftPM: `swift build`, `swift test`. Inside a sandboxed agent, SwiftPM's own manifest sandbox may fail — use `--disable-sandbox` there.
- Universal binary: build each arch with `--triple arm64-apple-macosx26.0` / `--triple x86_64-apple-macosx26.0` and combine with `lipo` (multi-`--arch` needs Xcode's build system).
- `make` targets (once they exist): `build`, `app`, `run`, `test`, `install`, `uninstall`, `release`.
- Use `make install` for the daily app in `/Applications`. Use `build/` for testing only.
