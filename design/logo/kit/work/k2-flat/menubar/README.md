# Clipnoir menu-bar artwork — M1 integration

Use these as template images: black RGB with alpha, no baked background or state colour.

| File | Representation | Artwork |
|---|---|---|
| `clipnoir-menubar.pdf` | Vector, 18 × 18 pt page | Approved @2x cut, three dots |
| `clipnoir-menubar-18.png` | 18 × 18 pixels, @1x | Approved two-dot cut |
| `clipnoir-menubar-18@2x.png` | 36 × 36 pixels, @2x | Approved three-dot cut |

Set the `NSImage` logical size to **18 × 18 pt**. For explicit optical switching, assemble the 18 and 36 pixel bitmap representations into the same logical image and let AppKit select the backing-scale representation. Loading the vector PDF at every scale always gives the three-dot cut; it does not automatically switch to the two-dot @1x drawing.

The export viewBoxes trim only source padding and centre the artwork in a square. Ink height is 18 pt, and horizontal bounds are centred. Both source SVGs remain unchanged in the kit root. The source geometry has equal opaque dots and constant stroke weight; the two optical sizes have the same solid arc and aperture.

## States

Apply state at runtime to the same artwork, following `DESIGN.md` and SPEC §10:

1. **Share mode:** tint `share-amber` **#F2A23A**, full opacity. This takes precedence when both share mode and pause are active.
2. **Paused, without share mode:** normal template rendering at **40% opacity**.
3. **Normal:** template rendering at full opacity; let AppKit choose the appropriate appearance colour.

Do not export separate normal/share/paused glyphs. If the chosen AppKit rendering path requires an in-memory tinted image for share mode, derive it from this same alpha mask; do not change geometry. The app-icon colour study's amber dots are not the menu-bar share treatment: share mode tints the entire menu-bar glyph.

**Never rotate or animate the glyph as a loop.** It is a brand mark, not an activity indicator.

The PDF was exported with `rsvg-convert -f pdf -w 18pt -h 18pt`; it contains vector paths, not embedded bitmap image resources. PNGs were checked for black-only RGB plus alpha and exact 18/36 pixel dimensions. Actual AppKit template tinting, backing-scale selection and status-item alignment still need a native GUI check by the lead.
