---
version: 1
slug: "design-mocks-panel-html"
primary_target: "design/mocks/panel.html"
related_targets: ["design/mocks/menubar.html"]
---

# Clipnoir panel and menu bar (design mocks)

- **Mode:** Operate. Native macOS 26 panel, mocked in HTML before it is built in AppKit.
- **Audience and job:** a general Mac user, often mid-meeting with the screen shared, opens the panel with a hotkey for a few seconds, finds an item by typing, and pastes it into the app underneath. They must tell at a glance which items are secret and whether share mode is on.
- **Content:** synthetic, labeled as such: Thai and English text snippets, a URL, an SQL line, an image, a file, two secrets (`AWS staging` from Terminal, a 1Password item), pinned items with labels. No real data.
- **Constraints:** `docs/SPEC.md` §6–§10 (keys, masking copy `•••• · N characters` / `•••• · N ตัว`, share mode, menu bar states); PRODUCT.md voice (short, polite, Apple-like). Must not look like a web page, must not read as a dark "hacker" tool, Thai must stay legible (no clipped vowels or tone marks).
- **Scope:** panel states (normal, search with results, search with no results, secret selected, secret revealed, share mode with one item peeked, empty history, Accessibility not granted, image item, file item, Reduce Transparency) in light and dark; menu bar menu. The menu bar icon is a placeholder until the logo phase.
- **Memorable moment:** the ⌘Y defrost wipe.
- **Open decisions:** final menu bar icon and app icon (logo phase); English vs Thai default for screenshots in the README.

## Direction contract

THESIS: Secrets sit behind frosted glass: you can tell something is there, you can't read it. It refuses the category default of a gray list with bullets and a lock icon.

OWN-WORLD: A macOS 26 Liquid Glass panel on system materials. Frost is a white veil (dark: graphite veil) with a 1 px light edge over decoy glyphs, never over the real text. System accent marks selection only; amber #F2A23A marks share mode only. Neutrals come from one 11-step ramp shared by light and dark. SF Pro, SF Mono for code, the system Thai face. Every size and gap is a multiple of 8 pt (4 pt inside controls).

STORY: The owner opens the panel mid-meeting, sees which items are secret by their frost, finds one by label or app, and pastes. In share mode the amber strip states exactly what is hidden, with counts, so they never wonder.

FIRST VIEWPORT: 720 × 460 panel. Left column 304 pt: focused search field, five-way segmented filter, Pinned then History rows at 32 pt. Right: preview with a header line (app · time · size) over the content. Footer 32 pt with key hints. Share mode adds a 28 pt amber strip across the top.

FORM: Frosted pane, position 1 on the ordered list (chosen as the pick card); seed:600229289a08e765. Signature interaction: ⌘Y wipes the frost off one item left to right in about 180 ms, shows it for 5 s with a draining hairline, then frosts it again; with Reduce Motion it crossfades.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
