---
version: 1
slug: "design-mocks-first-run-html"
primary_target: "design/mocks/first-run.html"
related_targets: []
---

# Clipnoir first-run window (design mock)

- **Mode:** Operate (onboarding inside a utility). Native macOS 26 SwiftUI window, mocked in HTML before it is built.
- **Audience and job:**
  - A general Mac user has just opened Clipnoir for the first time, after downloading it from GitHub and passing Gatekeeper's Open Anyway.
  - It is a menu bar app with no Dock icon, so without this window they would see nothing.
  - They need to learn where it lives and its one shortcut, decide on the Accessibility permission, and reach the first "aha": pressing ⇧⌘C and seeing their history.
- **Structure (user, 2026-11-18):** three short steps:
  1. **Welcome:**
     - one plain sentence about what Clipnoir does;
     - a small menu bar illustration pointing at the Clipnoir glyph;
     - ⇧⌘C as keycaps.
  2. **Accessibility:**
     - why it is needed: Return pastes into the app you're using;
     - what happens without it: copy-only, you press ⌘V yourself;
     - the honest scope: Clipnoir only uses it to press ⌘V for you, and does not read the screen or keystrokes;
     - an "Open System Settings" button (Privacy & Security → Accessibility);
     - live status that flips to granted on its own;
     - "Not now" to skip;
     - a troubleshooting state for "turned on but still not granted": select Clipnoir in the list, click −, then turn it on again. This is a real M0 finding (SPEC §18).
  3. **Ready:**
     - "Copy anything, then press ⇧⌘C". The window notices the first panel open.
     - Share mode ⌃⇧⌘C with an amber mark, because share mode is named here.
     - "Open at login", checked by default (user-approved), visible and removable.
     - A copy-only note if step 2 was skipped.
     - A "Start using Clipnoir" button that closes the window.
- **Window:**
  - small, fixed, centred;
  - the noir-amber app icon at the top;
  - step progress as text ("Step 1 of 3"), never dots, because dots mean secrets in this brand;
  - Back/Continue at the bottom trailing, with the default button trailing;
  - excluded from capture like every Clipnoir window.
- **States to mock:** step 1; step 2 waiting; step 2 granted; step 2 troubleshooting; step 3; step 3 after skipping. Each in light and dark, Thai and English, with the Reduce Transparency / Increase Contrast / Reduce Motion toggles.
- **Constraints:**
  - `docs/SPEC.md` §7, §8, §9, §12, §18;
  - DESIGN.md: the Frosted Pane system including the Settings components (keycaps, push buttons, switch, inline warning, app tile), accent = selection/focus/default button only, amber = share mode only, warnings carry no hue, 8 pt module, Thai Clearance;
  - PRODUCT.md voice: short, polite, Apple-like, honest about limits, no marketing;
  - logo rules in `design/logo/kit/GUIDE.md`: never rotate or animate the glyph as a loop.
- **Content:** synthetic. No invented claims or user counts.

## Direction contract

THESIS: Three calm steps that get a new user from "where did it go?" to their first ⇧⌘C, and that are honest about the one permission they ask for. The refusal: no carousel of feature marketing, no confetti, no fear-selling about security.

OWN-WORLD: The established Frosted Pane system as recorded in DESIGN.md (including the Settings section): system materials, SF Pro and the system Thai face, the noir-amber app icon, keycaps, native push buttons, switch and checkbox, the cool neutral ramp, the accent only for focus and the default button, amber only beside share mode, and the 8 pt module.

STORY: The user opens Clipnoir from Applications and a small window greets them. They see the glyph in their menu bar and the ⇧⌘C keycaps. They grant Accessibility and watch the status turn to granted by itself; or they skip, knowing what that costs. Then they copy something, press ⇧⌘C, and the panel opens with it.

FIRST VIEWPORT: Step 2 (Accessibility, waiting). App icon at the top. "Step 2 of 3". A short title. Two lines on why the permission is needed and its honest scope. A status row reading "Waiting for permission…". The "Open System Settings" default button, and "Not now" as a secondary button.

FORM: Code-led extension of the established world; seed: none (pinned). The world comes from the user's "ทำต่อได้เลย" continuing the same system. The structure comes from "3 ขั้นสั้นๆ (แนะนำ)", "มี (แนะนำ)" for the troubleshooting state, and "ถูกต้อง เริ่มได้ (แนะนำ)" for this plan, all on 2026-11-18. Signature interaction: the live permission status, which goes from waiting to granted on its own after the user flips the switch in System Settings, with a short check mark and no confetti. Under Reduce Motion it is an instant swap.

FINISH: unreviewed and undocumented is unfinished. This build ends with screenshots of every state, the finish review and its verdict, and a DESIGN.md first-run section.
