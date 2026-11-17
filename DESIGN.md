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
  body:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "13pt"
    fontWeight: 400
    lineHeight: "24pt"
  row-label:
    fontFamily: "SF Pro (system font), system Thai face"
    fontSize: "12pt"
    fontWeight: 600
    lineHeight: "28pt"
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
  segment-thumb: "5pt"
  button: "6pt"
  segmented: "7pt"
  row: "8pt"
  menu: "8pt"
  search: "10pt"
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
    height: "460pt"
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
    height: "32pt"
    padding: "0 8pt"
  row-selected:
    backgroundColor: "{colors.system-accent-light}"
    textColor: "{colors.neutral-0}"
    rounded: "{rounded.row}"
    height: "32pt"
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
    height: "24pt"
    padding: "0 4pt"
  preview-header:
    textColor: "{colors.neutral-7}"
    typography: "{typography.secondary}"
    height: "40pt"
    padding: "8pt 16pt"
  preview-content:
    typography: "{typography.body}"
    padding: "24pt"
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
---

# Design System: Clipnoir

<!-- Derived from the shipped mocks design/mocks/panel.html and design/mocks/menubar.html (HTML stand-ins for AppKit UI). Values are in pt; the mocks express them as CSS px at 1:1. All mock content is synthetic. -->

## Overview

**Creative North Star: "The Frosted Pane"**

Secrets sit behind frosted glass: you can tell something is there, you cannot read it. Clipnoir is a macOS 26 Liquid Glass panel built on system materials, and it should read as part of macOS rather than as a web page or a dark "hacker" tool. Everything ordinary is the system: SF Pro, the system Thai face, the system accent, native controls, native selection. The one invented material is the frost, a white veil (graphite in dark) with a 1 pt light edge laid over blurred decoy glyphs. It is never laid over the real text, so nothing secret is ever rendered beneath it.

Density is that of a native utility: 32 pt rows, 11 to 13 pt type, an 8 pt module with 4 pt steps inside controls. Most visits last a few seconds and are keyboard only, so the panel shows exactly enough per row to recognise an item (app icon, label or first line, relative time) and moves everything else (full app name, size) into the preview header.

Color is almost absent. One 11-step cool neutral ramp serves both appearances; the system accent means selection and focus; amber means share mode. Nothing else carries hue except app icons.

**Key Characteristics:**
- System materials, system fonts, native controls; the frost is the only custom surface.
- Frost over decoy glyphs, never over real content.
- Two signal colors with one job each: accent for selection and focus, amber for share mode.
- 8 pt module; rows 32 pt, footer 32 pt, share strip 28 pt, left column 304 pt.
- The ⌘Y defrost wipe is the signature motion.
- Thai is a first-class script: line heights are set so tone marks and vowels never clip.

## Colors

A cool, nearly colorless neutral ramp with two signal colors that never trade jobs.

### Primary
- **System Accent** (light `system-accent-light`, dark `system-accent-dark`): the user's system accent color (`NSColor.controlAccentColor` / the native selection material). The mock values are system blue stand-ins; the app must follow the user's accent setting, not hard-code blue. Used for the filled selection of the current row, the highlighted menu item, and the focus ring of the search field. Text on it is `neutral-0` in light and `neutral-10` in dark.

### Secondary
- **Share Amber** (`share-amber`): share mode and nothing else. It fills the 28 pt share strip at the top of the panel and tints the menu bar icon while share mode is on. Text on amber is always `neutral-10`.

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
**The One Job Rule.** The accent marks selection and focus only; amber marks share mode only. Neither appears as decoration, as a status color for anything else, or on each other's surfaces.
**Brand exception (2026-11-17).** The approved noir-amber app icon and brand artwork may use share-amber dots decoratively; the One Job Rule remains unchanged for app UI, where amber means share mode only.

**The Share Mode Wins Rule.** When share mode and paused are both on, the menu bar icon shows share mode (amber, full opacity), never the dimmed paused state.

**The Frost Is Not Paint Rule.** The veil is translucent over decoy glyphs. Under Reduce Transparency the veil becomes the solid `line` color and the decoys are hidden; under Increase Contrast the veil becomes solid `paper`, muted text becomes ink, and controls gain a 1 pt ink outline.

## Typography

**Display Font:** none. The system has no display face.
**Body Font:** SF Pro, the system font (`NSFont.systemFont`), with the system Thai face for Thai.
**Label/Mono Font:** SF Mono (`NSFont.monospacedSystemFont`) for code-like content only.

