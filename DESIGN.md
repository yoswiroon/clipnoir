---
name: Clipnoir
description: A local clipboard history for macOS that keeps secrets behind frosted glass.
colors:
  neutral-0: "#ffffff"
  neutral-1: "#f3f5f8"
  neutral-2: "#e4e9ef"
  neutral-3: "#d5dce5"
  neutral-4: "#a9b3bf"
  neutral-5: "#7c8794"
  neutral-6: "#5f6b78"
  neutral-7: "#454e59"
  neutral-8: "#30363e"
  neutral-9: "#1c1e22"
  neutral-10: "#101114"
  system-accent-light: "#0068d9"
  system-accent-dark: "#409cff"
  share-amber: "#f2a23a"
  destructive-light: "#b42318"
  destructive-dark: "#ff9991"
  glass-light: "rgb(243 245 248 / 0.78)"
  glass-dark: "rgb(28 30 34 / 0.78)"
  veil-light: "rgb(255 255 255 / 0.48)"
  veil-dark: "rgb(48 54 62 / 0.48)"
  veil-on-selection: "rgb(0 0 0 / 0.18)"
  frost-edge-light: "rgb(255 255 255 / 0.55)"
  frost-edge-dark: "rgb(255 255 255 / 0.12)"
typography:
  title:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "17pt"
    fontWeight: 600
    lineHeight: "28pt"
  alert-title:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "17pt"
    fontWeight: 600
    lineHeight: "24pt"
  section-title:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "13pt"
    fontWeight: 600
    lineHeight: "24pt"
  body:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "13pt"
    fontWeight: 400
    lineHeight: "24pt"
  preview-text:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "12pt"
    fontWeight: 400
    lineHeight: "16pt"
  row-label:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "12pt"
    fontWeight: 600
    lineHeight: "24pt"
  callout:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "12pt"
    fontWeight: 400
    lineHeight: "24pt"
  secondary:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "11pt"
    fontWeight: 400
    lineHeight: "24pt"
  mask-label:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "11pt"
    fontWeight: 600
    lineHeight: "24pt"
  code:
    fontFamily: "SF Mono, Menlo, monospace"
    fontSize: "12pt"
    fontWeight: 400
    lineHeight: "28pt"
rounded:
  mark: "2pt"
  frost: "4pt"
  menu-item: "4pt"
  keycap: "4pt"
  list: "4pt"
  segment-thumb: "5pt"
  button: "6pt"
  app-badge: "6pt"
  segmented: "7pt"
  row: "8pt"
  menu: "8pt"
  tab: "8pt"
  group: "8pt"
  search: "10pt"
  switch: "8pt"
  app-tile: "12pt"
  panel: "16pt"
spacing:
  xs: "4pt"
  sm: "8pt"
  md: "16pt"
  lg: "24pt"
  xl: "32pt"
