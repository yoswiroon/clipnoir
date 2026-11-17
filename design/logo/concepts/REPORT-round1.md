## Done

- A — `a-symbol-v3.svg`: rounded clip shoulders and lower lobes, plus a small rounded slot. The four dots remain separate at 32 px; at 16 px they resolve into a compact mask row. Board and mask geometry retained.
- B — `b-symbol-v3.svg`: replaced the slab with a paper outline and two text lines. Two exact 45-degree negative bands interrupt the outline and lower line. No positive slash, white overlay or mask. Paper is clearer; the broken-file reading remains a risk for human review.
- C — `c-symbol-v3.svg`, followed by `c-symbol-v4.svg`: both subtract an equal-radius disc shifted right and up. V3's 88-unit right offset read too much like a crescent at 16 px in my inspection. Preserved it and made v4 with a 64-unit offset and longer blunt arms. V4 reads more clearly as C while preserving a visibly eccentric shadow curve; recommend reviewing v4.

## Files changed

Only additions under `design/logo/concepts/`: three v3 masters, `c-symbol-v4.svg`, `craft-review-v3.svg/png`, `craft-review-v4.svg/png`, `preview-round1.html`, `audit-v3.txt`, this report. Existing v1/v2 masters, small cuts, reports and review sheets are unchanged.

The requested `craft-review-v3.png` contains A3/B3/C3. Supplemental `craft-review-v4.png` contains A3/B3/C4. Both use the previous layout: normal, mirrored, rotated 180 degrees, reversed; bottom row is 16/18/32 px. This round tests the new masters directly at small sizes rather than showing the old small cuts.

## How I verified (commands + results)

Scripts are under `/Users/matcha/.codex/skills/logo-design/scripts/`.

- `python3 <scripts>/svg_audit.py design/logo/concepts/*-symbol-v3.svg design/logo/concepts/c-symbol-v4.svg`: successful, scores 98–99, no WARN/FAIL. Output saved in `audit-v3.txt`. INFO notes: missing title child (root aria-label retained for path-only masters), and C's unequal margins from its open right side. No automatic recentering applied.
- `python3 <scripts>/render_png.py design/logo/concepts/craft-review-v3.svg -o design/logo/concepts/craft-review-v3.png --size 840`: successful via installed rsvg-convert. Repeated for v4; inspected both rendered sheets.
- `python3 <scripts>/preview_sheet.py design/logo/concepts/a-symbol-v3.svg design/logo/concepts/b-symbol-v3.svg design/logo/concepts/c-symbol-v4.svg --compare-only -o design/logo/concepts/preview-round1.html`: successful. Comparison-only avoids the generator's coloured and app-icon contexts.
- Python XML assertions: all four new masters pass path-only, solid black, closed outlines, evenodd and 256-square viewBox checks.
- `git diff --check`: exit 0.
- Visual inspection: A's slot and rounded tab improve the clip form and reverse cleanly. B preserves paper's white interior and text hierarchy; diagonal interruptions align exactly, but its tiny outline is necessarily fragmented. C3 fails my first-glance C test at 16 px; C4 improves it substantially. Mirror/rotation inspection shows the expected reversed glyphs, with no additional unintended symbol apparent to me.

## Not verified / needs the lead

Independent first-glance reading of B (glass versus broken file) and C4 (C versus crescent); actual macOS menu-bar template rendering. No GUI launch, signing, permission changes, installs, downloads or commits. HTML generated but not browser-inspected; rendered SVG sheets inspected.

## Follow-ups

Review C4 alongside C3 before choosing. If B still reads as broken paper, the interrupted-outline metaphor may need reconsideration. Revised dedicated small cuts can follow direction selection; historical small cuts remain unchanged.