**Character:** the stock macOS voice at control sizes. Weight (600 against 400) and the muted role do the hierarchy work; size changes are small.

### Hierarchy
- **Title** (600, 17 pt, 28 pt line): preview headings and empty-state headings.
- **Body** (400, 13 pt, 24 pt line; 28 pt line in preview paragraphs): row content, preview text, menu items.
- **Row Label** (600, 12 pt, 28 pt line): pinned item labels in rows, and the share strip text.
- **Callout** (400, 12 pt, 24 pt line): veil copy, empty-state body, menu key equivalents, file metadata.
- **Secondary** (400, 11 pt, 24 pt line): relative times, preview header, footer key hints, segmented filter, banner. 11 pt is the macOS small-control size.
- **Mask Label** (600, 11 pt): the `•••• · N characters` / `•••• · N ตัว` label on frost, and section headers (Pinned, History).
- **Code** (SF Mono, 12 pt): URLs, SQL and other code-like snippets in rows and preview.

### Named Rules
**The Thai Clearance Rule.** Text lines are never shorter than 24 pt, and single-line rows use a 28 pt line inside the 32 pt row, so Thai above- and below-base marks are never clipped. Truncate horizontally with an ellipsis, never vertically.

**The Units Speak The Language Rule.** Relative times and sizes are localized as units, not translated words around English abbreviations: `3 h` / `3 ชม.`, `20 min` / `20 นาที`, `126 B` / `126 ไบต์`.

## Layout

A fixed-size floating panel (720 × 460 pt), not a resizable window. Two columns: a 304 pt list column and a flexible preview column, divided by a 1 pt `line` separator.

- **List column** (8 pt inset): a 32 pt search field focused on open, an 8 pt gap, a 24 pt five-way segmented filter (All / Text / Images / Files / Secrets), an 8 pt gap, then the scrolling rows: Pinned section first, then History. Section headers are 24 pt.
- **Rows** are 32 pt with 8 pt horizontal padding and 8 pt gaps: 16 pt app icon, optional semibold label, content truncated with an ellipsis, relative time at the trailing edge. Every row shows the app icon and relative time; the full app name and size appear only in the preview header.
- **Preview column**: a 40 pt header line (`app · time · size`, secondary type, 16 pt sides) over content with 24 pt padding.
- **Footer**: 32 pt, 16 pt sides and 16 pt gaps, key hints with the key in ink semibold and the action in muted.
- **Share strip**: 28 pt amber, 16 pt sides, full width across the top of the panel, stating what is hidden with counts on the left and the toggle shortcut on the right.
- **Permission banner**: 32 pt, `base` fill, 12 pt sides, sits under the panel top when Accessibility is not granted.
- **Menu**: 280 pt wide, 4 pt inset, 28 pt items, separators inset 8 pt.

### Named Rules
**The 8 Point Rule.** Every size and gap is a multiple of 8 pt; 4 pt (and the 2 pt segmented inset) is allowed only inside controls.

## Elevation & Depth

Depth comes from system materials, not a custom shadow scale. The panel and the menu are the only lifted surfaces; everything inside them is flat and separated by 1 pt `line` hairlines. Native controls (push buttons, the segmented thumb) carry their own system shadow.

### Shadow Vocabulary
- **Panel** (`0 16pt 40pt rgb(0 0 0 / 0.24)` plus a 1 pt inner `edge`): the floating panel. In AppKit, use the window's own shadow and glass edge; the value records the look to match.
- **Menu** (`0 8pt 24pt rgb(0 0 0 / 0.22)`): the menu bar menu; native `NSMenu` provides this.
- **Control** (`0 1pt 2pt rgb(0 0 0 / 0.12)`): push buttons and the selected segment; native.

### Named Rules
**The Flat Inside Rule.** Nothing inside the panel casts a shadow. Rows, frost, preview and footer are flat; separation is hairlines and tone.

## Shapes

Concentric, softly rounded native geometry: the panel at 16 pt, the search field at 10 pt, rows and the menu at 8 pt, the segmented track at 7 pt with a 5 pt thumb, buttons at 6 pt, frost and menu items at 4 pt, search-match marks at 2 pt. Inner radii shrink as elements nest. Borders are 1 pt hairlines; the frost carries a 1 pt light top edge.

## Components

### Buttons
- **Shape:** native push button (6 pt radius), 24 pt tall, 8 pt sides.
- **Style:** native `NSButton` in the small/regular control size; the mock only approximates it. Used in the permission banner ("Open Settings") and empty states.
- **Focus:** the system focus ring.

