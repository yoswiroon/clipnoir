# Clipnoir app icon

Approved noir-amber: dark neutral body, white C arc, decorative amber dots. Body: 824 × 824 at (100,100) on 1024; continuous-corner module 185; 2 px inner rim #30363e; no baked shadow. Physical 16/32 px images use the heavy three-dot menu-bar geometry; 64 px and above use the master.

`Clipnoir.iconset/` contains all ten standard PNG names. All pixels outside the body are transparent; interior alpha is fully opaque; fractional alpha is confined to the antialiased boundary.

## ICNS export status

`iconutil -c icns` returned **Invalid Iconset** for the original set, an sips-normalized copy, and a set decoded by iconutil itself. The reason for the encoder failure is not established.

`Clipnoir.icns` is therefore a compatible directly packed ICNS fallback, not a successful iconutil encoding. It contains the eight PNG-backed modern representations plus legacy RGB/alpha entries for 16/32 px at @1x. The system `iconutil -c iconset` successfully decoded this file, and all ten decoded RGBA images matched the source PNGs exactly. See `work/k2/iconutil-final.txt`, `pack-icns.py` and `check-results.txt`.

Before shipping, the lead should verify the icon in the real app/Finder and can retry:

```sh
iconutil -c icns design/logo/kit/appicon/Clipnoir.iconset -o design/logo/kit/appicon/Clipnoir.icns
```

No app metadata, signing, installation or GUI launch was changed here.
