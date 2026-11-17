from pathlib import Path
import ast,math,re,json,hashlib,shutil,subprocess,html,os,sys
ROOT=Path('design/logo/kit');WORK=ROOT/'work/k2-r1';OLD=ROOT/'work/k2-flat';CON=Path('design/logo/concepts')
for n in ast.parse((ROOT/'work/build-k1.py').read_text()).body:
 if isinstance(n,ast.FunctionDef) and n.name in ('svg','path','extract','transform','squircle'):exec(compile(ast.Module(body=[n],type_ignores=[]),'helpers','exec'))
def save(n,s):
 p=ROOT/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(s)
def render(s,t,z):
 p=ROOT/t;p.parent.mkdir(parents=True,exist_ok=True);subprocess.run(['rsvg-convert',str(ROOT/s),'-w',str(z),'-h',str(z),'-o',str(p)],check=True)
assert not OLD.exists(),'Archive already exists'
files=list(ROOT.glob('*.svg'))+[ROOT/'review-k2.png']
for folder in ('appicon','menubar','web'):files+= [p for p in (ROOT/folder).rglob('*') if p.is_file()]
manifest={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
save('work/k2-r1/moved.json',json.dumps(manifest,indent=2))
save('work/k2-r1/concepts.json',json.dumps({str(p.relative_to(CON)):hashlib.sha256(p.read_bytes()).hexdigest() for p in CON.rglob('*') if p.is_file()},indent=2))
for p in files:
 dest=OLD/p.relative_to(ROOT);dest.parent.mkdir(parents=True,exist_ok=True);p.rename(dest)
def pair(p):return f'{p[0]:.6f} {p[1]:.6f}'
geometry=json.loads((CON/'e4-geometry.json').read_text())
def arc(g,white=False):
 f=g['stroke']*(.97 if white else 1)/8;ro=g['outer']-(.48 if white else 0);ri=g['inner']+(.48 if white else 0);cx=128+g['dx'];cy=128+g['dy']
 def corner(a,sign,r,outer):
  er=(math.cos(a),math.sin(a));t=(-sign*math.sin(a),sign*math.cos(a));cr=r-f if outer else r+f;u=math.sqrt(cr*cr-f*f)
  c=(cx+u*er[0]+f*t[0],cy+u*er[1]+f*t[1]);l=(cx+u*er[0],cy+u*er[1]);p=(cx+(c[0]-cx)*r/cr,cy+(c[1]-cy)*r/cr)
  return p,l,c
 so,si=corner(-math.pi/4,-1,ro,True),corner(-math.pi/4,-1,ri,False)
 eo,ei=corner(g['end'],1,ro,True),corner(g['end'],1,ri,False)
 fa=lambda p:f'A{f} {f} 0 0 0 {pair(p)}'
 d=f'M{pair(so[0])} A{ro} {ro} 0 0 0 {pair(eo[0])} {fa(eo[1])} L{pair(ei[1])} {fa(ei[0])} A{ri} {ri} 0 0 1 {pair(si[0])} {fa(si[1])} L{pair(so[1])} {fa(so[0])} Z'
 return d
for name,g,white in [('clipnoir-symbol.svg',geometry[0],False),('clipnoir-symbol-white.svg',geometry[0],True),('clipnoir-menubar.svg',geometry[1],False),('clipnoir-menubar-1x.svg',geometry[2],False)]:
 raw=(OLD/name).read_text();old=extract(raw)[0];raw=raw.replace(old,arc(g,white));raw=raw.replace('<!--','<!-- K2-r1: true tangent terminal fillets, radius '+str(g['stroke']*(.97 if white else 1)/8)+'; flat faces retained, dots unchanged. ',1);save(name,raw)
def lower(ds,rev):
 q=.3 if rev else 0;f=(20-2*q)/8
 def rounded(x,y,w,h):
  x+=q;w-=2*q
  return f'M{x+f} {y} H{x+w-f} A{f} {f} 0 0 1 {x+w} {y+f} V{y+h-f} A{f} {f} 0 0 1 {x+w-f} {y+h} H{x+f} A{f} {f} 0 0 1 {x} {y+h-f} V{y+f} A{f} {f} 0 0 1 {x+f} {y} Z'
 out=[rounded(132,32,20,128)]
 for i,x in [(1,170),(2,542)]:out.append(rounded(x,64,20,96)+' '+ds[i].split(' Z ',1)[1])
 # Preserve bowl joins and holes verbatim.
 p=ds[3];m=re.search(r'V (\S+) A (.*?) V 192',p);left=210+q;right=230-q
 out.append(f'M{left+f} 64 H{right-f} A{f} {f} 0 0 1 {right} {64+f} V {m[1]} A {m[2]} V{192-f} A{f} {f} 0 0 1 {right-f} 192 H{left+f} A{f} {f} 0 0 1 {left} {192-f} V{64+f} A{f} {f} 0 0 1 {left+f} 64 Z '+p.split(' Z ',1)[1])
 def stem_start(x):
  l=x+q;r=x+20-q
  return f'M{l+f} 160 A{f} {f} 0 0 1 {l} {160-f} V{64+f} A{f} {f} 0 0 1 {l+f} 64 H{r-f} A{f} {f} 0 0 1 {r} {64+f}',l,r
 d,l,r=stem_start(324);orig=ds[4];m=re.search(r'V (70\.\d+) A (.*?) V 160 H (\S+) V 106 A (.*?) V 160 Z',orig)
 rr=408-q;il=388+q
 out.append(d+f' V {m[1]} A {m[2]} V{160-f} A{f} {f} 0 0 1 {rr-f} 160 H{il+f} A{f} {f} 0 0 1 {il} {160-f} V106 A {m[4]} V{160-f} A{f} {f} 0 0 1 {r-f} 160 H{l+f} Z')
 out.append(ds[5])
 d,l,r=stem_start(582);ro=42-q;ri=22+q;cx=624;cy=106;x=640
 def end(rad,outer):
  cr=rad-f if outer else rad+f;c=(x-f,cy-math.sqrt(cr*cr-(x-f-cx)**2));p=(cx+(c[0]-cx)*rad/cr,cy+(c[1]-cy)*rad/cr);return p,(x,c[1])
 op,ol=end(ro,True);ip,il=end(ri,False);join=re.search(r'V (70\.\d+)',ds[6])[1]
 out.append(d+f' V{join} A{ro} {ro} 0 0 1 {pair(op)} A{f} {f} 0 0 1 {pair(ol)} L{pair(il)} A{f} {f} 0 0 1 {pair(ip)} A{ri} {ri} 0 0 0 {r} 106 V{160-f} A{f} {f} 0 0 1 {r-f} 160 H{l+f} Z')
 return out
for suffix,rev,ink,dots,ai in [('',False,'#000000','#000000',False),('-white',True,'#ffffff','#ffffff',False),('-color-light',False,'#101114','#f2a23a',False),('-color-dark',True,'#ffffff','#f2a23a',False),('-color-light-amber-i',False,'#101114','#f2a23a',True)]:
 old=(OLD/('clipnoir-wordmark'+suffix+'.svg')).read_text();base=extract((OLD/('clipnoir-wordmark'+('-white' if rev else '')+'.svg')).read_text());symbol=extract((ROOT/('clipnoir-symbol'+('-white' if rev else '')+'.svg')).read_text())
 body=path(transform(symbol[0],.625,-41.39*.625,30-22.36*.625),ink)+path(base[1],dots)
 for i,d in enumerate(lower(base[2:],rev)):
  if ai and i in (1,2):a,b=d.split(' Z ',1);body+=path(a+' Z',ink)+path(b,dots)
  else:body+=path(d,ink)
 comment=re.search(r'<!--(.*?)-->',old,re.S)[1]+' K2-r1: tangent terminal fillets r2.5 (r2.425 in compensated white), interior bowl joins and all circles unchanged.'
 save('clipnoir-wordmark'+suffix+'.svg',svg('0 24 648 176',body,comment))
for s in ('','-white'):save('clipnoir-lockup-horizontal'+s+'.svg',(ROOT/('clipnoir-wordmark'+s+'.svg')).read_text())
for small in (False,True):
 raw=(ROOT/'work/k2/appicon-small.svg' if small else OLD/'appicon/appicon.svg').read_text();ds=extract(raw);g=geometry[1 if small else 0];sc=824*.58/(184.90 if small else 183.22)
 raw=raw.replace(ds[2],transform(arc(g),sc,512-128*sc,504-126*sc)).replace('<!--','<!-- K2-r1 tangent glyph fillets at 12.5 percent of stroke. ',1)
 save('work/k2-r1/appicon-small.svg' if small else 'appicon/appicon.svg',raw)
for base in (16,32,128,256,512):
 for backing in (1,2):
  size=base*backing;name=f'icon_{base}x{base}'+('@2x' if backing==2 else '')+'.png';render('work/k2-r1/appicon-small.svg' if size<=32 else 'appicon/appicon.svg','appicon/Clipnoir.iconset/'+name,size)
shutil.copyfile(ROOT/'appicon/Clipnoir.iconset/icon_512x512@2x.png',ROOT/'appicon/appicon-1024.png')
# No manually packed ICNS. Native attempt is a diagnostic only, confined to work.
r=subprocess.run(['iconutil','-c','icns',str(ROOT/'appicon/Clipnoir.iconset'),'-o',str(WORK/'native-attempt.icns')],capture_output=True,text=True);save('work/k2-r1/iconutil.txt',f'exit={r.returncode}\n'+r.stdout+r.stderr)
for name in ('README.md',):shutil.copyfile(OLD/'menubar'/name,ROOT/'menubar'/name)
for one,size in [(True,18),(False,36)]:
 raw=(ROOT/('clipnoir-menubar-1x.svg' if one else 'clipnoir-menubar.svg')).read_text();raw=raw.replace('0 0 256 256','29.92 21.32 206.16 206.16' if one else '28.32 21.32 209.36 209.36');src=f'work/k2-r1/menu-{size}.svg';save(src,raw);render(src,'menubar/clipnoir-menubar-18'+('' if one else '@2x')+'.png',size)
subprocess.run(['rsvg-convert',str(WORK/'menu-36.svg'),'-f','pdf','-w','18pt','-h','18pt','-o',str(ROOT/'menubar/clipnoir-menubar.pdf')],check=True)
# Adapt the existing downstream generator; no existing work files are overwritten.
code=(ROOT/'work/k2/continue-k2.py').read_text();code=code[code.index('wordmarks={}'):];code=code.replace('work/k2/','work/k2-r1/');code=code[:code.index("print('Archived K1")]
code=code.replace("s.insert(0,path",'''s.append(label(32,y+24,'Terminal refinement / before and after at 512 px / outer corner at 4x',22));y+=48
for name,x,title in [('work/k2-flat/clipnoir-symbol.svg',16,'Before: flat'),('clipnoir-symbol.svg',544,'After: r4 fillets')]:
 s.append(label(x,y+20,title,16));s.append(embed(name,x,y+32,512,512,'compare'+str(x)))
for name,x,title in [('work/k2-flat/clipnoir-symbol.svg',1080,'Before / 4x'),('clipnoir-symbol.svg',1336,'After / 4x')]:
 s.append(label(x,y+20,title,16));raw=(ROOT/name).read_text();body=''.join(re.findall(r'<path[^>]+/>',raw));s.append(f'<svg x="{x}" y="{y+40}" width="224" height="224" viewBox="203 42 28 28">{body}</svg>')
y+=568
s.insert(0,path''')
# Correct the legacy inspection renderer's non-square output.
code=code.replace("render('work/k2-r1/wordmark-check.svg','work/k2-r1/wordmark-check.png',1100)","subprocess.run(['rsvg-convert',str(WORK/'wordmark-check.svg'),'-w','1100','-h','240','-o',str(WORK/'wordmark-check.png')],check=True)")
exec(compile(code,'downstream','exec'))
print('Moved',len(manifest),'files. Generated filleted finals.')