### Search Field
- **Style:** native search field, 32 pt, 10 pt radius, paper fill, 1 pt line border, 16 pt magnifier glyph in muted.
- **Focus:** focused on open; the system accent focus ring (a soft 3 pt halo in the mock).
- **Matches:** matched characters in results are semibold, underlined, on a `line` tint (2 pt radius); on a selected row the tint is black at 20 %.

### Segmented Filter
- **Style:** native segmented control, 24 pt, five equal segments, secondary type; the current segment is semibold on paper with the native thumb shadow.

### List Row
- **Default:** 32 pt, transparent, 8 pt radius; app icon, optional semibold label (max ~55 % of the row), content, relative time.
- **Selected:** filled native selection in the system accent, text and icons switch to the selection ink. There is no hover state; selection follows the keyboard.

### Frost (signature)
The frost replaces content for secrets and, in share mode, for every text preview.
- **Inline frost (in a row):** 24 pt tall, 4 pt radius, decoy glyphs (15 pt semibold, 1 pt tracking, 2.5 pt blur, faded out at the trailing edge) under the veil and 1 pt frost edge, with the mask label `•••• · N characters` on top in ink.
- **Pane frost (in the preview):** the whole preview area, decoys at 17 pt with a 14 pt blur at 40 % opacity, the veil mixed 78 % toward paper, and the mask label plus a short callout centered.
- **Decoys are synthetic glyphs**, never the secret's text, so the secret is not present under the blur.

### Defrost Wipe (signature motion)
⌘Y (after Touch ID) wipes the frost off one item from left to right in about 180 ms with a strong ease-out (`cubic-bezier(0.16, 1, 0.3, 1)`), shows the content for 5 s while a 2 pt hairline drains left to right along the bottom of the row or the top of the preview, then frosts it again. Under Reduce Motion the wipe becomes a 180 ms crossfade and the hairline does not animate.

### Share Strip
28 pt full-width amber band at the top of the panel, semibold 12 pt in `neutral-10`. Left: `Share mode · previews hidden · 2 secrets` (exact counts). Right: the shortcut to turn it off. While it is on, the preview pane is frosted and images are blurred; labels, app names and times stay visible.

### Preview Header and Footer
- **Preview header:** 40 pt, secondary muted type, `App · time · size` on one line.
- **Footer:** 32 pt, key hints (`↩ Paste`, `⌘↩ Copy`, `⌘Y Reveal`, `⌥P Pin`) with the key in ink semibold.

### Menu Bar Item and Menu
- **Icon:** monochrome template image with three states: normal; share mode (amber tint, full opacity); paused (40 % opacity). Share mode wins over paused. The glyph is the Clipnoir mark's menu-bar cut (`design/logo/kit/menubar/`, rules in `design/logo/kit/GUIDE.md`); never rotate or animate it as a loop.
- **Menu:** native `NSMenu`: Open Clipnoir (⇧⌘C), Share mode with a checkmark (⌃⇧⌘C), Pause capture, Ignore next copy, Clear history…, Settings… (⌘,), Quit. Highlight is the system accent.

### App Icons in Rows
16 pt app icons from the source app (`NSWorkspace` icon for the bundle). The colored rounded squares in the mocks are placeholders, not assets.

## Do's and Don'ts

### Do:
- **Do** use system fonts, system materials and native controls; the frost is the only custom surface.
- **Do** keep the accent for selection and focus, and amber for share mode, nothing else.
- **Do** lay frost over synthetic decoy glyphs and always state the length: `•••• · N characters` / `•••• · N ตัว`.
- **Do** keep every size and gap on the 8 pt module (4 pt inside controls): rows 32 pt, footer 32 pt, share strip 28 pt, left column 304 pt.
- **Do** show app icon and relative time on every row; keep the full app name and size for the preview header.
- **Do** give Thai text at least a 24 pt line and truncate horizontally only.
- **Do** honor Reduce Transparency (solid veil, no decoys), Increase Contrast (solid surfaces, ink outlines) and Reduce Motion (crossfade, static hairline).

### Don't:
- **Don't** put the veil over the real text of a secret, at any opacity.
- **Don't** use amber for warnings, pins or anything other than share mode; don't use the accent as decoration.
- **Don't** hard-code system blue; follow the user's accent color.
- **Don't** add shadows inside the panel.
- **Don't** let the panel look like a web page or a dark "hacker" tool: no custom display fonts, no neon, no terminal styling.
