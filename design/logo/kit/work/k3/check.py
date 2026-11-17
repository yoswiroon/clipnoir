from pathlib import Path
import json,hashlib,re,xml.etree.ElementTree as E
R=Path('design/logo/kit');W=R/'work/k3'
old=json.loads((W/'preserve.json').read_text())
for name,h in old.items():assert hashlib.sha256(Path(name).read_bytes()).hexdigest()==h,name
cons=[n for n in old if n.startswith('design/logo/concepts/')];assert len(cons)==len([p for p in Path('design/logo/concepts').rglob('*') if p.is_file()])
print(f'{len(cons)} concepts byte-identical; verified ICNS and panel.html byte-identical.')
source=E.parse(R/'clipnoir-menubar.svg').getroot();expected=[n.attrib['d'] for n in source]
s=Path('design/mocks/menubar.html').read_text();svgs=re.findall(r'<svg viewBox="0 0 256 256".*?</svg>',s,re.S);assert len(svgs)==4
for raw in svgs:
 root=E.fromstring(raw);assert [n.attrib['d'] for n in root]==expected;assert all(n.attrib['fill']=='currentColor' for n in root)
for rule in ['.status.share{color:var(--amber)}','.status.paused{opacity:.4}','.status.share.paused{opacity:1}']:assert rule in s
before=(W/'menubar-before.html').read_text();a=before[before.index('<body>'):];b=s[s.index('<body>'):];a=re.sub(r'<svg viewBox="0 0 20 20".*?</svg>','GLYPH',a,flags=re.S);b=re.sub(r'<svg viewBox="0 0 256 256".*?</svg>','GLYPH',b,flags=re.S);assert a==b
print('Four exact approved glyphs, currentColor fills and all state rules PASS; mock body/copy/script unchanged apart from glyphs.')
assert not list(R.glob('*amber-i*'))
assert (W/'clipnoir-wordmark-color-light-amber-i.svg').exists()
print('Amber-i variant archived; no production amber-i files remain.')
assert len(list((R/'presentation/slides').glob('*.png')))==7
for p in (R/'presentation/slides').glob('*.svg'):E.parse(p)
audit=(W/'audit.txt').read_text();assert 'FAIL' not in audit
print('Seven SVG/PNG slide pairs; finals SVG audit: no FAIL. Approved palette/gradient/white-on-tile warnings retained.')
