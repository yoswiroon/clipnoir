# Clipnoir web icons

`favicon.svg` uses the approved three-dot menu-bar geometry and switches its arc between dark ink and white using `prefers-color-scheme`; its dots remain decorative amber in both schemes. PNG/ICO fallbacks use the light-scheme treatment. Amber on white is about 2:1 contrast and must never carry meaning.

The requested export_variants.py command generated the web manifest, HTML snippet and initial icon set; approved colours were then applied and PWA/Apple images above 64 px use the master geometry. Original exporter output is preserved in work/k2-r1/web-export-initial/. `clipnoir-maskable.svg` is full bleed and opaque for web masking; the macOS art retains transparent padding. The manifest/snippet assumes these files are hosted at the site root.

Never rotate or animate the glyph as a loop.
