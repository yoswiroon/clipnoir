## Done

Integrated the approved symbol as the **only C in Clipnoir**, followed by the unchanged K1 `lipnoir` paths. Built the five wordmark treatments, wordmark-only horizontal aliases, tile/wordmark lockups, final noir-amber iconset, ICNS fallback and web icons. Rendered and inspected `review-k2.png` and the 48/24/16 px wordmark check.

Construction:

- Symbol-C uses a uniform **0.625 scale** of the approved geometry, with no redrawing or distortion. Its stroke becomes **20**, matching lowercase 20; white compensation becomes 19.4 on both symbol and letters. Visible symbol height is about **129.55**, versus cap height **128**. Arc top y30 overshoots cap y32 by **2 units**.
- Last C dot ends at x114.51; `l` starts x132: **17.49 units** of clear spacing. K1 lowercase placement, x-height 96, 32-unit descender and both diameter-21.25 i tittles are unchanged. The amber-i alternate recolours only the two tittle subpaths in addition to the C dots.
- Horizontal lockup aliases are byte-identical to the corresponding wordmarks: no extra separate symbol. App-icon lockups use tile body height **204.8 = 1.6 × cap height**, gap **81.92 = 0.4 × tile height**. Horizontal wordmark ink is optically centred on the tile, 2 units above exact ink-bounds alignment. Stacked tile/wordmark share a centreline.
- Monochrome app-icon tiles use **one evenodd compound outline**, with the arc and dots as real transparent knockouts, not white overlays.
- Final icon retains the K1 **1024 / 824 / (100,100) / corner module 185** grid and 58%-body-width glyph. The rim is now **2 px**, inside the body, in **#30363e**. Physical 16/32 px images (including 16@2x) use the heavy menu-bar cut; physical 64 px and above use the master. No shadow.

## Files changed

Exactly one line added to `DESIGN.md` after the One Job Rule: the approved icon/brand decorative-amber exception, with the app UI rule explicitly unchanged.

These six K1 files were **moved, not deleted**, into `design/logo/kit/work/k1/`, preserving their bytes:

- `clipnoir-wordmark.svg`
- `clipnoir-wordmark-white.svg`
- `clipnoir-lockup-horizontal.svg`
- `clipnoir-lockup-horizontal-white.svg`
- `clipnoir-lockup-stacked.svg`
- `clipnoir-lockup-stacked-white.svg`

New/replacement kit assets:

- `clipnoir-wordmark.svg`, `-white.svg`, `-color-light.svg`, `-color-dark.svg`, `-color-light-amber-i.svg`.
- `clipnoir-lockup-horizontal.svg`, `-white.svg` (wordmark-only aliases).
- `clipnoir-lockup-appicon-horizontal.svg` and `clipnoir-lockup-appicon-stacked.svg`, each with additional `-dark`, `-black` and `-white` versions.
- `appicon/appicon.svg`, `appicon-1024.png`, ten files in `Clipnoir.iconset/`, `Clipnoir.icns`, and export-status README.
- `web/`: adaptive `favicon.svg`, PNG favicons at 16/32/48, `favicon.ico`, Apple touch icon, 192/512 icons, opaque maskable 512 icon, source SVGs, manifest, HTML snippet and README. Generic exporter output is retained in `work/k2/web-export-initial/`.
- `review-k2.png`, this report, and working/build/check artifacts under `work/k2/`.

No changes to `design/logo/concepts/`; no other K1 file changed.

## How I verified (commands + results)

