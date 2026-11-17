## Done

- **D — `d-symbol-v3.svg`, updated `d-small.svg`:** replaced separately shaped arms and left squares with five equal horizontal bands clipped to concentric circular C contours (outer radius 104, counter radius 64). Slats are 32 units high with equal 12-unit gaps; the small cut uses four 40-unit slats with equal 16-unit gaps. The resulting curved silhouette reads as C in my 16/18 px inspection. Risk: stripes can still suggest a segmented letter rather than literal blinds.
- **F — `f-symbol-v3.svg`, updated `f-small.svg`:** retained a 68-unit fold width (38.6 percent of the note width), extended the solid black underside into the face with a radius-24 lower curl, thinned the face outline from 24 to 16 and shortened the single text line. The larger black folded area now dominates the corner. Risk: despite the stronger fold, the silhouette still belongs to the familiar document-icon family.

E2 and G3 are unchanged, including their current small cuts. Earlier D/F masters are untouched; previous canonical small cuts were saved byte-for-byte as `d-small-v1.svg` and `f-small-v1.svg` before updating `d-small.svg` and `f-small.svg`.

## Files changed

Only `design/logo/concepts/`:

- Added `d-symbol-v3.svg`, `f-symbol-v3.svg`, archived `d-small-v1.svg`, `f-small-v1.svg`; updated the two canonical D/F small cuts.
- Added `craft-review-l2-v3.svg/png`, `preview-l2-v3.html`, `audit-l2-r1.txt`, `preserved-l2-r1.json`, this report.
- Review sheet columns: D3, E2, F3, G3. Rows: normal, mirrored, rotated 180 degrees, reversed. Bottom row uses current small cuts at 16/18 px and full masters at 32 px. Prior review sheets remain unchanged.

## How I verified (commands + results)

Script prefix: `/Users/matcha/.codex/skills/logo-design/scripts/`.

- `python3 <prefix>svg_audit.py design/logo/concepts/d-symbol-v3.svg design/logo/concepts/f-symbol-v3.svg design/logo/concepts/d-small.svg design/logo/concepts/f-small.svg`: all four score 98–99; no warnings or failures. INFO notes are title-child absence (path-only files retain root aria-label) and D's unequal margins from the open C silhouette. Results saved in `audit-l2-r1.txt`.
- `python3 <prefix>render_png.py design/logo/concepts/craft-review-l2-v3.svg -o design/logo/concepts/craft-review-l2-v3.png --width 1024 --height 840`: success via installed rsvg-convert. Inspected the rendered sheet, including actual 16/18/32 px, mirrored, rotated and reversed views.
- `python3 <prefix>preview_sheet.py <D3 E2 F3 G3> --compare-only -o design/logo/concepts/preview-l2-v3.html`: success. No coloured mockups or app-icon tiles.
- Python XML checks: PASS for all four revised SVGs (construction comments, 256 viewBox, black paths only, evenodd, closed outlines, no strokes).
- SHA-256 verification against a pre-edit snapshot: PASS, all 21 existing A/B/C/E/G SVG files unchanged byte-for-byte.
- Geometry review: D's five bands share equal height and gap, with exact radius-104 and radius-64 arc boundaries; no square left slats remain. F's 45-degree hinge and radius-24 underside are united into the exterior/counter construction, with no overlay, seam or white-painted flap. F's counter stays out of the folded region.
- `git diff --check`: exit 0. No application code changes, so Swift tests were not relevant.

## Not verified / needs the lead

Independent first-glance recognition of D as blinds and F as a distinctive folded note, plus actual macOS menu-bar template rendering. HTML generated but not browser-inspected; its SVG craft sheet was rendered and inspected. No app launch, signing, permissions, installs, downloads or commits.

## Follow-ups

F remains the more generic of these two concepts despite the stronger black underside. Keep that distinction risk in the next comparison; E/G were intentionally left unchanged.
