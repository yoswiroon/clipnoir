## Done

Built six new black-only SVGs without changing any existing file. Each master and menu-bar cut uses closed black paths on transparent, a 256-square viewBox, evenodd fill and a construction comment.

- **E3-arc — a round C turns into three dots only along its final lower-right stretch.** Files: `e3-arc-symbol.svg`, `e3-arc-small.svg`. Master: 240-degree solid arc, outer/inner radii 104/84, stroke 20, three diameter-22 dots on radius 94 at equal 20-degree intervals. Small: stroke 40, radii 104/64, two diameter-44 dots on radius 84 at 50-degree spacing; the solid arc shortens to 195 degrees to make room. Audit: 98/100 for both, INFO only. **Risk at 16 px: still reads as a loading/status indicator. Fails my strict C-first test**, even though the C outline itself is identifiable at 32 px. This remains the control, not my recommendation.
- **E3-baseline — the C's curved lower-left stroke becomes a straight four-dot password-mask baseline.** Files: `e3-baseline-symbol.svg`, `e3-baseline-small.svg`. Master: circular upper corner radii 104/80, lower corner radii 56/32, stroke 24; four diameter-26 dots with 12-unit gaps, including solid-to-first-dot gap. Small: stroke 40, upper radii 104/64 and lower 56/16; two diameter-44 dots with 24-unit gaps, including the transition. Audit: 98/100 for both, INFO only. **Passes my 32 px C-first test; preferred direction.** At 16 px the two dots are legible but less explicitly a password mask than the four-dot master; independent reading is still needed.
- **E3-squircle — a softly squared C types its lower arm as a four-dot mask.** Files: `e3-squircle-symbol.svg`, `e3-squircle-small.svg`. Master: outer corner modules 88/56, inner 64/32, nominal straight stroke 24, four diameter-26 dots at 12-unit gaps. Small: nominal stroke 40, inner modules 48/16, two diameter-44 dots at 24-unit gaps. Two cubic segments per corner use .2/.4/.8 control fractions, zero curvature at straight joins and matched first/second derivatives at diagonal joins. Audit: 98/100 for both, INFO only. **Borderline at 32 px: can read as a rounded bracket rather than C, so I do not claim a strict pass.** At 16 px that bracket reading is stronger; spinner association is reduced.

Dots are 10 percent heavier than their respective strokes for arc and all small cuts, and 8.33 percent heavier for baseline/squircle masters. All horizontal extents are centred at approximately x=133: geometric centring plus a 5-unit (1.95 percent canvas-width) rightward optical overshoot. This is an explicit bounds-based optical correction, not a claim that measured ink centroid equals x=133.

## Files changed

New files only under `design/logo/concepts/`:

- The six `e3-*-symbol.svg` / `e3-*-small.svg` files.
- `craft-review-e3.svg/png`: columns arc / baseline / squircle. First four rows show 512 px masters: normal, mirrored, rotated 180 degrees, reversed. Next two rows show small cuts at actual 16/18/32 px on white and black. Last row shows the full masters at 32 px for the separate letter test. PNG is 1536 by 2320, with no downscaling of these test sizes.
- `preview-e3.html`, `audit-e3.txt`, `build-e3.py`, `e3-preserved-files.json`, this report.
- Individual inspection PNGs in `e3-review-32/` (full masters) and `e3-review-16/` (small cuts).

## How I verified (commands + results)

Scripts prefix: `/Users/matcha/.codex/skills/logo-design/scripts/`.

- `python3 <prefix>search_library.py --subject dots`: 29 matches (25 displayed). `--subject letter-c`: no matches; `--subject 'letter C'`: five matches. Closest conceptual neighbours: **Commitizen** (C surrounded by scattered dots), **Segment** (circular arcs, bars and dots), **CodeFactor** (letter assembled from solid bars and dots). Read their local SVG construction. None has this four-dot lower baseline; Commitizen and Segment are especially relevant cautionary comparisons for the arc route. No paths copied or traced; this is a limited library check, not comprehensive clearance.
- `python3 design/logo/concepts/build-e3.py`: generated all six drawings and the craft sheet; verified 65 pre-existing files unchanged. The builder refuses to overwrite outputs.
- `python3 <prefix>svg_audit.py design/logo/concepts/e3-*-symbol.svg design/logo/concepts/e3-*-small.svg`: all six score 98; no WARN/FAIL. INFO only: no title child (path-only output retains root aria-label), and deliberate unequal margins from the 5-unit rightward optical correction.
- `python3 <prefix>render_png.py design/logo/concepts/craft-review-e3.svg -o design/logo/concepts/craft-review-e3.png --width 1536 --height 2320`: successful via installed rsvg-convert; inspected all large, mirrored, rotated, reversed and light/dark small-size treatments.
- `python3 <prefix>render_png.py <three masters> --out-dir design/logo/concepts/e3-review-32 --size 32 --bg '#ffffff'`, and corresponding small-cut command at 16 px: successful; viewed the individual rasters to assess the letter test without relying on a scaled-down contact sheet.
- `python3 <prefix>preview_sheet.py <three masters> --compare-only -o design/logo/concepts/preview-e3.html`: successful; comparison only avoids coloured/app-icon mockups.
- Python checks on emitted SVGs: six path-only black files, closed outlines, dot counts and equal spacing confirmed. Baseline/squircle small clear gaps = 24 units = 1.5 px at 16 px; arc small dot gap = approximately 27 units = 1.69 px. All small strokes are 40 units = 2.5 px at 16 px; dot diameters are 44 units = 2.75 px. Full baseline transitions equal their inter-dot gaps exactly. Squircle cubic first/second derivative continuity verified analytically.
- Final SHA-256 check: all 65 files recorded before generation remain byte-for-byte unchanged.
- `git diff --check`: exit 0. No app code changes; Swift tests not relevant.

## Not verified / needs the lead

Independent first-glance recognition, actual macOS menu-bar template rendering and optical centring in context. HTML generated but not browser-inspected; the actual SVG craft sheet and individual PNGs were rendered and inspected. No app launch, signing, permissions, installs, downloads or commits.

## Follow-ups

Review baseline first. Arc does not resolve the spinner problem; squircle trades that risk for a bracket reading. Confirm that the two-dot menu-bar reduction still communicates masking before proceeding to colour, app-icon tile or a kit; those remain outside L3.