- `python3 design/logo/kit/work/k2/build-k2.py`: archived K1, created lettering and appicon PNGs; stopped when iconutil encoding failed. `continue-k2.py` completed the remaining assets; these are one-shot workflow records, not commands to overwrite an existing kit.
- `iconutil -c icns <iconset> -o ...`: **failed with Invalid Iconset**, using relative and absolute paths, sips-normalized PNGs, and even the native decoder's output. All original names/dimensions were correct. The failure cause is unconfirmed.
- `python3 design/logo/kit/work/k2/pack-icns.py`: assembled a compatible ICNS fallback using eight PNG-backed entries and legacy RGB/alpha entries for @1x 16/32. **`iconutil -c iconset` succeeded**, and all ten decoded RGBA images matched the source PNGs exactly. A subsequent native encode still failed. `appicon/Clipnoir.icns` is this verified fallback, **not** an iconutil-encoded file. Logs: `work/k2/iconutil-final.txt`.
- `python3 ~/.codex/skills/logo-design/scripts/export_variants.py <appicon art> --web-icons --icon-bg '#101114' --favicon-source design/logo/kit/clipnoir-menubar.svg --out-dir design/logo/kit/web --name clipnoir --title Clipnoir --only favicon app-icon`: successful; all temporary output confined to kit/work. Then applied approved amber/ink colours, added adaptive CSS, retained heavy fallback favicon geometry and rendered large web icons from the master. Manifest and HTML snippet retain the exporter structure.
- `svg_audit.py` on all final wordmarks, horizontal aliases, app-icon lockups, appicon SVG and web SVGs: **no FAIL**. Wordmarks and mono lockups score **99**, favicon/web maskable variants **97–98**. Coloured icon/tile variants score **74–75**, with expected warnings for the approved gradient, five palette colours including neutral steps, and a deliberate white glyph on an opaque tile. They are not fake holes; the mono versions use true knockouts. Full output: `work/k2/audit-final.txt`.
- `rsvg-convert`: rendered the **1600 × 3244** review sheet, including 96/48/24/16 px wordmarks, light/GitHub-dark headers, stacked colour/knockout variants, 512/128/64/32/16 icons on both desktop tones and real-size light/dark favicon tab mockups. Viewed it and the correctly proportioned wordmark close-up.
- `python3 design/logo/kit/work/k2/check-k2.py`: **PASS** for every final appicon PNG (the ten iconset files plus standalone 1024), and three matching web tile PNGs: alpha 0 outside the reference squircle, 255 in the interior, fractional only at its antialiased boundary. The web maskable PNG is intentionally fully opaque. Favicon PNG dimensions and transparent silhouette checked. ICNS header, chunks and native decoded representations checked.
- Same checker: **all 37 K1 files preserved**, including six relocations; **all 128 concept files unchanged**, with no added/removed files; `DESIGN.md` differs by exactly the one authorized line; lowercase path data unchanged; horizontal alias contains only the wordmark. See `work/k2/check-results.txt`.
- `git diff --check`: exit 0. No application code changed; Swift build/tests were not relevant.

## Not verified / needs the lead

Native **ICNS encoding did not succeed**; only the compatible fallback's native decoding and exact RGBA round trip are verified. The lead should retry encoding in their environment and inspect the installed app/Finder icon before shipping. No signing, app metadata, installation or GUI launch was touched.

Actual browser execution of the favicon media query remains unverified; the CSS is present and the sheet shows explicit light/dark fixtures. PNG/ICO fallback is the light-scheme ink/amber treatment. Web snippet paths assume deployment at the site root.

Letter test: **48 px and 24 px read as Clipnoir to me. At 16 px the name is still decipherable, but the C dots compress into a tiny punctuation-like cluster and the C-to-l join is less immediate.** I would not claim a robust first-glance pass at 16 px without independent review. The coloured variants lose dot contrast on white; the amber-i alternate weakens the distinguishing tittles most at 16 px. The default therefore retains ink/white i tittles.

Amber on white is approximately **2:1**, so these dots are decorative and must never carry meaning. This is recorded in the review sheet and web README and must carry into the later guide. Circular status/spinner association remains an inherited risk of the selected symbol.

## Follow-ups

Lead review of the 16 px symbol-C wordmark and the ICNS fallback in the real app; verify adaptive favicon behaviour in a browser. Carry the decorative-amber constraint and no-loop-animation rule into the usage guide when that guide is commissioned. No app integration, signing, installs, downloads, branches or commits.