components:
  panel:
    backgroundColor: "{colors.glass-light}"
    rounded: "{rounded.panel}"
    width: "720pt"
    height: "600pt"
  list-column:
    width: "304pt"
    padding: "8pt"
  search-field:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    rounded: "{rounded.search}"
    height: "32pt"
    padding: "0 8pt"
  segmented-filter:
    backgroundColor: "{colors.neutral-3}"
    typography: "{typography.secondary}"
    rounded: "{rounded.segmented}"
    height: "24pt"
    padding: "2pt"
  row:
    textColor: "{colors.neutral-9}"
    rounded: "{rounded.row}"
    height: "24pt pinned, 28pt history"
    padding: "0 8pt"
  row-selected:
    backgroundColor: "{colors.system-accent-light}"
    textColor: "{colors.neutral-0}"
    rounded: "{rounded.row}"
    height: "24pt pinned, 28pt history"
  section-header:
    textColor: "{colors.neutral-7}"
    typography: "{typography.mask-label}"
    height: "24pt"
    padding: "0 8pt"
  frost-inline:
    backgroundColor: "{colors.veil-light}"
    textColor: "{colors.neutral-9}"
    typography: "{typography.mask-label}"
    rounded: "{rounded.frost}"
    height: "20pt pinned, 24pt history"
    padding: "0 4pt"
  preview-header:
    textColor: "{colors.neutral-7}"
    typography: "{typography.secondary}"
    height: "40pt"
    padding: "8pt 16pt"
  preview-content:
    typography: "{typography.preview-text}"
    padding: "16pt"
  footer:
    textColor: "{colors.neutral-7}"
    typography: "{typography.secondary}"
    height: "32pt"
    padding: "0 16pt"
  share-strip:
    backgroundColor: "{colors.share-amber}"
    textColor: "{colors.neutral-10}"
    typography: "{typography.row-label}"
    height: "28pt"
    padding: "0 16pt"
  permission-banner:
    backgroundColor: "{colors.neutral-1}"
    typography: "{typography.secondary}"
    height: "32pt"
    padding: "0 12pt"
  button:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    rounded: "{rounded.button}"
    height: "24pt"
    padding: "0 8pt"
  menu:
    backgroundColor: "{colors.glass-light}"
    rounded: "{rounded.menu}"
    width: "280pt"
    padding: "4pt"
  menu-item:
    rounded: "{rounded.menu-item}"
    height: "28pt"
    padding: "0 8pt"
  menu-item-highlighted:
    backgroundColor: "{colors.system-accent-light}"
    textColor: "{colors.neutral-0}"
    rounded: "{rounded.menu-item}"
    height: "28pt"
  button-default:
    backgroundColor: "{colors.system-accent-light}"
    textColor: "{colors.neutral-0}"
    rounded: "{rounded.button}"
    height: "24pt"
    padding: "0 8pt"
  button-destructive:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.destructive-light}"
    rounded: "{rounded.button}"
    height: "24pt"
    padding: "0 8pt"
  settings-window:
    backgroundColor: "{colors.neutral-1}"
    rounded: "{rounded.panel}"
    width: "592pt"
  settings-titlebar:
    typography: "{typography.section-title}"
    height: "32pt"
  toolbar-tab:
    textColor: "{colors.neutral-7}"
    typography: "{typography.callout}"
    rounded: "{rounded.tab}"
    width: "104pt"
    height: "48pt"
    padding: "0 12pt"
  toolbar-tab-current:
    textColor: "{colors.system-accent-light}"
    typography: "{typography.callout}"
    rounded: "{rounded.tab}"
    width: "104pt"
    height: "48pt"
  form-section-title:
    textColor: "{colors.neutral-9}"
    typography: "{typography.section-title}"
    padding: "0 0 0 8pt"
  form-group:
    backgroundColor: "{colors.neutral-0}"
    rounded: "{rounded.group}"
    padding: "4pt 0"
  form-row:
    textColor: "{colors.neutral-9}"
    typography: "{typography.body}"
    height: "36pt minimum"
    padding: "4pt 12pt"
  form-note:
    textColor: "{colors.neutral-7}"
    typography: "{typography.callout}"
    padding: "0 12pt 8pt"
  switch:
    backgroundColor: "{colors.neutral-5}"
    rounded: "{rounded.switch}"
    width: "36pt"
    height: "16pt"
  switch-on:
    backgroundColor: "{colors.system-accent-light}"
    rounded: "{rounded.switch}"
    width: "36pt"
    height: "16pt"
  popup-button:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    typography: "{typography.callout}"
    rounded: "{rounded.button}"
    height: "28pt"
    padding: "0 32pt 0 8pt"
  shortcut-recorder:
    backgroundColor: "{colors.neutral-1}"
    textColor: "{colors.neutral-7}"
    typography: "{typography.callout}"
    rounded: "{rounded.button}"
    width: "192pt"
    height: "24pt"
  shortcut-recorder-recording:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-7}"
    rounded: "{rounded.button}"
    width: "192pt"
    height: "24pt"
  keycap:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    typography: "{typography.body}"
    rounded: "{rounded.keycap}"
    width: "20pt"
    height: "24pt"
  app-list:
    backgroundColor: "{colors.neutral-1}"
    rounded: "{rounded.list}"
  app-list-row:
    typography: "{typography.body}"
    height: "32pt"
    padding: "4pt 8pt"
  app-list-tools:
    backgroundColor: "{colors.neutral-1}"
    height: "28pt"
  inline-warning:
    textColor: "{colors.neutral-9}"
    typography: "{typography.callout}"
    padding: "0 16pt 8pt"
  sheet:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    rounded: "{rounded.panel}"
    width: "464pt"
    padding: "24pt"
  alert-app-tile:
    backgroundColor: "{colors.neutral-10}"
    textColor: "{colors.neutral-0}"
    rounded: "{rounded.app-tile}"
    size: "48pt"
  alert-app-badge:
    backgroundColor: "{colors.neutral-10}"
    textColor: "{colors.neutral-0}"
    rounded: "{rounded.app-badge}"
    size: "24pt"
  first-run-window:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    rounded: "{rounded.panel}"
    width: "504pt"
    height: "528pt"
    padding: "24pt 32pt"
  first-run-titlebar:
    backgroundColor: "{colors.glass-light}"
    typography: "{typography.section-title}"
    height: "32pt"
  first-run-app-icon:
    size: "64pt"
  first-run-step-title:
    textColor: "{colors.neutral-9}"
    typography: "{typography.title}"
  first-run-footer:
    padding: "24pt 0 0"
  step-label:
    textColor: "{colors.neutral-7}"
    typography: "{typography.secondary}"
  first-run-button:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    rounded: "{rounded.button}"
    height: "28pt"
    padding: "0 8pt"
  first-run-button-default:
    backgroundColor: "{colors.system-accent-light}"
    textColor: "{colors.neutral-0}"
    rounded: "{rounded.button}"
    height: "28pt"
    padding: "0 8pt"
  permission-status:
    textColor: "{colors.neutral-9}"
    typography: "{typography.body}"
    height: "40pt"
    padding: "8pt"
  settings-path:
    textColor: "{colors.neutral-7}"
    typography: "{typography.secondary}"
  menu-bar-illustration:
    backgroundColor: "{colors.neutral-0}"
    textColor: "{colors.neutral-9}"
    rounded: "{rounded.button}"
    height: "40pt"
    padding: "8pt 16pt"
  share-mode-glyph:
    textColor: "{colors.share-amber}"
    size: "16pt"
  login-checkbox:
    backgroundColor: "{colors.system-accent-light}"
    size: "14pt"
---

# Design System: Clipnoir

<!-- Derived from the shipped mocks design/mocks/panel.html, design/mocks/menubar.html (HTML stand-ins for AppKit UI) and design/mocks/settings.html (HTML stand-in for the SwiftUI Settings window; Settings section merged 2026-11-18) and design/mocks/first-run.html (HTML stand-in for the SwiftUI first-run window; First-run section merged 2026-11-18). Values are in pt; the mocks express them as CSS px at 1:1. All mock content is synthetic. -->

## Overview

**Creative North Star: "The Frosted Pane"**

Secrets sit behind frosted glass: you can tell something is there, you cannot read it. Clipnoir is a macOS 26 Liquid Glass panel built on system materials, and it should read as part of macOS rather than as a web page or a dark "hacker" tool. Everything ordinary is the system: SF Pro, the system Thai face, the system accent, native controls, native selection. The one invented material is the frost, a white veil (graphite in dark) with a 1 pt light edge laid over blurred decoy glyphs. It is never laid over the real text, so nothing secret is ever rendered beneath it.

The panel uses 24 pt pinned rows and 28 pt history rows with 11 to 13 pt type, on an 8 pt module with 4 pt steps inside controls. Most visits last a few seconds and are keyboard only, so the panel shows exactly enough per row to recognise an item (app icon, label or first line, relative time) and moves everything else (full app name, size) into the preview header.

Color is almost absent. One 11-step cool neutral ramp serves both appearances; the system accent means selection and focus; amber means share mode. Nothing else carries hue except app icons and the destructive red, which appears only as the text of a destructive button.

**Key Characteristics:**
- System materials, system fonts, native controls; the frost is the only custom surface.
- Frost over decoy glyphs, never over real content.
- Two signal colors with one job each: accent for selection and focus, amber for share mode; destructive red only on destructive button text.
- On the 8 pt module, the footer is 32 pt, the share strip is 28 pt, and the left column is 304 pt. Settings is 592 pt wide with form rows at least 36 pt tall. The first-run window is 504 × 528 pt.
- The ⌘Y defrost wipe is the signature motion; the shortcut recorder is the Settings window's signature interaction; the live permission status is the first-run window's.
- Thai is a first-class script: line heights are set so tone marks and vowels never clip.

## Colors

A cool, nearly colorless neutral ramp with two signal colors that never trade jobs.

