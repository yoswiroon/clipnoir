---
version: 1
slug: "design-mocks-settings-html"
primary_target: "design/mocks/settings.html"
related_targets: []
---

# Clipnoir Settings window (design mock)

- **Mode:** Operate. Native macOS 26 SwiftUI Settings window, mocked in HTML before it is built.
- **Audience and job:** a general Mac user (often someone who shares their screen in meetings) opens Settings from the menu (⌘,), changes one thing, and leaves. Visits are short and rare. The Privacy tab must make the protection model clear and honest at a glance: what is hidden, from whom, and where it does not reach.
- **Structure (user, 2026-11-18):** three toolbar tabs: General · Privacy · History & Data (Thai: ทั่วไป · ความเป็นส่วนตัว · ประวัติและข้อมูล). Changes apply immediately, with no Save button. The window title follows the tab. The window is excluded from screen capture like every Clipnoir window.
- **General:**
  - four shortcut recorders: Open Clipnoir ⇧⌘C, Share mode ⌃⇧⌘C, Pause/resume (unset), Ignore next copy (unset);
  - Launch at login;
  - Panel position: at pointer or centre of screen;
  - an Auto-paste status row (Accessibility granted, or not granted with an Open System Settings button);
  - Check for updates automatically (off), noting that it and an update download the user chooses are the only network use, plus the version.
- **Privacy:**
  - Screen sharing group:
    - Hide Clipnoir windows from screen capture (on), with an inline warning when off;
    - share mode explained, with its shortcut;
    - an honest limit: capture exclusion does not cover mirrored displays, AirPlay or projectors, so use share mode there.
  - Secrets group:
    - Detect secrets automatically (on), with a way to see what is detected;
    - Always-secret apps list (add/remove, empty state);
    - unpinned secrets expire after 1 h · 8 h · 24 h (default) · 7 days · Never, where Never notes that secrets stay until you delete them;
    - Require Touch ID to paste secrets (off), which on a Mac without Touch ID reads as the login password.
- **History & Data:**
  - Keep up to 200 · 500 (default) · 1,000 · 2,000 items (pins don't count, 1 GB total);
  - storage used, with counts and Show in Finder;
  - Clear history… (keeps pins, confirm sheet);
  - Copy diagnostics (never includes clipboard content);
  - Delete everything… (including pins, destructive confirm sheet).
- **States:** recording a shortcut and a shortcut conflict, Accessibility not granted, no Touch ID, capture hiding turned off, both confirm sheets, empty always-secret list; light and dark, Thai and English, Reduce Transparency and Increase Contrast.
- **Constraints:**
  - `docs/SPEC.md` §6, §7, §10, §11, §12 and `DESIGN.md` (neutral ramp, accent = selection/focus only, amber = share mode only, 8 pt module, Thai clearance, native controls).
  - PRODUCT.md voice: short, polite, Apple-like; honest about limits.
  - Must not look like a web page or a dark "hacker" tool, and Thai must stay legible.
- **Content:** synthetic and labelled: example app names, sizes and counts. No real data.

## Direction contract

THESIS: A Settings window that reads as part of macOS, where the Privacy tab says plainly what Clipnoir hides, from whom, and where it stops. The refusal: no dashboard of shields and padlocks, and no marketing inside settings.

OWN-WORLD: The established Frosted Pane system (DESIGN.md): system materials, SF Pro and the system Thai face, native toolbar tabs, grouped form sections on paper over the base fill, the cool 11-step neutral ramp, the system accent for selection and focus only, amber only where share mode itself is named, and an 8 pt module.

STORY: The owner opens Settings mid-week to add 1Password to the always-secret list or to change the expiry, finds the row in one glance, flips it, and closes the window. Before an important meeting they read the Screen sharing group and know exactly what viewers can and cannot see.

FIRST VIEWPORT: The Privacy tab. The toolbar shows three tabs with icons and the selected one highlighted. Below it are grouped sections: Screen sharing (the capture toggle on, a two-line share-mode explanation with its ⌃⇧⌘C shortcut, and the honest-limit note), then Secrets (detect toggle, always-secret apps list, expiry menu, Touch ID toggle). The window is fixed width and its height fits the content.

FORM: Code-led extension of the established world; seed: none (pinned). No concept round. The world is fixed by the user's request to continue Settings in the same system ("ไปต่อหน้า Settings", after the approved Frosted Pane mocks). The composition is fixed by platform convention plus the user's choices: "3 แท็บ (แนะนำ)" for the tabs, and "ถูกต้อง เริ่มได้" approving the written plan, both on 2026-11-18. Signature interaction: the shortcut recorder, which shows "Type a shortcut…" while recording, shows the combination as keycaps when done, and on a conflict names the owner inline ("Already used by Spotlight") without accepting it.

FINISH: unreviewed and undocumented is unfinished. This build ends with screenshots of every state, the finish review and its verdict, and a DESIGN.md Settings section.
