# Contributing to Clipnoir

Thanks for helping. Bug reports, ideas and pull requests are all welcome.

## Reporting a bug

Open an [issue](https://github.com/yoswiroon/clipnoir/issues) with:
- the Clipnoir version (Settings › General) and the macOS version;
- Apple silicon or Intel;
- the steps, what you expected and what happened instead.

**Copy Diagnostics** (Settings › History & Data) gives versions, settings and counts. It never includes clipboard content, so it's safe to paste into an issue.

**Never paste real secrets or real clipboard content** into an issue or a screenshot. Use made-up values.

Security problems go through private reporting instead. See [SECURITY.md](SECURITY.md).

## Before a big change

Open an issue first, so we can agree on the behaviour before you write the code. [`docs/SPEC.md`](docs/SPEC.md) describes what Clipnoir does and why. Some features are left out on purpose, and its non-goals list them.

## Build and test

You need macOS 26 and the Xcode Command Line Tools (`xcode-select --install`). Xcode works too.

| Command | What it does |
|---|---|
| `make build` | Debug build |
| `make test` | Runs the tests (Swift Testing) |
| `make app` | Release build at `build/Clipnoir.app` |
| `make run` | Builds and opens `build/Clipnoir.app` |
| `make install` | Builds and copies Clipnoir to `/Applications` |
| `make uninstall` | Removes Clipnoir and all its data, after asking |

- **Your history:** a build uses the same history and key as an installed Clipnoir. Quit the installed copy before you run a build.
- **Signing:** without a signing identity, builds are ad-hoc signed, and macOS forgets the Accessibility permission after every rebuild. Run `scripts/signing-cert.sh create` once to make your own identity, and the build scripts use it.

## Rules for code

- **No third-party dependencies.** Only system frameworks: AppKit, SwiftUI, CryptoKit, Security, LocalAuthentication, ServiceManagement, Carbon and the system SQLite. Credit any borrowed snippet in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Never log, print or store clipboard content in plain text.** That covers logs, diagnostics, test output and error messages. Use `Logger` with `privacy: .private` for anything from the clipboard. Numbers and timings may be `.public`.
- **Never put clipboard content in a window title.**
- **No network code** beyond the update check and the update download.
- **`ClipnoirCore` doesn't import AppKit or SwiftUI,** so it stays unit-testable.
- **Swift 6 language mode** with strict concurrency. UI code is `@MainActor`.
- **Panel shortcuts use physical key codes** (`kVK_*`), so they work with any keyboard layout, Thai included.

## Changing behaviour

- **Update `docs/SPEC.md`** in the same pull request as the code.
- **UI changes follow [`DESIGN.md`](DESIGN.md)** and the mocks in `design/mocks/`.

## Secret-detection rules

The rules live in `Sources/ClipnoirCore/SecretPatterns.swift`, with tests in `Tests/ClipnoirCoreTests/SecretPolicyTests.swift`.

- **Every rule needs tests:** text it must match, and text it must not match, including at least one realistic near miss.
- **Precision over coverage.** A false alarm masks something the user needs to read. No entropy or length guesses.
- **Text only.** Images and files are never pattern-detected.
- **No personal-data patterns.** Card numbers and national ID numbers are left out on purpose (see SPEC §6).
- **Fake values only** in tests, never a real key, not even a revoked one.
- **Credit gitleaks** in THIRD_PARTY_NOTICES.md if you adapt one of its rules.

## Text and translations

- **Every UI string is in English and Thai:** `Sources/Clipnoir/Resources/en.lproj` and `th.lproj`. The tests check that both have the same keys.
- **If you don't read Thai,** add your best attempt and say so in the pull request, so a Thai reader can check it.
- **Capitalization:** title-style for commands (menu items, buttons, window titles), sentence-style for everything else. `DESIGN.md` has the details.

## Pull requests

- **One topic per pull request.**
- **CI** runs `make test` and `make app` on macOS 26. Changes that touch only docs skip it.
- **Say what you checked by hand,** such as pasting, permissions, Touch ID or screen sharing. CI can't test those.

## License

Clipnoir is [MIT](LICENSE). By sending a pull request, you agree that your contribution is licensed under the same terms. There is no CLA.
