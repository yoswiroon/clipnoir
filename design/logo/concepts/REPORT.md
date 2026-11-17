## Done

Built A/B/C in black on transparent, with preserved v1 and v2 masters and dedicated 16–18 px cuts. Completed two audit/preview/render/refinement loops. All source geometry is original, constructed from primitives; no library paths were reused.

- A: `a-symbol-v2.svg`, `a-small.svg`. Widened the board, narrowed the clip and moved the four dots inward to eliminate v1's dot/frame collisions. Small cut reduces dot radius from 12 to 10 to preserve separation.
- B: `b-symbol-v2.svg`, `b-small.svg`. Widened both 45-degree glints and added a short document line. Small cut removes the line and separates the glints further. Continuous perimeter avoids a broken-sheet silhouette.
- C: `c-symbol-v2.svg`, `c-small.svg`. Reduced the inner disc radius/offset, broadened horizontal terminals and shifted the mark right optically. Small cut thickens the rim further. The right-facing opening reads as C in my inspection, without a G crossbar or pointed moon tips.

## Files changed

Only new files under `design/logo/concepts/`: nine concept SVGs, `preview-v1.html`, `preview.html`, `craft-review.svg`, `craft-review.png`, `audit.txt`, this report and PNG inspection renders in `renders-v1/`, `review-v1/`, `review-v2/`, `review-16/`. The craft sheet is a test artifact, not a logo master. No kit or app-icon tile produced.

## How I verified (commands + results)

Script prefix: `/Users/matcha/.codex/skills/logo-design/scripts/`.

- `python3 <prefix>search_library.py --subject clipboard` / `glass` / `crescent`: 0 / 9 / 4 results. Crescent references highlight the generic-moon risk. Studied Framer, Patreon and Kotlin SVG construction for primitive economy only; no tracing. This is a limited library check, not competitor or trademark clearance.
- `python3 <prefix>svg_audit.py design/logo/concepts/*-symbol-v*.svg design/logo/concepts/*-small.svg`: final results in `audit.txt`; all nine score 98–99, no WARN or FAIL. The no-title INFO is retained because the requested SVGs contain paths only; current masters and small cuts have root `aria-label`. C's asymmetric-margin INFO is intentional optical positioning, documented in its construction comments. Historical v1 files remain unchanged.
- `python3 <prefix>preview_sheet.py <a/b/c-symbol-v1.svg> --compare-only -o design/logo/concepts/preview-v1.html`, repeated for v2 to `preview.html`: successful. Used comparison-only to exclude the generator's coloured mockups and app-icon tiles; appended a separate greyscale craft test sheet to the final preview.
- `python3 <prefix>render_png.py <SVG files> --out-dir <review directory> --size 256 --bg '#ffffff'`: successful through installed `rsvg-convert`; inspected all three v1 and v2 masters. Also rendered/inspected each small cut at exact 16 px and the craft sheet with 16/18/32 px cuts.
- Craft inspection: no v2 dot/frame collisions; B's negative glints stay inside the perimeter; C has blunt, open terminals. Mirror and 180-degree views reveal no apparent unintended symbol. Reversal keeps holes open, though white looks slightly heavier. A remains the most literal, B can read as glass alone in its small cut, C is clearest at small size but less distinctive as a generic initial. Small A's dot row needs a human menu-bar check.
- Python XML assertions: PASS for all nine SVGs (256 viewBox, path-only elements, solid black, evenodd, closed outlines, construction comment).
- `git diff --check`: exit 0. No application code changed; Swift tests are not relevant to these assets.

## Not verified / needs the lead

Actual macOS template rendering at 16–18 pt, Retina/non-Retina menu-bar appearance, independent first-glance letter/glass reading, competitor shelf comparison and peer visual comparison remain for the lead. HTML was generated but not browser-inspected; its SVG craft sheet was rendered and inspected. No app launch, permissions, signing or system settings touched.

## Follow-ups

After concept review, assess A's dot separation in the menu bar and whether B communicates a document sufficiently in the reduced cut. C should receive a broader originality review before adoption. Colour, reversed production masters, lockups, app-icon tile and kit remain outside L1.
