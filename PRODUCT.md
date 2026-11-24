# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

## Users

General Mac users who want a clipboard history. They are not only developers. Many of them share their screen in meetings (Teams, Zoom, Meet) and copy passwords, codes, tokens or private text during the day. Secondary audiences: the maintainer, who uses it daily, and people on GitHub comparing it with Maccy and similar apps.

## Product Purpose

Clipnoir keeps a fast, local, encrypted history of what you copy (text, images, files), with pins and labels, and keeps secrets out of plain view: masked in the list and invisible to screen capture. Success means people open their clipboard history in the middle of a screen share without worrying about what viewers see, and it feels as fast as Maccy.

## Positioning

Usable during a screen share. You see your own history; the people watching don't. The panel is excluded from screen capture, and share mode masks content inside the app for the cases capture exclusion can't cover (mirrored displays, AirPlay, projectors). Maccy, SafetyClip and ClipVault don't offer this. Free and open source (MIT), no account, and no network use except an optional, anonymous update check that you agree to at first run.

## Operating Context

- Opened with a global hotkey (⇧⌘C; ⌥⇧⌘V in development builds) as a floating panel over whatever app the user is in. That app stays frontmost, and Enter pastes into it. Most visits last a few seconds and use only the keyboard.
- Often opened while a meeting app is sharing the screen: viewers can see the screen but not the panel.
- Lives in the menu bar with no Dock icon. Other windows: Settings and a first-run window that asks for Accessibility permission.
- Used in English and Thai, including with the Thai keyboard layout.

## Capabilities and Constraints

- Native macOS 26+ app: AppKit panel and menu bar, SwiftUI Settings and first-run window. Apple's macOS Human Interface Guidelines govern structure and controls; iOS touch rules do not apply. No third-party dependencies.
- Panel, about 720 × 460: a list (Pinned section, then history) and a preview pane. The search field is focused on open; a type filter cycles All / Text / Images / Files / Secrets. The full keyboard map is in `docs/SPEC.md` §8.
- Secrets appear as `•••• · N characters`. Reveal needs Touch ID and lasts 5 seconds. Unpinned secrets expire after 24 hours.
- Share mode turns every text preview into dots, blurs images and hides the preview pane. Labels, app names and times stay visible.
- Menu bar icon: monochrome template with three states: normal, share mode, paused; with share mode and paused both on, the amber share glyph is dimmed like paused.
- Must honor light and dark appearance, Reduce Transparency, Reduce Motion and Increase Contrast.
- Behavior details live in `docs/SPEC.md`, the source of truth.

## Brand Commitments

- Name: **Clipnoir**. Logo (2026-11-17): a C whose stroke turns into dots, with a noir-amber app icon. Kit and usage rules are in `design/logo/kit/` (`GUIDE.md`).
- Voice: short, polite and plain, like Apple's own apps. Say what happened and what to do next. No jokes. Same tone in English and Thai.

## Evidence on Hand

- M0 measurements on the real machine (`docs/SPEC.md` §18): panel shown in 7–31 ms; Enter to paste in 15–27 ms, password fields included; `screencapture` saw 0 % of the panel on macOS 26.6.2.
- No users, downloads, testimonials or press yet; never invent any. Zoom, Meet and Teams capture checks have not been done yet.

## Product Principles

1. The owner sees everything; the audience sees nothing. Protection never gets in the owner's way.
2. Instant or invisible: opening, searching and pasting must feel immediate.
3. Behave like part of macOS: system controls, shortcuts and accessibility settings.
4. Be honest about limits. Say plainly what isn't protected and never overclaim.
5. Local and quiet: no account, nothing logged, and no network without consent (the only network use is the optional update check and an update download the user starts).

## Accessibility & Inclusion

VoiceOver labels on everything; every action reachable from the keyboard; Reduce Transparency, Reduce Motion and Increase Contrast honored; full Thai localization and correct behavior with the Thai keyboard layout.
