## Done

Completed the final Thai presentation (seven slides), English compact guide and kit README. Archived the rejected amber-i wordmark. Replaced four menu-bar placeholder glyphs with the approved fill-only paths and removed stale panel-only CSS.

## Files changed

- `presentation/presentation.json`, `presentation.html`, `tool-board.html`, `README.md`, and `slides/slide-01` through `slide-07` (SVG + PNG).
- `GUIDE.md`: idea; complete final-file map; clear space; minimum sizes; HEX/RGB colours and brand exception; menu-bar states; don'ts; trademark status.
- `README.md`: kit map and explicit history/not-for-use designation.
- Moved `clipnoir-wordmark-color-light-amber-i.svg` to `work/k3/clipnoir-wordmark-color-light-amber-i.svg`; previous historical copies remain under work.
- `design/mocks/menubar.html`: four exact inline glyph replacements; unused panel CSS removed. `panel.html` has no Clipnoir menu-bar glyph and remains byte-identical.
- `work/k3/`: reproduction scripts, pre-change mock copy, preservation hashes, audit and check logs.

## How I verified (commands + results)

- `presentation_board.py presentation/presentation.json -o presentation/presentation.html --png-dir presentation/slides`: generated four-slide HTML with software context, six mockups and explicit colour overrides. Browser export failed: Chrome detected but produced no screenshot. Its localised output is preserved as tool-board.html.
- `python3 design/logo/kit/work/k3/slides.py`: rsvg-convert exported seven 1280 × 800 PNG slides from matching SVG sources, including journey, three menu states and palette. The main HTML embeds these exact SVGs.
- Inspected slides 2 (brief/adjectives) and 7 (colours/rules) at full size: Thai vowels and tone marks properly positioned, no visible clipping. Also inspected slide 5's six software mockups; approved amber survives and i tittles remain ink/white. Font stack: installed Thonburi, Sukhumvit Set, sans-serif.
- `svg_audit.py design/logo/kit/*.svg design/logo/kit/appicon/*.svg design/logo/kit/web/*.svg`: no FAIL; existing approved palette/gradient and deliberate white-on-tile warnings only.
- `python3 design/logo/kit/work/k3/check.py`: all 128 concept files, verified ICNS and panel.html byte-identical; four mock glyphs match final paths; state rules match SPEC/DESIGN; body/copy/script unchanged except glyphs.
- `git diff --stat -- design/mocks/menubar.html design/mocks/panel.html`: one file, 8 insertions / 80 deletions. Layout, copy, colours and interactions preserved.

## Not verified / needs the lead

Headless Chrome is present but unusable in this sandbox (no screenshot produced). Both HTML mocks still need light/dark browser renders by Claude. Delivered slide PNGs use rsvg-convert, not browser captures. Existing ICNS was neither regenerated nor modified.

## Follow-ups

The menubar mock's caption still says “Placeholder icon — pending logo design.” It was intentionally retained under the no-copy-changes constraint; lead can update it in a copy pass. No professional trademark search has been completed.