### Primary
- **System Accent** (light `system-accent-light`, dark `system-accent-dark`): the user's system accent color (`NSColor.controlAccentColor` / the native selection material). The mock values are system blue stand-ins; the app must follow the user's accent setting, not hard-code blue. Used for the filled selection of the current row, the highlighted menu item, and the focus ring of the search field. In Settings it marks the native forms of selection and focus: the current toolbar tab (icon and label in accent on a 12 % accent fill), a switch that is on, a checked checkbox, the default button of a sheet or of the first-run window, the recording shortcut field, and the keyboard focus ring (3 pt, accent at 50 %, 2 pt offset). Text on it is `neutral-0` in light and `neutral-10` in dark.

### Tertiary
- **Destructive** (light `destructive-light`, dark `destructive-dark`): the text of a destructive button (Clear History, Delete Everything) and nothing else. The values stand in for `systemRed` and are chosen to pass AA contrast on paper; the app uses the native destructive button role, not a hard-coded red.

### Secondary
- **Share Amber** (`share-amber`): share mode and nothing else. It fills the 28 pt share strip at the top of the panel and tints the menu bar icon while share mode is on. Where share mode is named in onboarding, the 16 pt menu-bar glyph appears tinted amber beside it: that is the menu bar icon's share-mode state shown in place, an application of the One Job Rule, not a new mark. Text on amber is always `neutral-10`.

### Neutral
- **The 11-step ramp** (`neutral-0` to `neutral-10`): one ramp, remapped per appearance through semantic roles:
  - **paper** (content and control surface): `neutral-0` light / `neutral-9` dark.
  - **base** (secondary surface, banner, Reduce Transparency fill): `neutral-1` / `neutral-8`.
  - **ink** (primary text): `neutral-9` / `neutral-1`.
  - **muted** (secondary text, icons, hairline timer): `neutral-7` / `neutral-3`.
  - **line** (separators, control borders, segmented track): `neutral-3` / `neutral-6`.
  - **edge** (1 pt inner panel edge): `neutral-0` / `neutral-6`.
- **Glass** (`glass-light`, `glass-dark`): the panel and menu backdrop tint at 78 % over a 24 pt background blur. In AppKit this is the system glass / `NSVisualEffectView` material; the tint values document the look to match, not a custom layer to stack on top.
- **Veil** (`veil-light`, `veil-dark`, `veil-on-selection`) and **Frost Edge** (`frost-edge-light`, `frost-edge-dark`): the frost material. On a selected row the veil darkens to `veil-on-selection` and the edge to white at 22 %.

### Named Rules
**The One Job Rule.** The accent marks selection and focus only; amber marks share mode only; destructive red marks destructive button text only. None appears as decoration, as a status color for anything else, or on each other's surfaces. Warnings carry no hue: a drawn icon and ink text do the work.
**Brand exception (2026-11-17).** The approved noir-amber app icon and brand artwork may use share-amber dots decoratively; the One Job Rule remains unchanged for app UI, where amber means share mode only.

**The Two Channels Rule.** Amber shows that share mode is on. The icon dims to 40 % opacity whenever capture is paused, including while share mode is on.

**The Frost Is Not Paint Rule.** The veil is translucent over decoy glyphs. Under Reduce Transparency the veil becomes the solid `line` color and the decoys are hidden; under Increase Contrast the veil becomes solid `paper`, muted text becomes ink, and controls gain a 1 pt ink outline.

**The Settings Accessibility Rule.** Under Reduce Transparency the Settings toolbar glass becomes the `base` fill with no blur. Under Increase Contrast muted text becomes ink, the toolbar glass becomes `paper`, and group boxes, buttons, pop-up buttons and switches take ink borders; a shortcut conflict then relies on its warning icon and message, not on a border change. The first-run window follows the same rule: its title-bar glass becomes `base` with no blur under Reduce Transparency, and under Increase Contrast muted becomes ink, the glass becomes `paper`, and buttons, keycaps and the menu-bar illustration take ink borders.

## Typography

**Display Font:** none. The system has no display face.
**Body Font:** SF Pro, the system font (`NSFont.systemFont`), with the system Thai face for Thai.
**Label/Mono Font:** SF Mono (`NSFont.monospacedSystemFont`) for code-like content only.

**Character:** the stock macOS voice at control sizes. Weight (600 against 400) and the muted role do the hierarchy work; size changes are small.

### Hierarchy
- **Title** (600, 17 pt, 28 pt line): preview headings, empty-state headings and first-run step titles.
- **Alert Title** (600, 17 pt, 24 pt line): sheet and alert titles in Settings.
- **Section Title** (600, 13 pt, 24 pt line): the Settings window title and form section headers.
- **Body** (400, 13 pt, 24 pt line): row content, menu items, Settings row labels, sheet body, keycaps; first-run step copy, the permission status line and the login checkbox label.
- **Preview Text** (400, 12 pt, 16 pt line): the text of an item in the preview pane. A revealed secret keeps SF Mono at 12 pt on the same 16 pt line. It is dense on purpose, so the whole copied text is visible at a glance (user, 2026-11-25; it was 13 pt on a 28 pt line). The fixed line still leaves room for Thai stacked vowels and tone marks.
- **Row Label** (600, 12 pt, 28 pt line): pinned item labels in rows, and the share strip text.
- **Callout** (400, 12 pt, 24 pt line): veil copy, empty-state body, menu key equivalents, file metadata; in Settings, toolbar tab labels, form notes (muted), pop-up button text, status text, inline warnings and recorder messages (ink); in the first-run window, the scope sentence, the copy-only line and the menu-bar callout (muted) and the share-mode line (ink).
- **Secondary** (400, 11 pt, 24 pt line): relative times, preview header, footer key hints, segmented filter, banner, the last line of the Settings honest-limit note; the first-run step label and settings path (muted). 11 pt is the macOS small-control size.
- **Mask Label** (600, 11 pt): the `•••• · N characters` / `•••• · N ตัว` label on frost, and section headers (Pinned, History).
- **Code** (SF Mono, 12 pt): URLs, SQL and other code-like snippets in rows and preview.

### Named Rules
**The Thai Clearance Rule.** Text needs at least 24 pt of vertical clearance for Thai marks above and below the base. Both 24 pt pinned rows and 28 pt History rows use a 24 pt text line. The inline mask chip uses a centered 11 pt label on its natural single line. Truncate row text horizontally with an ellipsis.

**The Units Speak The Language Rule.** Relative times and sizes are localized as units, not translated words around English abbreviations: `3 h` / `3 ชม.`, `20 min` / `20 นาที`, `126 B` / `126 ไบต์`.

