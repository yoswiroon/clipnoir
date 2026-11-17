## Done

Applied tangent circular fillets to both radial cuts and the requested lowercase terminals. Flat faces, dot centres, dot diameters, bowl joins, colour choices and optical placement remain intact. Regenerated downstream artwork and inspected review-k2.png, including the 512 px comparison and 4x corner zoom. No file required a substitute construction.

## Files changed

53 pre-fillet files moved byte-for-byte into work/k2-flat/. Full list: [moved-files.md](moved-files.md); SHA-256 manifest: [moved.json](moved.json). This includes the previous ICNS, which is archived only.

Fillet radii in each artwork's viewBox units:

| Files | Radius |
|---|---:|
| clipnoir-symbol.svg | 4 |
| clipnoir-symbol-white.svg | 3.88 (existing 3% weight compensation) |
| clipnoir-menubar.svg; clipnoir-menubar-1x.svg | 5 |
| clipnoir-wordmark.svg; -color-light.svg; -color-light-amber-i.svg; clipnoir-lockup-horizontal.svg | 2.5, both symbol-C and lowercase |
| clipnoir-wordmark-white.svg; -color-dark.svg; clipnoir-lockup-horizontal-white.svg | 2.425, both symbol-C and lowercase |
| appicon/appicon.svg; web/clipnoir-app-icon.svg; web/clipnoir-maskable.svg | 10.4338 |
| work/k2-r1/appicon-small.svg (16/32 px iconset renders) | 12.9237 |
| web/favicon.svg; web/clipnoir-favicon.svg | 5 |
| clipnoir-lockup-appicon-horizontal.svg; -black.svg; clipnoir-lockup-appicon-stacked.svg; -black.svg | lettering 2.5; tile glyph 2.5933 |
| clipnoir-lockup-appicon-horizontal-dark.svg; -white.svg; clipnoir-lockup-appicon-stacked-dark.svg; -white.svg | lettering 2.425; tile glyph 2.5933 |

Menu-bar PDF uses r5 source scaled into an 18 pt crop; PNGs use the same ratio at 18 and 36 px. All iconset/web raster radii scale from their source art. All 10 standard iconset images were regenerated; no new ICNS exists.

## How I verified (commands + results)

- `python3 design/logo/kit/work/k2-r1/build.py`: archived finals, constructed filled tangent arcs, exported with rsvg-convert and export_variants.py, generated review sheet.
- `python3 ~/.codex/skills/logo-design/scripts/svg_audit.py design/logo/kit/*.svg design/logo/kit/appicon/*.svg design/logo/kit/web/*.svg`: no FAIL; warnings only for approved tile gradient/palette and deliberate white tile glyphs. Mono tile holes remain evenodd knockouts. Full output: audit.txt.
- `python3 design/logo/kit/work/k2-r1/check.py`: all 14 squircle PNGs passed alpha-zero exterior, opaque interior and edge-only antialiasing; 10 iconset names/sizes checked; maskable PNG fully opaque; favicon dimensions/alpha checked. All 53 archived files and 128 concept files passed SHA-256 checks. Dot paths unchanged.
- Gap measurement evaluates both fillet arcs, their circle/line tangent points and the surviving flat terminal face. Master transition/dot gap: 16.9488 / 16.9488 units; 2x menu: 16.6685 / 16.6685 units. 1x menu transition grows from 42.5414 to 43.2827 against dot gap 42.5414: +0.7413 units, only 0.0463 px at 16 px (0.0647 px in the cropped 18 px export). Visually equal at target size, with no dot moved. Individual corner-point distances are in gap-measurements.json.
- Rendered and visually inspected review-k2.png and the native-size lettering fixture. Terminal faces retain the cut-versus-dot contrast; no joins gained notches. Lettering reads clearly at 24/48 px.

## Not verified / needs the lead

`iconutil -c icns design/logo/kit/appicon/Clipnoir.iconset` failed with “Invalid Iconset” in this sandbox, as before. No ICNS was hand-packed. Claude must encode and verify it outside the sandbox. Native menu-bar and browser colour-scheme behaviour still need GUI checks.

## Follow-ups

At 16 px wordmark height, the C dots still risk reading as punctuation; the small corner change does not remove that existing risk. Amber remains decorative and low contrast on white. No new design changes proposed in this round.
