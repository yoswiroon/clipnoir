## Done

Four original black-only directions, with preserved v1/v2 masters and dedicated small cuts. A3, B3, C4 and all earlier A/B/C assets remain unchanged.

- **D — Privacy blinds:** A C made from closed blind slats keeps onlookers outside. Latest: `d-symbol-v2.svg`, `d-small.svg`. V2 rounds the outer arm corners; the small cut reduces five equal 32-unit slats/12-unit gaps to three equal 48-unit slats/24-unit gaps. I read C at 16–18 px, with no right crossbar; risk: it can feel like a segmented bracket rather than blinds.
- **E — C into dots:** The lower half of a C turns into a four-dot privacy mask. Latest: `e-symbol-v2.svg`, `e-small.svg`. V2 enlarges dots from radius 14 to 16, changes equal angular spacing from 30 to 35 degrees, and aligns the final dot with the lower terminal at 45 degrees. All four lie on the radius-88 stroke centreline. The small cut uses three larger dots. Risk: the discontinuity can suggest a loading indicator; the meaning is clearest at 32 px and above.
- **F — Turned corner:** A folded note exposes a generous black underside. Latest: `f-symbol-v2.svg`, `f-small.svg`. V2 enlarges the flap from 64 to 68 units (36.4 to 38.6 percent of note width) and removes the second text line; small cut removes both lines. Risk: although the fold dominates, this remains closest to a conventional document icon.
- **G — Shutter:** A straight sliding cover hides half of a camera lens. Latest: `g-symbol-v3.svg`, `g-small-v2.svg` (historical `g-small.svg` retained). V2 replaced v1's pill track with a squared track and larger lens; it still read as battery/pause. V3 exposes the round lens above/below the cover, makes the track taller and uses one grip. Risk: the lens/cover may still read as a mechanical control or flashlight rather than a webcam shutter; human recognition testing is needed.

## Files changed

Only additions under `design/logo/concepts/`:

- D/E/F v1/v2 masters, G v1/v2/v3 masters, D/E/F/G small cuts and G's revised small cut: 14 SVGs.
- `craft-review-l2.png` and `.svg`: final D2/E2/F2/G3 sheet. Columns D/E/F/G; rows normal, mirrored, 180-degree rotation, reversed. Bottom row: 16/18 px small cuts and 32 px full masters, all at actual pixel sizes.
- Preserved `craft-review-l2-v1.svg/png` and `craft-review-l2-v2.svg/png`.
- `preview-l2-v1.html`, `preview-l2.html` (v2), `preview-l2-final.html` (latest).
- `audit-l2-v1.txt`, `audit-l2.txt` (v2), `audit-l2-final.txt`.
- `build-l2.py` records original v1/v2/small geometry and refuses overwrites; G3 geometry is documented directly in its SVG construction comment. This report.

## How I verified (commands + results)

Scripts prefix: `/Users/matcha/.codex/skills/logo-design/scripts/`.

- `python3 <prefix>search_library.py --subject <subject>`: blinds 0, stripes 6, dots 29 (25 displayed), folded corner 0, camera 2. Reviewed subject descriptions for similar striped/dotted/camera treatments; no library paths copied. This is a limited subject check, not a comprehensive originality clearance.
- `python3 design/logo/concepts/build-l2.py v1`, then `v2`: generated immutable iterations and review SVGs. G received a further preserved refinement after visual inspection.
- `python3 <prefix>svg_audit.py design/logo/concepts/[defg]-symbol-v*.svg design/logo/concepts/[defg]-small*.svg`: all 14 score 98–99; no WARN/FAIL. Final output in `audit-l2-final.txt`. INFO only: missing title child because masters are path-only (root aria-label is present); unequal horizontal margins on open D/E letterforms. Those margins were visually reviewed and retained.
- `python3 <prefix>preview_sheet.py <four masters> --compare-only -o <preview file>`: successful for v1, v2 and latest. Comparison-only omits coloured mockups and app-icon tiles.
- `python3 <prefix>render_png.py <craft SVG> -o <craft PNG> --width 1024 --height 840`: successful using installed rsvg-convert for all three passes; inspected each sheet. Final sheet is exact 1024 by 840 so bottom-row sizes remain true 16/18/32 px.
- Python XML assertions: PASS for 14 masters/cuts (construction comment, 256 viewBox, black paths only, closed filled outlines, evenodd, no strokes). Numerical verification of E2: four radius-16 dots lie on the radius-88 centreline with equal 35-degree angular spacing, allowing 0.02-unit/degree rounding tolerance.
- Craft pass: D keeps an open right side without an equals/G crossbar; E's arc and dots remain separate and visible at 32 px; F's fold/frame union has no seam; G's circular lens protrudes visibly beyond the straight cover. Mirrored, rotated and reversed views inspected; no additional unintended symbol apparent beyond the risks above. White reversals look slightly heavier but counters remain open. G's small track-to-cover gap is the tightest detail.
- `git diff --check`: exit 0. No app code changed; Swift tests not relevant.

## Not verified / needs the lead

Independent first-glance letter/metaphor tests, actual macOS template rendering at 16–18 pt, competitor shelf/peer visual comparison and broader originality review. HTML was generated but not browser-inspected; SVG craft sheets were rendered and inspected. No app launch, signing, permissions, installs, downloads, branches or commits.

## Follow-ups

Compare D/E against retained A3/B3/C4. E connects most directly to the masking behaviour; D has the strongest simplified letter silhouette. F needs distinction beyond a document icon; G still needs confirmation that people recognise the webcam cover. Colour, kit, app-icon tiles and production integration remain outside L2.