**Settings control terms.** Thai control copy uses these terms: Panel position ตำแหน่งหน้าต่าง (At pointer ที่ตัวชี้ / Center of screen กลางหน้าจอ); an empty shortcut ยังไม่ได้ตั้งค่า (Not set); a recording shortcut กดปุ่มลัดที่ต้องการ… (Type a shortcut…).

### Copy

- Use title-style capitalization for English menu commands, push buttons, panel footer command hints, window titles and Settings tab names. Capitalize each word except articles, coordinating conjunctions and prepositions of four letters or fewer. Always capitalize the first and last words.
- Use sentence-style capitalization for English section and first-run headings, row labels, switches, checkboxes, pop-up and recorder values, notes, help text, alert titles and messages, empty states and the share strip.

## Layout

The floating panel opens at 720 × 600 pt by default and resizes from every edge and corner. Its minimum is 720 × 460 pt. The 304 pt list column and flexible preview are divided by a 1 pt `line` separator.

- **List column** (8 pt inset): a 32 pt search field focused on open, an 8 pt gap, a 24 pt five-way segmented filter (All / Text / Images / Files / Secrets), an 8 pt gap, then the scrolling rows: Pinned section first, then History. Section headers are 24 pt and appear only when their section has visible rows.
- **Rows** are 24 pt in Pinned and 28 pt in History, with 8 pt horizontal padding and 8 pt gaps. Each row shows a 16 pt app icon, an optional semibold label, content truncated with an ellipsis, and a relative time at the trailing edge. Every row shows the app icon and relative time; the full app name and size appear only in the preview header.
- **Image rows** (2026-11-25, newer than the mocks) put a thumbnail where other rows have text, then the pixel size (`640 × 480`) in body type. A label, if set, comes first.
  - **Slot:** fixed, so the pixel size always starts on the same edge. It is 36 × 22 pt in History and 30 × 18 pt in Pinned.
  - **Picture:** aspect-fit and centred in the slot, with 3 pt corners and a 1 pt hairline at 12 % black (12 % white in Dark Mode), so white images keep an edge. It isn't tinted on the selected row.
  - **Placeholder:** in share mode, and while no thumbnail exists, the slot is a `line` fill with the same corners.
  - **Secret images** keep the row frost and show no slot.
- **Preview column**: a 40 pt header line (`app · time · size`, secondary type, 16 pt sides) over content with 16 pt padding, so content starts on the same edge as the header.
- **Footer**: 32 pt, 16 pt sides and 16 pt gaps, key hints with the key in ink semibold and the action in muted.
- **Share strip**: 28 pt amber, 16 pt sides, full width across the top of the panel, stating what is hidden with counts on the left and the toggle shortcut on the right.
- **Permission banner**: 32 pt, `base` fill, 12 pt sides, sits under the panel top when Accessibility is not granted.
- **Menu**: 280 pt wide, 4 pt inset, 28 pt items, separators inset 8 pt.

### Settings Window
A standard titled window, 592 pt wide and fixed; its height fits the current tab's content. It has standard traffic lights, its title follows the selected tab, it is excluded from screen capture like every Clipnoir window, and changes apply at once (there is no Save button).

- **Chrome**: a 32 pt title bar (title in Section Title type, centred) over a 64 pt toolbar (4 pt top, 8 pt bottom), both on glass with a 24 pt blur and a 1 pt `line` bottom border.
- **Toolbar tabs** are centred with 8 pt gaps (General · Privacy · History & Data / ทั่วไป · ความเป็นส่วนตัว · ประวัติและข้อมูล). Each is at least 104 pt wide and 48 pt tall, with a 20 pt symbol 3–4 pt above a 12 pt label.
- **Body**: `base` fill, 16 pt top and 24 pt side and bottom insets. Form sections sit 16 pt apart; each has a 13 pt semibold header inset 8 pt with an 8 pt gap above its group box.
- **Form rows** are at least 36 pt tall, with 12 pt at the sides, 16 pt between label and control, and 1 pt `line` separators. The storage row uses 8 pt vertical padding. Notes sit under their row with 8 pt below.
- **Sheets** attach 104 pt from the window top, under the toolbar, centred; the whole window behind them, toolbar included, stays visible and dims under black at 12 % and becomes inert.

### First-run Window
A small titled window, 504 × 528 pt, fixed and identical in size on every step; centred on screen and excluded from screen capture like every Clipnoir window. It follows the Sheet anatomy, not the Settings one: the body is `paper` in both appearances, not `base`.

- **Chrome**: a 32 pt glass title bar (24 pt blur, 1 pt `line` bottom border) with standard traffic lights and the title "Clipnoir" in Section Title type, centred. There is no toolbar.
- **Body**: 24 pt top and bottom, 32 pt sides, centred text, content top-anchored. The real 64 pt noir-amber app icon sits at the top with 8 pt below it, then the step title (Title type, 8 pt below), then the step's content. Paragraphs within a step sit 8 pt apart; blocks (status row, settings path, shortcut prompt, inline warning) sit 16 pt apart; step 3's share line and login option sit 24 pt apart.
- **Footer**: pinned to the bottom (it takes the remaining height), 24 pt above it. A three-column grid with 8 pt gaps: a 64 pt leading column holding the Back button (empty on step 1), a flexible column holding the step label, and a 240 pt trailing column with the buttons right-aligned 8 pt apart.

### Named Rules
**The 8 Point Rule.** Every size and gap is a multiple of 8 pt; 4 pt (and the 2 pt segmented inset) is allowed only inside controls.

**The Progress Is Words Rule.** Step progress is the text "Step N of 3" / "ขั้นที่ N จาก 3", never dots: in Clipnoir a row of dots means a masked secret (`••••`).

## Elevation & Depth

Depth comes from system materials, not a custom shadow scale. The panel, the menu, the Settings window and its sheets, and the first-run window are the only lifted surfaces; everything inside them is flat and separated by 1 pt `line` hairlines. Native controls (push buttons, pop-up buttons, the segmented thumb, the switch knob) and the recorder's keycaps carry the system control shadow.

### Shadow Vocabulary
- **Panel** (`0 16pt 40pt rgb(0 0 0 / 0.24)` plus a 1 pt inner `edge`): the floating panel. In AppKit, use the window's own shadow and glass edge; the value records the look to match.
- **Menu** (`0 8pt 24pt rgb(0 0 0 / 0.22)`): the menu bar menu; native `NSMenu` provides this.
- **Settings window** and **first-run window** (the Panel value): the window's own shadow and edge.
- **Alert** (`0 12pt 32pt rgb(0 0 0 / 0.24)` plus a 1 pt inner `edge`): sheets and alerts over the Settings window; native sheet presentation provides this.
- **Control** (`0 1pt 2pt rgb(0 0 0 / 0.12)`): push buttons, pop-up buttons, the selected segment and keycaps; native.
- **Recessed field** (`inset 0 1pt 2pt rgb(0 0 0 / 0.08)`): the shortcut recorder at rest.

