from pathlib import Path
import ast,struct,zlib,re,hashlib,json,subprocess,math,xml.etree.ElementTree as E
ROOT=Path('design/logo/kit');WORK=ROOT/'work/k2-r1';CON=Path('design/logo/concepts')
code=(ROOT/'work/k2/check-k2.py').read_text();code=code[code.index('tree='):code.index('# Verify ICNS')];exec(code)
old=json.loads((WORK/'moved.json').read_text())
for n,h in old.items():assert hashlib.sha256((ROOT/'work/k2-flat'/n).read_bytes()).hexdigest()==h,n
checks.append(f'Archive: {len(old)} files moved byte-for-byte PASS')
cons=json.loads((WORK/'concepts.json').read_text());now={str(p.relative_to(CON)):hashlib.sha256(p.read_bytes()).hexdigest() for p in CON.rglob('*') if p.is_file()};assert cons==now
checks.append(f'Concepts: {len(cons)} files unchanged PASS')
for n in ['clipnoir-symbol.svg','clipnoir-symbol-white.svg','clipnoir-menubar.svg','clipnoir-menubar-1x.svg']:
 a=E.parse(ROOT/n).getroot();b=E.parse(ROOT/'work/k2-flat'/n).getroot();assert a[1].attrib['d']==b[1].attrib['d']
checks.append('All symbol and menu dot paths byte-identical PASS')
assert not (ROOT/'appicon/Clipnoir.icns').exists()
checks.append('No new ICNS packed; native iconutil failed, lead must encode iconset')
print('\n'.join(checks));(WORK/'checks.txt').write_text('\n'.join(checks)+'\n')
# Independently measure nearest distance from first dot to the two fillets and surviving flat face.
results=[]
for g in json.loads((CON/'e4-geometry.json').read_text())[:3]:
 a=g['end'];f=g['stroke']/8;ro=g['outer'];ri=g['inner'];ang=math.radians(g['dot_angles'][0])-a;D=(g['R']*math.cos(ang),g['R']*math.sin(ang));dr=g['diameter']/2
 def corner(r,outer):
  cr=r-f if outer else r+f;u=math.sqrt(cr*cr-f*f);c=(u,f);P=(u*r/cr,f*r/cr);L=(u,0)
  # Path lies between circle tangent and line tangent, on the bottom side of fillet centre.
  aa=math.atan2(P[1]-f,P[0]-u);bb=-math.pi/2
  if not outer:aa=aa if aa<bb else aa-2*math.pi
  lo,hi=sorted((aa,bb));samples=[(u+f*math.cos(lo+(hi-lo)*j/10000),f+f*math.sin(lo+(hi-lo)*j/10000)) for j in range(10001)]
  return u,min(math.dist(D,p) for p in samples),math.dist(D,P)-dr,math.dist(D,L)-dr
 o=corner(ro,True);i=corner(ri,False);cap=math.hypot(D[0]-max(i[0],min(o[0],D[0])),D[1]);gap=min(cap,o[1],i[1])-dr
 dotgap=2*g['R']*math.sin(math.radians(g['dot_angles'][0]-g['dot_angles'][1])/2)-g['diameter']
 results.append({'file':g['file'],'radius':f,'before_gap':g['clear_gap'],'after_gap':gap,'dot_gap':dotgap,'outer_circle_and_line_tangent_gaps':o[2:],'inner_circle_and_line_tangent_gaps':i[2:]})
(WORK/'gap-measurements.json').write_text(json.dumps(results,indent=2));print(json.dumps(results,indent=2))
