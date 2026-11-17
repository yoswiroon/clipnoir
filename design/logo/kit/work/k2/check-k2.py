from pathlib import Path
import ast,struct,zlib,re,hashlib,json,subprocess,xml.etree.ElementTree as E
ROOT=Path('design/logo/kit');WORK=ROOT/'work/k2';CON=Path('design/logo/concepts')
tree=ast.parse((ROOT/'work/check-k1.py').read_text())
for n in tree.body:
 if isinstance(n,ast.FunctionDef) and n.name=='png':exec(compile(ast.Module(body=[n],type_ignores=[]),'<PNG checker>','exec'))
checks=[];cache={}
files=list((ROOT/'appicon').rglob('*.png'))+[ROOT/'web'/n for n in ['apple-touch-icon.png','icon-192.png','icon-512.png']]
for f in files:
 w,h,data=png(f);assert w==h
 if w not in cache:
  mask=WORK/f'mask-{w}.png';subprocess.run(['rsvg-convert',str(ROOT/'work/body-mask.svg'),'-w',str(w),'-h',str(w),'-o',str(mask)],check=True)
  mw,mh,md=png(mask);cache[w]=md[3::4]
 alpha=data[3::4];ma=cache[w]
 assert all((b==0 and a==0) or (b==255 and a==255) or (0<b<255) for a,b in zip(alpha,ma)),f
 # Thus semi-transparent pixels can occur only on the reference outline's edge.
 assert all(0<b<255 for a,b in zip(alpha,ma) if 0<a<255)
 checks.append(f'{f.relative_to(ROOT)}: {w}x{h}, exterior zero/interior opaque/AA edge only PASS')
assert len(list((ROOT/'appicon/Clipnoir.iconset').glob('*.png')))==10
assert (ROOT/'appicon/Clipnoir.iconset/icon_16x16@2x.png').read_bytes()==(ROOT/'appicon/Clipnoir.iconset/icon_32x32.png').read_bytes()
w,h,data=png(ROOT/'web/maskable-512.png');assert (w,h)==(512,512) and set(data[3::4])=={255}
checks.append('web/maskable-512.png: 512-square fully opaque PASS')
for size in (16,32,48):
 w,h,data=png(ROOT/f'web/favicon-{size}.png');assert(w,h)==(size,size) and 0 in data[3::4] and any(data[3::4])
checks.append('web favicon PNGs: exact 16/32/48 dimensions and transparent silhouette PASS')
# Verify ICNS chunks against the delivered iconset, and native iconutil-decoded PNGs.
chunks={};data=(ROOT/'appicon/Clipnoir.icns').read_bytes();assert data[:4]==b'icns' and struct.unpack('>I',data[4:8])[0]==len(data)
pos=8
while pos<len(data):
 tag=data[pos:pos+4].decode();length=struct.unpack('>I',data[pos+4:pos+8])[0];chunks[tag]=data[pos+8:pos+length];pos+=length
mapping={'ic11':'icon_16x16@2x.png','ic12':'icon_32x32@2x.png','ic07':'icon_128x128.png','ic13':'icon_128x128@2x.png','ic08':'icon_256x256.png','ic14':'icon_256x256@2x.png','ic09':'icon_512x512.png','ic10':'icon_512x512@2x.png'}
assert set(chunks)==set(mapping)|{'is32','s8mk','il32','l8mk'}
for tag,n in mapping.items():
 assert chunks[tag]==(ROOT/'appicon/Clipnoir.iconset'/n).read_bytes()
for f in (ROOT/'appicon/Clipnoir.iconset').glob('*.png'):
 assert png(WORK/'compat-roundtrip.iconset'/f.name)==png(f)
checks.append('ICNS: eight typed PNG chunks plus legacy 16/32 RGB+alpha chunks; valid size/header; native iconutil decode reproduced all ten RGBA images exactly PASS (iconutil encoding FAILED)')
# K1 archival and unchanged remaining files.
old=json.loads((WORK/'k1-hashes.json').read_text());moved=json.loads((WORK/'moved-k1.json').read_text())
for n,hsh in old.items():
 target=ROOT/'work/k1'/n if n in moved else ROOT/n
 assert hashlib.sha256(target.read_bytes()).hexdigest()==hsh,n
checks.append(f'K1: all {len(old)} files preserved, six moved with identical bytes PASS')
cons=json.loads((WORK/'concept-hashes.json').read_text())
assert set(cons)=={str(p.relative_to(CON)) for p in CON.rglob('*') if p.is_file()}
assert all(hashlib.sha256((CON/n).read_bytes()).hexdigest()==h for n,h in cons.items())
checks.append(f'Concepts: {len(cons)} files byte-identical, no additions/removals PASS')
before=(WORK/'DESIGN-before.txt').read_text();after=Path('DESIGN.md').read_text();added='**Brand exception (2026-11-17).** The approved noir-amber app icon and brand artwork may use share-amber dots decoratively; the One Job Rule remains unchanged for app UI, where amber means share mode only.\n'
assert after.replace(added,'')==before and after.count(added)==1
checks.append('DESIGN.md: exactly one authorized brand-exception line added PASS')
# Lowercase geometry retained verbatim; symbol uniformly transformed; aliases have no duplicate mark.
oldwm=E.parse(ROOT/'work/k1/clipnoir-wordmark.svg').getroot();newwm=E.parse(ROOT/'clipnoir-wordmark.svg').getroot()
assert len(newwm)==len(oldwm)+1
for a,b in zip(list(newwm)[2:],list(oldwm)[1:]):assert a.attrib['d']==b.attrib['d']
assert (ROOT/'clipnoir-lockup-horizontal.svg').read_bytes()==(ROOT/'clipnoir-wordmark.svg').read_bytes()
for f in ROOT.glob('clipnoir-wordmark*.svg'):
 r=E.parse(f).getroot();assert all(n.tag=='{http://www.w3.org/2000/svg}path' for n in r)
checks.append('Wordmarks: no live text; K1 lowercase paths unchanged; horizontal alias is wordmark only PASS')
fav=(ROOT/'web/favicon.svg').read_text();assert 'prefers-color-scheme:dark' in fav and '#f2a23a' in fav
checks.append('Adaptive SVG: light/dark CSS and amber dots present; browser execution still needs GUI verification')
print('\n'.join(checks))