### Named Rules
**The Flat Inside Rule.** Nothing inside the panel casts a shadow. Rows, frost, preview and footer are flat; separation is hairlines and tone. In Settings the same holds for group boxes, rows and the app list: only native controls and keycaps carry the control shadow.

## Shapes

Concentric, softly rounded native geometry: the panel at 16 pt, the search field at 10 pt, rows and the menu at 8 pt, the segmented track at 7 pt with a 5 pt thumb, buttons at 6 pt, frost and menu items at 4 pt, search-match marks at 2 pt. Inner radii shrink as elements nest. Borders are 1 pt hairlines; the frost carries a 1 pt light top edge.

Settings follows the same geometry: the window and its sheets at 16 pt (the panel radius), the 48 pt app-icon tile at 12 pt, the switch as an 8 pt-radius capsule, toolbar tabs and group boxes at 8 pt, push and pop-up buttons, the recorder field and the 24 pt app-icon badge at 6 pt, keycaps and the app list at 4 pt (the list's top corners on the box, bottom corners on its +/− bar).

The first-run window takes the panel radius (16 pt), its title bar following the top corners; its push buttons and the step 1 menu-bar illustration use the 6 pt button radius, its keycaps 4 pt.

## Components

### Buttons
- **Shape:** native push button (6 pt radius), 24 pt tall (28 pt in the first-run footer), 8 pt sides.
- **Style:** native push button in the small/regular control size. Used in the permission banner (Open Settings), empty states, Settings rows (Open System Settings, Show in Finder, Copy Diagnostics, Clear History…, Delete Everything…, `Update to <version>…`) and the first-run footer.
- **Default (sheets and the first-run window):** filled with the system accent, text in the selection ink.
- **Destructive:** paper with destructive-red text; never a red fill. Destructive buttons appear only in confirmation sheets and as the row buttons that open them.
- **Focus:** the system focus ring.

### Search Field
- **Style:** native search field, 32 pt, 10 pt radius, paper fill, 1 pt line border, 16 pt magnifier glyph in muted.
- **Focus:** focused on open; the system accent focus ring (a soft 3 pt halo in the mock).
- **Matches:** matched characters in results are semibold, underlined, on a `line` tint (2 pt radius); on a selected row the tint is black at 20 %.

### Segmented Filter
- **Style:** native segmented control, 24 pt, five equal segments, secondary type; the current segment is semibold on paper with the native thumb shadow.

### List Row
- **Default** rows are 24 pt in Pinned and 28 pt in History, with a transparent fill and 8 pt radius. They show the app icon, optional semibold label (max ~55 % of the row), content, and relative time.
- **Selected:** filled native selection in the system accent, text and icons switch to the selection ink. There is no separate hover state. Selection follows the keyboard, and it also follows the pointer when the mouse actually moves: the row under the pointer becomes the selected row. The preview therefore always shows what Return or a click will paste.

### Frost (signature)
The frost replaces content for secrets and, in share mode, for every text preview.
- **Inline frost** is 20 pt tall in Pinned and 24 pt in History, with 2 pt clear above and below the chip and a 4 pt radius. Decoy glyphs (15 pt semibold, 1 pt tracking, 2.5 pt blur, faded out at the trailing edge) sit under the veil and 1 pt frost edge. The mask label `•••• · N characters` is centered vertically in ink.
- **Pane frost (in the preview):** the whole preview area, decoys at 17 pt with a 14 pt blur at 40 % opacity, the veil mixed 78 % toward paper, and the mask label plus a short callout centered.
- **Decoys are synthetic glyphs**, never the secret's text, so the secret is not present under the blur.

### Defrost Wipe (signature motion)
⌘Y (after Touch ID) wipes the frost off one item from left to right in about 180 ms with a strong ease-out (`cubic-bezier(0.16, 1, 0.3, 1)`), shows the content for 5 s while a 2 pt hairline drains left to right along the bottom of the row or the top of the preview, then frosts it again. Under Reduce Motion the wipe becomes a 180 ms crossfade and the hairline does not animate.

### Share Strip
28 pt full-width amber band at the top of the panel, semibold 12 pt in `neutral-10`. Left: `Share mode · previews hidden · 2 secrets` (exact counts). Right: the shortcut to turn it off. While it is on, the preview pane is frosted and images are blurred; labels, app names and times stay visible.

### Preview Header and Footer
- **Preview header:** 40 pt, secondary muted type, `App · time · size` on one line.
- **Footer** is 32 pt tall. The key is in ink semibold (`↩ Paste`, `⌘↩ Copy`, `⇧↩ Plain Text`, `⌘Y Reveal`, `⌥P Pin` or `⌥P Unpin`, then `⌥S Mark Secret` or `⌥S Unmark Secret`). VoiceOver reads the command followed by its keys, for example “Plain Text, Shift Return”.

### Menu Bar Item and Menu
- **Icon** uses the Clipnoir mark's menu-bar cut (`design/logo/kit/menubar/`, rules in `design/logo/kit/GUIDE.md`). Normal and paused use a monochrome template. Share mode uses an amber image. Either image appears at full opacity while capture is running and at 40 % while paused. The glyph stays still.
- **Menu:** Native `NSMenu` with Open Clipnoir (⇧⌘C), Share Mode (⌃⇧⌘C), Pause Capture, Ignore Next Copy, Clear History…, Settings… (⌘,), and Quit Clipnoir. Share Mode, Pause Capture and Ignore Next Copy show a checkmark when active. An available release adds a command above Settings…. Highlight is the system accent.

| Element | English | Thai |
|---|---|---|
| Ignore toggle | Ignore Next Copy | ข้ามการคัดลอกครั้งถัดไป |
| Available release | Update Available: &lt;version&gt;… | มีอัปเดต: &lt;version&gt;… |

### App Icons in Rows
16 pt app icons from the source app (`NSWorkspace` icon for the bundle). The colored rounded squares in the mocks are placeholders, not assets.

### Settings Toolbar Tabs
Native toolbar-style tabs. Default: icon and label in muted, no fill. Current: icon and label in the system accent on an accent fill at 12 % (8 pt radius); this is selection under the One Job Rule. Hover adds a `line` fill (the current tab's fill deepens to 18 %).

### Grouped Form
- **Section header:** Section Title type (13 pt semibold) in ink, inset 8 pt.
- **Group box:** `paper`, 1 pt `line` border, 8 pt radius, 4 pt vertical inset.
- **Row** height is at least 36 pt, with 12 pt at the sides. Labels sit on the leading side and controls on the trailing side. Hairlines separate the rows.
- **Note:** Callout type in muted on a 24 pt line, under the row it explains; the Thai Clearance Rule applies, and long Thai wraps rather than truncates.

### Settings Controls
- **Switch** uses a 36 × 16 pt capsule (8 pt radius) and a 12 pt white knob with a soft shadow. The drawing and the native input overlay share the 36 × 16 pt frame. Off fills `neutral-5` and on fills the accent. The knob slides in 150 ms ease-out and moves immediately under Reduce Motion.
- **Pop-up button:** 28 pt, 6 pt radius, paper with a 1 pt `line` border and the control shadow, Callout text, at most 192 pt wide, a drawn up/down chevron pair (16 pt, muted) 8 pt from the trailing edge.
- **Push button:** as in Buttons (6 pt radius).
- **Disclosure:** a muted summary line with a drawn 16 pt chevron that rotates 90° when open (150 ms ease-out, none under Reduce Motion); used for "what is detected".
- **App list (always-secret apps):** a bordered box on `base` (4 pt radius) of 32 pt rows (16 pt app-icon placeholder, 8 pt gaps, hairline separators); the selected app row takes a `line` fill. Below it a 28 pt +/− bar of 32 pt-wide borderless buttons with drawn 16 pt icons. Empty state: one centred line of Callout text in muted.
- **Status text:** Callout in muted, trailing-aligned (for example the Accessibility state).

#### Settings Copy

| Element | English | Thai |
|---|---|---|
| General › Updates toggle | Check for updates automatically | ตรวจหาการอัปเดตอัตโนมัติ |
| General › Updates note | Clipnoir connects only to check for updates and to download updates you choose. | Clipnoir เชื่อมต่ออินเทอร์เน็ตเฉพาะเพื่อตรวจหาอัปเดตและดาวน์โหลดอัปเดตที่คุณเลือก |
| General › Version button when an update is available | Update to &lt;version&gt;… | อัปเดตเป็นรุ่น &lt;version&gt;… |
| Privacy › Secrets toggle (on by default) | Keep copies from password managers | เก็บรายการจากโปรแกรมจัดการรหัสผ่าน |
| Privacy › Secrets note (shown when off) | Copies marked by password managers and copies from always-secret apps are not recorded. | รายการที่โปรแกรมจัดการรหัสผ่านทำเครื่องหมายไว้ และรายการจากแอปลับ จะไม่ถูกบันทึก |
| History & Data › Manage data buttons | Clear History… · Copy Diagnostics · Delete Everything… | ล้างประวัติ… · คัดลอกข้อมูลวินิจฉัย · ลบทั้งหมด… |

### Shortcut Recorder (signature)
A 192 × 24 pt field sits in a 36 pt shortcut row. The field uses the push-button shape (6 pt radius and 1 pt `line`) and sits recessed on `base` at rest. The input area is 192 × 32 pt, with the message below the recorder.
- **Saved** combinations appear as keycaps with `paper`, a 1 pt `line` border, a 4 pt radius, and the control shadow. Chips are 18 pt tall and at least 16 pt wide, with 2 pt gaps and 11 pt glyphs in ink.
- **Not set:** Callout text in muted: Not set / ยังไม่ได้ตั้งค่า.
- **Recording:** `paper` fill, the accent focus ring (3 pt, accent at 30 %, 1 pt offset) and the prompt Type a shortcut… / กดปุ่มลัดที่ต้องการ…. Only one recorder records at a time; Esc, or leaving the field, cancels and restores the saved value.
- **Conflict:** the field returns to the saved value with an ink border and a drawn warning icon (16 pt) at its trailing edge; the message line shows the same icon and an ink Callout message that names the owner and ends with "Shortcut not changed" (⌘Space is used by Spotlight. Shortcut not changed. / Spotlight ใช้ ⌘Space อยู่แล้ว จึงไม่ได้เปลี่ยนปุ่มลัด). A conflicting shortcut is never accepted.

### Inline Warning
A drawn 16 pt warning icon and Callout text in ink, 8 pt apart, under the row it qualifies (12 pt sides and 8 pt below in Settings). No colour. Used when capture hiding is turned off, for shortcut conflicts, and in the first-run troubleshooting state (left-aligned, 16 pt below the status row, with an ordered list).

### Sheets and Alerts
- **Placement:** Settings sheets attach under the toolbar, 104 pt from the window top. The window stays visible, dimmed and inert.
- **Shape:** 464 pt wide, 24 pt padding, `paper`, 16 pt radius, the Alert shadow plus a 1 pt edge; content centred.
- **Icon:** a centred 48 pt app-icon tile (12 pt radius), 16 pt above the title. Delete everything? uses a 48 pt caution triangle in ink with a 24 pt app-icon badge (6 pt radius, 2 pt paper outline) extending 4 pt past the lower and trailing edges. The mock's lettered tile is a placeholder for the real app icon.
- **Type:** Alert Title (17 pt semibold) with 8 pt below, Body copy (13 pt) with 24 pt below.
- **Buttons** have equal widths and span the sheet with an 8 pt gap. Clear History or Delete Everything is leading and Cancel is trailing with default focus. Return triggers the default action and Esc cancels. Focus stays inside the sheet.

#### Update alert

The menu and Settings Version button open the same standalone alert. Opening it again brings it to the front. It uses the shared alert surface with a centred 48 pt app icon and non-selectable title and message.

- **Offer.** Buttons run from Not Now to Release Notes to Install and Relaunch. Return chooses Install and Relaunch, Esc chooses Not Now, and Release Notes opens the release page.
- **Progress.** A determinate bar and Cancel replace the offer buttons during download. Show the received size and the total when available, then show Checking… and Installing… without buttons. VoiceOver announces each phase. Phase changes are immediate under Reduce Motion.
- **Failure.** Show the reason under the failure title. Download Page opens the release page, and Close is the default action. Esc also closes the alert.

| Element | English | Thai |
|---|---|---|
| Offer title | Clipnoir &lt;version&gt; is available | Clipnoir รุ่น &lt;version&gt; พร้อมให้อัปเดต |
| Offer message | You have &lt;current&gt;. Clipnoir will quit, install the update and open again. Then macOS will ask for your login password once; choose Always Allow. | ตอนนี้คุณใช้รุ่น &lt;current&gt; อยู่ Clipnoir จะปิดเพื่อติดตั้งอัปเดตแล้วเปิดอีกครั้ง จากนั้น macOS จะขอรหัสผ่านเข้าสู่ระบบหนึ่งครั้ง ให้เลือกอนุญาตเสมอ |
| Offer buttons | Not Now · Release Notes · Install and Relaunch | ไว้ภายหลัง · บันทึกประจำรุ่น · ติดตั้งแล้วเปิดอีกครั้ง |
| Download status | Downloading… · Downloading… &lt;received&gt; of &lt;total&gt; · Downloading… &lt;received&gt; | กำลังดาวน์โหลด… · กำลังดาวน์โหลด… &lt;received&gt; จาก &lt;total&gt; · กำลังดาวน์โหลด… &lt;received&gt; |
| Download button | Cancel | ยกเลิก |
| Later phases | Checking… · Installing… | กำลังตรวจสอบ… · กำลังติดตั้ง… |
| Failure title | Couldn’t install the update | ติดตั้งอัปเดตไม่สำเร็จ |
| Folder access | Clipnoir’s folder is read-only or you don’t have permission to change it. | โฟลเดอร์ของ Clipnoir เป็นแบบอ่านอย่างเดียว หรือคุณไม่มีสิทธิ์แก้ไขโฟลเดอร์นี้ |
| Translocated app | macOS is running Clipnoir from a temporary location. Move Clipnoir to Applications and open it there. | macOS กำลังเปิด Clipnoir จากตำแหน่งชั่วคราว ให้ย้าย Clipnoir ไปที่โฟลเดอร์แอปพลิเคชันแล้วเปิดจากที่นั่น |
| Download failed | Clipnoir couldn’t download the update. | Clipnoir ดาวน์โหลดอัปเดตไม่สำเร็จ |
| Disk image failed | Clipnoir couldn’t open the update disk image. | Clipnoir เปิดดิสก์อิมเมจของอัปเดตไม่ได้ |
| Signature failed | Clipnoir couldn’t verify that the update came from the same developer. | Clipnoir ตรวจสอบไม่ได้ว่าอัปเดตนี้มาจากผู้พัฒนารายเดิม |
| Version already installed or older | This update isn’t newer than the version you have. | อัปเดตนี้ไม่ใหม่กว่ารุ่นที่คุณใช้อยู่ |
| Disk full | There isn’t enough disk space for the update. | พื้นที่ดิสก์ไม่พอสำหรับอัปเดต |
| Preparation failed | Clipnoir couldn’t prepare the update. Your current version is still available. | Clipnoir เตรียมอัปเดตไม่สำเร็จ คุณยังใช้รุ่นปัจจุบันได้ |
| Failure buttons | Download Page · Close | หน้าดาวน์โหลด · ปิด |

### First-run Window
Three calm steps (Welcome, Accessibility, Ready) in one fixed 504 × 528 pt window; layout in Layout → First-run Window. Only the body content between the step title and the footer changes from step to step.

- **Footer:** Back is a bordered push button (`paper`, 1 pt `line`, control shadow) leading in its 64 pt column, absent on step 1. The step label "Step N of 3" / "ขั้นที่ N จาก 3" follows it, left-aligned, in Secondary type in muted, never wrapping. The secondary and default buttons align to the trailing edge. Every footer button is 28 pt tall and stays on one line. Open System Settings is at least 160 pt wide. Continue uses its natural width on step 1 and after permission is granted on step 2. Step 2 shows Not Now and Open System Settings while permission is pending. Start Using Clipnoir closes the window from step 3.
- **Step 1, menu-bar illustration:** a 40 pt strip in `paper` with a 1 pt `line` border and the 6 pt button radius, inset 24 pt from the body sides: two generic 16 pt status icons in muted, the Clipnoir menu-bar glyph at 24 pt in ink, and a 12 pt tabular clock. Below it, 16 pt down, a muted Callout "Find Clipnoir here" / "เปิด Clipnoir ได้ที่นี่", right-aligned, joined to the glyph by a 1 pt × 16 pt muted leader line. Then the prompt "Or open it with" / "หรือเปิดด้วยปุ่มลัด" and ⇧⌘C as keycaps, 8 pt apart.
- **Keycaps** in first run use the full-size treatment with `paper`, 1 pt `line`, 4 pt radius, control shadow, 24 pt tall and at least 20 pt wide, 2 pt apart, Body type in ink.
- **Step 3:** "Copy anything, then press" / "คัดลอกสิ่งที่ต้องการ แล้วกด" with ⇧⌘C keycaps; 24 pt below, the share-mode line: the 16 pt menu-bar glyph tinted share-amber (the menu bar icon's share-mode state, under the One Job Rule; not a new mark), Callout text in ink, and ⌃⇧⌘C keycaps, 8 pt apart; 24 pt below, "Open Clipnoir at login" / "เปิด Clipnoir เมื่อเข้าสู่ระบบ" as a native checkbox, checked by default (accent when checked).
- **Update consent (step 3):** A native checkbox, checked by default, 8 pt below the login option. A single muted Secondary line below it explains what the check sends. When step 2 was skipped, a muted Callout note follows 16 pt below the update note: "Copy-only for now. Turn on auto-paste any time in Settings → General." / "ตอนนี้คัดลอกได้เท่านั้น เปิดวางอัตโนมัติได้ทุกเมื่อที่ การตั้งค่า → ทั่วไป".
- **Noticed (step 3):** when the window notices the first panel open, the ⇧⌘C prompt line is replaced by the ink check and "Clipnoir opened. You’re all set." / "เปิด Clipnoir แล้ว พร้อมใช้งาน" on a single 24 pt line with no hairlines, drawn with the same 180 ms check motion. The share line and both checkboxes stay.

### Permission Status (signature)
The first-run window's signature interaction: a live status row that turns to granted by itself once the user flips the switch in System Settings.
- **Row:** at least 40 pt, an 8 pt inset on every side between 1 pt `line` hairlines above and below, 16 pt below the scope sentence; a 16 pt icon and Body text in ink, 8 pt apart, centred. The 8 pt inset is deliberate: the hairlines carry the separation, so it is not cramped padding. It is a polite live region (`role="status"`, `aria-live="polite"`).
- **Waiting:** a static drawn 16 pt clock in muted and "Waiting for permission…" / "กำลังรอการอนุญาต…".
- **Granted:** a drawn check in ink and "Clipnoir can paste for you" / "Clipnoir วางให้คุณได้แล้ว". The check draws in 180 ms on the strong ease-out (`cubic-bezier(0.16, 1, 0.3, 1)`, as the defrost wipe). Under Reduce Motion it appears at once: an instant swap with no fade. No confetti, no colour.
- **Granted state:** the status row shows the check and the footer shows Continue. The copy-only line and settings path disappear.
- **Troubleshooting:** shown when the switch is on but the app is still not trusted (SPEC §12, §18). The status row stays waiting; the copy-only line and the settings path give way to an Inline Warning (drawn icon, ink, no hue), left-aligned, with the question "Turned it on, but auto-paste still isn’t available?" / "เปิดสวิตช์แล้ว แต่ยังวางอัตโนมัติไม่ได้ใช่ไหม" and an ordered list (24 pt indent, 8 pt above) whose first item carries the settings path: 1. "In Privacy & Security → Accessibility, select Clipnoir." / "ในความเป็นส่วนตัวและความปลอดภัย → การช่วยการเข้าถึง เลือก Clipnoir" 2. "Click −." / "คลิก −" 3. "Turn it on again, or add Clipnoir with +." / "เปิดอีกครั้ง หรือเพิ่ม Clipnoir ด้วย +".

**The Still Clock Rule.** Waiting is a static clock, never a spinner: a rotating arc next to the arc-shaped Clipnoir glyph would read as the mark animating as a loop, which the logo rules forbid.

### Settings Path
"System Settings → Privacy & Security → Accessibility" / "การตั้งค่าระบบ → ความเป็นส่วนตัวและความปลอดภัย → การช่วยการเข้าถึง" in Secondary type in muted, 16 pt below the copy-only line. Each segment carries its leading arrow and never wraps internally, so a line can only break before an arrow, never at or after one.

### First-run Strings
| Element | English | Thai |
|---|---|---|
| Window title | Clipnoir | Clipnoir |
| Step 1 title | Welcome to Clipnoir | ยินดีต้อนรับสู่ Clipnoir |
| Step 1 copy | Clipnoir keeps a history of what you copy on this Mac, with secrets hidden from people watching your screen. | Clipnoir เก็บประวัติสิ่งที่คุณคัดลอกไว้บน Mac เครื่องนี้ และซ่อนความลับจากคนที่มองหน้าจอของคุณ |
| Step 2 title | Let Clipnoir paste for you | ให้ Clipnoir วางให้คุณ |
| Step 2 copy | Press Return or click an item to paste it into the app you’re using. | กด Return หรือคลิกรายการ เพื่อวางลงในแอปที่คุณกำลังใช้ |
| Scope sentence | Accessibility is used only to press ⌘V for you. Clipnoir does not read your screen or what you type. | ใช้การช่วยการเข้าถึงเพื่อกด ⌘V ให้คุณเท่านั้น ไม่อ่านหน้าจอหรือสิ่งที่คุณพิมพ์ |
| Status, waiting | Waiting for permission… | กำลังรอการอนุญาต… |
| Status, granted | Clipnoir can paste for you | Clipnoir วางให้คุณได้แล้ว |
| Copy-only line | Without it, Return or a click only copies. Then press ⌘V to paste. | ถ้ายังไม่อนุญาต การกด Return หรือคลิกจะคัดลอกให้อย่างเดียว แล้วคุณกด ⌘V วางเอง |
| Step 3 title | Ready | พร้อมใช้งาน |
| Step 3 prompt | Copy anything, then press ⇧⌘C | คัดลอกสิ่งที่ต้องการ แล้วกด ⇧⌘C |
| Share-mode line | Sharing your screen? Press ⌃⇧⌘C | โหมดแชร์ซ่อนพรีวิวขณะแชร์จอ ⌃⇧⌘C |
| Login option | Open Clipnoir at login | เปิด Clipnoir เมื่อเข้าสู่ระบบ |
| Update option | Check for updates automatically | ตรวจหาการอัปเดตอัตโนมัติ |
| Update privacy note | Only asks GitHub for the latest version. | ถาม GitHub แค่ว่ารุ่นล่าสุดคือรุ่นไหน |
| Noticed | Clipnoir opened. You’re all set. | เปิด Clipnoir แล้ว พร้อมใช้งาน |
| Step label | Step N of 3 | ขั้นที่ N จาก 3 |
| Buttons | Back · Continue · Not Now · Open System Settings · Start Using Clipnoir | ย้อนกลับ · ดำเนินการต่อ · ไว้ภายหลัง · เปิดการตั้งค่าระบบ · เริ่มใช้ Clipnoir |

## Do's and Don'ts

### Do:
- **Do** use system fonts, system materials and native controls; the frost is the only custom surface.
- **Do** keep the accent for selection and focus, and amber for share mode, nothing else.
- **Do** lay frost over synthetic decoy glyphs and always state the length: `•••• · N characters` / `•••• · N ตัว`.
- **Do** follow the panel metrics for dense rows and the 8 pt module elsewhere. The footer is 32 pt, the share strip is 28 pt, and the left column is 304 pt.
- **Do** show app icon and relative time on every row; keep the full app name and size for the preview header.
- **Do** give Thai text at least a 24 pt line and truncate horizontally only.
- **Do** honor Reduce Transparency (solid veil, no decoys), Increase Contrast (solid surfaces, ink outlines) and Reduce Motion (crossfade, static hairline).
- **Do** apply Settings changes at once, with no Save button, and keep the window 592 pt wide with its height fitting the content.
- **Do** confirm destructive actions in an attached sheet whose default is Cancel.
- **Do** keep the first-run window 504 × 528 pt on every step, with a `paper` body and the footer pinned to the bottom.
- **Do** show step progress as "Step N of 3" text and waiting as a static clock; draw the granted check in 180 ms, and swap it in instantly under Reduce Motion.

### Don't:
- **Don't** put the veil over the real text of a secret, at any opacity.
- **Don't** use amber for warnings, pins or anything other than share mode; don't use the accent as decoration.
- **Don't** hard-code system blue; follow the user's accent color.
- **Don't** use destructive red for anything but destructive button text, and don't colour warnings; a drawn icon and ink text carry them.
- **Don't** accept a conflicting shortcut; return to the saved value and name the owner.
- **Don't** add shadows inside the panel.
- **Don't** show step progress as dots or waiting as a spinner; dots mean secrets, and a spinning arc reads as the mark looping.
- **Don't** let the panel look like a web page or a dark "hacker" tool: no custom display fonts, no neon, no terminal styling.
