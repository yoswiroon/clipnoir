# Clipnoir — logo guide

**Idea.** The C’s solid stroke becomes round dots: text becoming hidden secrets. Amber is share mode’s colour in the app; in the brand, amber dots evoke the hidden secrets. This is a decorative brand association, not a security indicator. The approved mark has slightly softened flat terminals (r4 on stroke32), and the symbol is the C in the custom, path-built wordmark. Both i tittles stay ink or white.

## Files and use

Paths below are relative to this folder; suffix groups list all approved variants.

| Final files | Use |
|---|---|
| `clipnoir-symbol.svg`, `clipnoir-symbol-white.svg` | Standalone black / compensated white master |
| `clipnoir-menubar.svg`, `clipnoir-menubar-1x.svg` | Heavy three-dot @2x / two-dot @1x small cuts |
| `clipnoir-wordmark.svg`, `clipnoir-wordmark-white.svg`, `clipnoir-wordmark-color-light.svg`, `clipnoir-wordmark-color-dark.svg` | Black, white, ink/amber on light, white/amber on dark |
| `clipnoir-lockup-horizontal.svg`, `clipnoir-lockup-horizontal-white.svg` | Exact wordmark aliases; no extra symbol |
| `clipnoir-lockup-appicon-horizontal.svg`, `…-dark.svg`, `…-black.svg`, `…-white.svg` | Tile + wordmark: colour on light/dark, mono black/white |
| `clipnoir-lockup-appicon-stacked.svg`, `…-dark.svg`, `…-black.svg`, `…-white.svg` | Same four treatments, vertically stacked |
| `menubar/clipnoir-menubar.pdf`, `menubar/clipnoir-menubar-18.png`, `menubar/clipnoir-menubar-18@2x.png` | AppKit template assets; see `menubar/README.md` |
| `appicon/appicon.svg`, `appicon/appicon-1024.png`, `appicon/Clipnoir.icns` | Noir-amber macOS icon; ICNS verified on macOS 26.6 |
| `appicon/Clipnoir.iconset/icon_{16,32,128,256,512}x{16,32,128,256,512}{,@2x}.png` | Ten paired standard sizes, e.g. `icon_16x16@2x.png`; same width/height index |
| `web/favicon.svg`, `web/clipnoir-favicon.svg`, `web/favicon.ico`, `web/favicon-{16,32,48}.png` | Adaptive SVG / static fallback / browser icons |
| `web/clipnoir-app-icon.svg`, `web/apple-touch-icon.png`, `web/icon-192.png`, `web/icon-512.png` | Web and home-screen icon artwork |
| `web/clipnoir-maskable.svg`, `web/maskable-512.png` | Opaque maskable web icon |
| `web/site.webmanifest`, `web/head-snippet.html` | Integration examples; adjust site-root paths |

## Space and size

Keep **one dot diameter** clear around the visible symbol or wordmark: 34/256 symbol units; 21.25 wordmark units, scaled with the artwork. Keep lockups’ internal spacing fixed. Use the symbol master at **64 px and above** and menu-bar cuts below 64 px: three dots at 32–36 px, two dots for 16–18 px @1x. Use supplied app-icon exports at their intended sizes.

The wordmark must be **at least 24 px tall**. Its C dots read as punctuation at 16 px; below 24 px use the app icon or plain text “Clipnoir”. Do not type a replacement for the custom wordmark. Print minimum sizes have not been proofed.

## Colours

| Colour | HEX | RGB |
|---|---|---|
| Noir | `#101114` | 16, 17, 20 |
| Dark body | `#1c1e22` | 28, 30, 34 |
| Inner rim | `#30363e` | 48, 54, 62 |
| White | `#ffffff` | 255, 255, 255 |
| Share amber | `#F2A23A` | 242, 162, 58 |

Amber on white is about **2:1**: decorative only, never meaningful by itself. Use colour-light on white and colour-dark on dark; mono versions are available. In app UI, amber means **share mode only** under DESIGN.md’s One Job Rule. The recorded brand exception permits decorative amber dots in the icon and brand artwork, never amber i tittles.

## Menu bar

Normal: template image. Share mode: the **whole glyph amber, full opacity**. Paused: template at **40% opacity**. **Share mode and paused together: the amber glyph at 40% opacity** (decided 2026-11-23; amber means share mode, dimming means paused). Use the same geometry for all states; let AppKit tint the template.

## Don’ts and ownership

Don’t rotate or animate the glyph as a loop—it reads as a spinner. Don’t fully round the caps, move or resize dots, recolour dots in another hue, or put amber on i tittles. Don’t add shadows or glows, distort the artwork, or put a separate symbol beside the wordmark: its C already is the symbol. Preserve the supplied icon’s subtle body treatment.

No professional trademark search has been completed. Usage questions belong in the project’s GitHub issues; see README.md for the deliverable map. `work/`, studies and review sheets are history, not production artwork.
