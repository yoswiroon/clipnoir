## Done

Refined the selected round C direction in two weights, each with three-dot master/@2x and two-dot @1x cuts. No kit, tile, colour or application integration. All files present before this task remain byte-for-byte unchanged; the first L4 construction pass is also preserved under `e4-firstpass/`.

- **E4-arc-32:** `e4-arc-32-symbol.svg`, `e4-arc-32-menubar.svg`, `e4-arc-32-menubar-1x.svg`. Master restores the selected v2 stroke weight, with a 180-degree solid arc and three larger dots; menu cuts use stroke 40. **My preferred weight:** clearer dots and a stronger C at 32 px. At 16 px the two-dot cut remains recognisable but can still suggest a status indicator.
- **E4-arc-26:** `e4-arc-26-symbol.svg`, `e4-arc-26-menubar.svg`, `e4-arc-26-menubar-1x.svg`. Master uses a 195-degree solid arc and three dots; menu cuts use stroke 36. More restrained at 64 px, and I read C first at 32 px, but its dots are less assertive than 32's. At 16 px it has slightly less presence and retains the same circular-status risk.

### Construction

All start at -45 degrees and end their dotted run at a dot centre of +45 degrees: a 90-degree centreline aperture. All dots within a drawing have equal diameter and full opacity; solids have constant width, with no fading or taper. Each construction comment explicitly prohibits rotating or animating the glyph as a loop. Rotated views in the sheet are static diagnostic tests only.

| File suffix | Outer / inner radius | Stroke / dot diameter | Solid sweep | Dot centre angles, degrees | Equal clear gap, units |
|---|---:|---:|---:|---|---:|
| 32-symbol | 104 / 72 | 32 / 34 | 180.000° | 112.308, 78.654, 45 | 16.949 |
| 26-symbol | 104 / 78 | 26 / 28 | 195.000° | 100.823, 72.911, 45 | 15.893 |
| 32-menubar | 104 / 64 | 40 / 43 | 159.759° | 128.215, 86.608, 45 | 16.668 |
| 26-menubar | 104 / 68 | 36 / 39 | 168.964° | 120.950, 82.975, 45 | 16.962 |
| 32-menubar-1x | 104 / 64 | 40 / 43 | 159.759° | 106.218, 45 | 42.541 |
| 26-menubar-1x | 104 / 68 | 36 / 39 | 168.964° | 101.011, 45 | 41.764 |

The master dot diameters are 6.25% and 7.69% above stroke. Master clear gaps are approximately 0.50 and 0.57 times dot diameter. The last dot is on the lower terminal; the solid-to-first-dot gap matches every inter-dot gap. The solid sweep differs between weights because fixed outer radius, larger dots, equal gaps and fixed aperture cannot all retain identical dot angles. The master solid-to-dotted-run ratio is approximately 1.78 and 2.33 when measuring the dotted run from the solid cap to the far edge of the final dot; these bracket the requested roughly 2:1 proportion.

Spacing math: with centreline radius R and angular pitch p, centreline arc pitch is R*p = diameter + nominal arc-length gap. Actual visible gap is 2*R*sin(p/2) - diameter. I solve the radial cap position against that visible gap, not against a visually unequal arc-length approximation. The second pass solved for clean master cap angles of 135 and 120 degrees, eliminating first-pass near-angle warnings while retaining equal visible gaps. `e4-geometry.json` records the unrounded values.

The @2x cuts need shorter solid sweeps to fit three heavier dots with the same open aperture. Each @1x cut uses the exact same solid path, centre and aperture as its corresponding @2x cut; only the two-dot distribution changes. @2x clear gaps are approximately 2.08 / 2.12 px at 32 px. @1x gaps are approximately 2.66 / 2.61 px at 16 px.

Horizontal outer bounds are centred at x=133, 5 units right of the canvas centre. Master/@2x vertical extents are centred at y=126, slightly above geometric centre. @1x placement is deliberately locked to its @2x counterpart rather than shifting when the middle dot is removed.

## Files changed

New additions under `design/logo/concepts/` only:

- Six requested `e4-arc-<weight>-{symbol,menubar,menubar-1x}.svg` files.
- `craft-review-e4.svg/png`, `e4-size-review.svg/png`, `preview-e4.html`.
- `audit-e4.txt`, `e4-geometry.json`, `e4-preserved-files.json`, `build-e4.py`, `build-e4-final.py`, this report; preserved first-pass SVGs, renders, audit and geometry in `e4-firstpass/`.

Craft sheet columns: E v2 / E3-arc / E4-arc-32 / E4-arc-26. First four rows are actual 512 px masters: normal, mirrored, 180-degree rotation, reversed. Below them, five rows on white then the same five on black: master 64, master 32, menu cut 32, menu cut 36, @1x cut 16. Earlier concepts use their existing small cuts for reference. The 2048 by 3008 PNG preserves actual pixel sizes; `e4-size-review.png` repeats the size rows in a more compact 1024 by 960 sheet.

## How I verified (commands + results)

Script prefix: `/Users/matcha/.codex/skills/logo-design/scripts/`.

- Two construction/audit/render passes: `python3 design/logo/concepts/build-e4.py`, followed by preserved first-pass outputs and `python3 design/logo/concepts/build-e4-final.py`.
- `python3 <prefix>svg_audit.py design/logo/concepts/e4-arc-*.svg`: all six final files score 98/100, no WARN/FAIL. INFO only: no title child because output is paths only (root aria-label retained), and intentional asymmetric margins from optical placement. Initial warnings are retained in `e4-firstpass/audit-e4.txt`; final audit is `audit-e4.txt`.
- `python3 <prefix>render_png.py design/logo/concepts/craft-review-e4.svg -o design/logo/concepts/craft-review-e4.png --width 2048 --height 3008`: successful via installed rsvg-convert. Also rendered `e4-size-review.svg` at 1024 by 960. Inspected full-size masters, mirrored/rotated/reversed views, and actual-size light/dark rows.
- `python3 <prefix>preview_sheet.py <E2 E3 E4-32 E4-26 masters> --compare-only -o design/logo/concepts/preview-e4.html`: successful; no coloured mockups or app-icon tiles.
- Python XML/numeric checks on emitted SVG path coordinates: all six path-only, black, closed, evenodd, correct viewBox and anti-animation comment; equal dot gaps and actual point-to-cap transition gaps agree within 0.03 units after rounding. @2x gaps exceed 2 px at 32 px. Each menu/@1x solid path is byte-identical. Anti-spinner rules verified: no opacity changes, taper or animation elements.
- SHA-256 checks: all 99 files in the initial construction snapshot remain unchanged (including the newly added initial builder); the second-pass snapshot of 113 files also remains unchanged. No pre-task asset was modified.
- `git diff --check`: exit 0. No application code changed; Swift tests not applicable.

Letter test at actual 32 px, subjective visual inspection: **E v2: spinner first; E3-arc: C visible but spinner association first; E4-32: C first; E4-26: C first, less assertive dots.** Neither E4 reading is a guarantee of user recognition. The circular dotted construction still has residual spinner association, especially at 16 px and in menu-bar context.

## Not verified / needs the lead

Independent recognition testing and actual macOS @2x/@1x template rendering, including amber/dimmed states. This round is black-only, with white reversal tests. HTML generated but not browser-inspected; SVG craft sheets were rendered and inspected. No app launch, permissions, signing, installs, downloads, branches or commits.

## Follow-ups

Compare the two weights in the real menu bar; I favour 32 for retaining v2's presence. Confirm the 1x/2x correspondence and residual status-icon association before proceeding. No kit built.
