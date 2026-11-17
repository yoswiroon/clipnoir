from pathlib import Path
import ast,math,re,json,hashlib,shutil,subprocess,html,os,sys
ROOT=Path('design/logo/kit');WORK=ROOT/'work/k2';CON=Path('design/logo/concepts')
# Reuse geometry helpers without executing the K1 builder or touching any K1 artifact.
tree=ast.parse((ROOT/'work/build-k1.py').read_text())
for node in tree.body:
    if isinstance(node,ast.FunctionDef) and node.name in ('svg','path','extract','transform','squircle'):
        exec(compile(ast.Module(body=[node],type_ignores=[]),'<K1 geometry helpers>','exec'))
def save(name,s):
    p=ROOT/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(s)
def render(source,target,size):
    p=ROOT/target;p.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run(['rsvg-convert',str(ROOT/source),'-w',str(size),'-h',str(size),'-o',str(p)],check=True)
if (ROOT/'work/k1/clipnoir-wordmark.svg').exists():
    raise SystemExit('K2 archival already completed; this is a one-shot workflow record. Use check-k2.py to validate existing outputs.')
old={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in ROOT.rglob('*') if p.is_file() and 'work/k2/' not in str(p.relative_to(ROOT))}
concepts={str(p.relative_to(CON)):hashlib.sha256(p.read_bytes()).hexdigest() for p in CON.rglob('*') if p.is_file()}
save('work/k2/k1-hashes.json',json.dumps(old,indent=2));save('work/k2/concept-hashes.json',json.dumps(concepts,indent=2))
moved=['clipnoir-wordmark.svg','clipnoir-wordmark-white.svg','clipnoir-lockup-horizontal.svg','clipnoir-lockup-horizontal-white.svg','clipnoir-lockup-stacked.svg','clipnoir-lockup-stacked-white.svg']
(ROOT/'work/k1').mkdir(exist_ok=True)
for n in moved:
    assert not (ROOT/'work/k1'/n).exists()
    (ROOT/n).rename(ROOT/'work/k1'/n)
save('work/k2/moved-k1.json',json.dumps(moved,indent=2))
# The sole DESIGN.md edit is this approved brand exception line.
design=Path('DESIGN.md');original=design.read_text();save('work/k2/DESIGN-before.txt',original)
line='**Brand exception (2026-11-17).** The approved noir-amber app icon and brand artwork may use share-amber dots decoratively; the One Job Rule remains unchanged for app UI, where amber means share mode only.\n'
anchor="**The One Job Rule.** The accent marks selection and focus only; amber marks share mode only. Neither appears as decoration, as a status color for anything else, or on each other's surfaces.\n"
assert original.count(anchor)==1;design.write_text(original.replace(anchor,anchor+line))
# Symbol as C: use exact approved paths, uniform scale only.
scale=.625;tx=-41.39*scale;ty=30-22.36*scale
wordmarks={}
for name,rev,ink,dotink,amber_i in [('',False,'#000000','#000000',False),('-white',True,'#ffffff','#ffffff',False),('-color-light',False,'#101114','#f2a23a',False),('-color-dark',True,'#ffffff','#f2a23a',False),('-color-light-amber-i',False,'#101114','#f2a23a',True)]:
    oldwm=extract((ROOT/('work/k1/clipnoir-wordmark'+('-white' if rev else '')+'.svg')).read_text())
    symbol=extract((ROOT/('clipnoir-symbol'+('-white' if rev else '')+'.svg')).read_text())
    body=path(transform(symbol[0],scale,tx,ty),ink)+path(transform(symbol[1],scale,tx,ty),dotink)
    for index,d in enumerate(oldwm[1:],1):
        if amber_i and index in (2,3):
            stem,tittle=d.split(' Z ',1);body+=path(stem+' Z',ink)+path(tittle,'#f2a23a')
        else:body+=path(d,ink)
    comment='K2 symbol-as-C wordmark. Approved symbol uniformly scaled 0.625, never redrawn: nominal symbol stroke 20 matches K1 lowercase stroke 20. Cap height 128, x-height 96; arc top y30 overshoots cap y32 by 2 units. C outer visible height about 129.55, 1.012 cap heights; last dot right x114.51, l left x132, clear C-to-l gap 17.49. Lowercase lipnoir paths and placements retained from K1. Both i tittles diameter 21.25, symbol ratio 34/32. White artwork retains K1 three-percent compensation. No separate leading symbol. Amber is decorative only, never semantic; no rotation or looping animation.'
    wordmarks[name]=body
    save('clipnoir-wordmark'+name+'.svg',svg('0 24 648 176',body,comment))
for suffix in ('','-white'):
    save('clipnoir-lockup-horizontal'+suffix+'.svg',(ROOT/('clipnoir-wordmark'+suffix+'.svg')).read_text())
# Final icon retains K1 geometry/gradient; only rim grows to 2 px and neutral-8.
for small in (False,True):
    source='work/appicon-noir-amber-small.svg' if small else 'study/appicon-noir-amber.svg'
    s=(ROOT/source).read_text();ds=extract(s)
    oldinner=ds[1];s=s.replace(oldinner,squircle(102,102,820,183)).replace('#292b30','#30363e')
    s=re.sub(r'<!--.*?-->', '<!-- K2 final noir-amber icon. 1024 canvas; opaque 824-square body at (100,100), continuous corner module 185. Two-pixel inner rim in neutral-8 #30363e; no exterior effect or shadow. Approved glyph width 58 percent body; amber only on three dots. '+('Heavy menu-bar geometry for physical sizes 16 and 32 px.' if small else 'Master geometry for physical sizes 64 px and above.')+' Never rotate or animate the glyph as a loop. -->',s,count=1,flags=re.S)
    save('work/k2/appicon-small.svg' if small else 'appicon/appicon.svg',s)
for base in (16,32,128,256,512):
    for backing in (1,2):
        pixels=base*backing;name=f'icon_{base}x{base}'+('@2x' if backing==2 else '')+'.png'
        render('work/k2/appicon-small.svg' if pixels<=32 else 'appicon/appicon.svg','appicon/Clipnoir.iconset/'+name,pixels)
shutil.copyfile(ROOT/'appicon/Clipnoir.iconset/icon_512x512@2x.png',ROOT/'appicon/appicon-1024.png')
result=subprocess.run(['iconutil','-c','icns',str(ROOT/'appicon/Clipnoir.iconset'),'-o',str(ROOT/'appicon/Clipnoir.icns')],capture_output=True,text=True)
save('work/k2/iconutil.txt',f'exit={result.returncode}\n{result.stdout}{result.stderr}');assert result.returncode==0,result.stderr
# Tile + wordmark. Monochrome tiles have genuine evenodd holes.
app=(ROOT/'appicon/appicon.svg').read_text();ds=extract(app);defs=re.search(r'<defs>.*?</defs>',app,re.S)[0]
tileheight=204.8;ts=tileheight/824;gap=81.92
for stacked in (False,True):
    if stacked:
        bx=324-tileheight/2;by=16;wx=0;wy=by+tileheight+gap-29.375;view='0 0 648 488'
    else:
        bx=16;by=24;wx=bx+tileheight+gap;wy=by+tileheight/2-(29.375+192)/2-2;view='0 0 960 256'
    ttx=bx-100*ts;tty=by-100*ts
    orientation='stacked' if stacked else 'horizontal'
    for variant,wm in [('', '-color-light'),('-dark','-color-dark'),('-black',''),('-white','-white')]:
        if variant in ('-black','-white'):
            ink='#ffffff' if variant=='-white' else '#000000'
            td=transform(ds[0],ts,ttx,tty)+' '+transform(ds[2],ts,ttx,tty)+' '+transform(ds[3],ts,ttx,tty)
            tile=path(td,ink)
        else:
            tile=f'<g transform="translate({ttx:.6f} {tty:.6f}) scale({ts:.8f})">'+defs+''.join(re.findall(r'<path[^>]+/>',app))+'</g>'
        # Only filled lettering paths; retain colour roles.
        lettering=''
        for match in re.finditer(r'<path fill="([^"]+)" fill-rule="evenodd" d="([^"]+)"/>',wordmarks[wm]):
            lettering+=path(transform(match[2],1,wx,wy),match[1])
        comment=f'K2 app-icon {orientation} lockup. The tile is an app icon, not an extra letter. Tile body height 204.8 = 1.6 x cap height 128; clear gap 81.92 = 0.4 x tile height. Wordmark uses symbol as its sole C. '+('Monochrome tile and glyph form one evenodd compound path: real transparent holes.' if variant in ('-black','-white') else 'Approved noir-amber tile and decorative amber symbol dots.')
        save(f'clipnoir-lockup-appicon-{orientation}{variant}.svg',svg(view,tile+lettering,comment))
# Run the requested export tool, with temporary files confined to kit/work.
(ROOT/'web').mkdir(exist_ok=True);(WORK/'tmp').mkdir(exist_ok=True)
env=dict(os.environ,TMPDIR=str((WORK/'tmp').resolve()),PYTHONDONTWRITEBYTECODE='1')
cmd=['python3','/Users/matcha/.codex/skills/logo-design/scripts/export_variants.py',str(ROOT/'appicon/appicon.svg'),'--web-icons','--icon-bg','#101114','--favicon-source',str(ROOT/'clipnoir-menubar.svg'),'--out-dir',str(ROOT/'web'),'--name','clipnoir','--title','Clipnoir','--only','favicon','app-icon']
r=subprocess.run(cmd,env=env,capture_output=True,text=True);save('work/k2/export-variants.txt',r.stdout+r.stderr);assert r.returncode==0
# Preserve generic export outputs before applying the approved brand colours and adaptive SVG.
shutil.copytree(ROOT/'web',WORK/'web-export-initial')
menu=extract((ROOT/'clipnoir-menubar.svg').read_text())
css='<style>.ink{fill:#101114}.dots{fill:#f2a23a}@media (prefers-color-scheme:dark){.ink{fill:#ffffff}}</style>'
fav=svg('0 0 256 256',css+f'<path class="ink" fill="#101114" fill-rule="evenodd" d="{menu[0]}"/><path class="dots" fill="#f2a23a" fill-rule="evenodd" d="{menu[1]}"/>','Adaptive favicon: approved heavy three-dot geometry. Dark glyph on light, white glyph on dark, decorative amber dots in both. No meaning is conveyed by amber. Never animate as a loop.')
save('web/favicon.svg',fav)
light=svg('0 0 256 256',path(menu[0],'#101114')+path(menu[1],'#f2a23a'),'Static light-scheme favicon fallback; approved heavy geometry and decorative amber dots.')
dark=svg('0 0 256 256',path(menu[0],'#ffffff')+path(menu[1],'#f2a23a'),'Static dark-scheme review fixture for the adaptive favicon; same heavy geometry.')
save('web/clipnoir-favicon.svg',light);save('work/k2/favicon-dark.svg',dark)
for size in (16,32,48):render('web/clipnoir-favicon.svg',f'web/favicon-{size}.png',size)
sys.path.insert(0,'/Users/matcha/.codex/skills/logo-design/scripts');sys.dont_write_bytecode=True
import render_png
render_png.write_ico([str(ROOT/f'web/favicon-{s}.png') for s in (16,32,48)],str(ROOT/'web/favicon.ico'))
save('web/clipnoir-app-icon.svg',app)
for name,size in [('apple-touch-icon.png',180),('icon-192.png',192),('icon-512.png',512)]:render('appicon/appicon.svg','web/'+name,size)
# Full-bleed web maskable icon; the approved glyph lies inside the central 80% safe circle.
mask=svg('0 0 1024 1024',path('M0 0H1024V1024H0Z','#101114')+path(ds[2],'#ffffff')+path(ds[3],'#f2a23a'),'Web maskable art: fully opaque background, master glyph within central 80-percent safe circle. Not the macOS transparent-padding icon.')
save('web/clipnoir-maskable.svg',mask);render('web/clipnoir-maskable.svg','web/maskable-512.png',512)
save('web/README.md','# Clipnoir web icons\n\n`favicon.svg` uses the approved three-dot menu-bar geometry and switches its arc between dark ink and white using `prefers-color-scheme`; its dots remain decorative amber in both schemes. PNG/ICO fallbacks use the light-scheme treatment. Amber on white is about 2:1 contrast and must never carry meaning.\n\nThe requested export_variants.py command generated the web manifest, HTML snippet and initial icon set; approved colours were then applied and PWA/Apple images above 64 px use the master geometry. Original exporter output is preserved in work/k2/web-export-initial/. `clipnoir-maskable.svg` is full bleed and opaque for web masking; the macOS art retains transparent padding. The manifest/snippet assumes these files are hosted at the site root.\n\nNever rotate or animate the glyph as a loop.\n')
# Labeled review sheet.
def embed(file,x,y,w,h,prefix):
    s=(ROOT/file).read_text();vb=re.search(r'viewBox="([^"]+)"',s)[1];body=s[s.index('>\n',s.index('<svg'))+2:s.rindex('</svg>')];body=body.replace('bodyTone',prefix+'Tone')
    return f'<svg x="{x}" y="{y}" width="{w}" height="{h}" viewBox="{vb}">{body}</svg>'
def label(x,y,text,size=16,colour='#101114'):
    return f'<text x="{x}" y="{y}" fill="{colour}" font-family="Helvetica,Arial,sans-serif" font-size="{size}">{html.escape(text)}</text>'
s=[label(32,42,'Clipnoir / K2 — symbol as C and final noir-amber icon',26),label(32,74,'No separate leading symbol in the horizontal wordmark. All lettering is paths.',16)]
y=96
for suffix,title,darkbg in [('', 'Black',False),('-white','White',True),('-color-light','Colour light',False),('-color-dark','Colour dark',True),('-color-light-amber-i','Alternate: amber i tittles',False)]:
    bg='#0d1117' if darkbg else '#ffffff';fg='#ffffff' if darkbg else '#101114'
    s.append(path(rect:=f'M16 {y}H1584V{y+176}H16Z',bg));s.append(label(32,y+24,title,16,fg))
    for i,(size,x) in enumerate([(96,32),(48,480),(24,760),(16,940)]):
        s.append(embed('clipnoir-wordmark'+suffix+'.svg',x,y+42,648*size/176,size,'word'+str(y)+str(i)))
        s.append(label(x,y+162,f'{size} px',14,fg))
    y+=192
s.append(label(32,y+24,'README header / tile + symbol-as-C wordmark',22));y+=44
for darkbg in (False,True):
    s.append(path(f'M16 {y}H1584V{y+128}H16Z','#0d1117' if darkbg else '#ffffff'))
    s.append(embed('clipnoir-lockup-appicon-horizontal'+('-dark' if darkbg else '')+'.svg',48,y+16,360,96,'header'+str(y)))
    s.append(label(480,y+56,'GitHub dark' if darkbg else 'White header',16,'#ffffff' if darkbg else '#101114'));y+=144
s.append(label(32,y+24,'Stacked / colour and true knockout mono versions',22));y+=40
for file,x,bg in [('clipnoir-lockup-appicon-stacked.svg',32,'#ffffff'),('clipnoir-lockup-appicon-stacked-black.svg',480,'#ffffff'),('clipnoir-lockup-appicon-stacked-white.svg',928,'#0d1117')]:
    s.append(path(f'M{x} {y}h400v320h-400Z',bg));s.append(embed(file,x+24,y+16,352,488*352/648,'stack'+str(x)))
y+=344
s.append(label(32,y+24,'Final app icon / 2 px neutral-8 inner rim / actual canvas sizes',22));y+=40
for darkbg in (False,True):
    bg='#1e1e1e' if darkbg else '#ececec';fg='#ffffff' if darkbg else '#101114'
    s.append(path(f'M16 {y}H1584V{y+560}H16Z',bg));s.append(label(32,y+24,'Dark desktop' if darkbg else 'Light desktop',16,fg))
    for size,x in [(512,32),(128,640),(64,840),(32,1000),(16,1120)]:
        source='work/k2/appicon-small.svg' if size<=32 else 'appicon/appicon.svg'
        iy=y+32 if size==512 else y+280-size/2
        s.append(embed(source,x,iy,size,size,'icon'+str(y)+str(size)))
        s.append(label(x,y+544 if size==512 else y+380,f'{size} px',14,fg))
    y+=576
s.append(label(32,y+24,'Favicons / actual 16 and 32 px in browser-tab mockups',22));y+=48
for darkbg in (False,True):
    bg='#1e1e1e' if darkbg else '#ececec';fg='#ffffff' if darkbg else '#101114';s.append(path(f'M16 {y}H1584V{y+72}H16Z',bg))
    file='work/k2/favicon-dark.svg' if darkbg else 'web/clipnoir-favicon.svg'
    for size,x in [(16,48),(32,400)]:
        s.append(embed(file,x,y+(72-size)/2,size,size,'fav'+str(y)+str(x)));s.append(label(x+size+12,y+42,f'Clipnoir — {size} px tab',16,fg))
    y+=88
s.append(label(32,y+24,'Amber is decorative: about 2:1 on white; never use the dots to convey state or meaning.',16));y+=56
s.insert(0,path(f'M0 0H1600V{y}H0Z','#f6f6f6'))
save('work/k2/review-k2.svg',svg(f'0 0 1600 {y}','\n'.join(s),'K2 review sheet; UI labels may use live text, but all wordmark letters are original paths.'))
subprocess.run(['rsvg-convert',str(WORK/'review-k2.svg'),'-w','1600','-h',str(y),'-o',str(ROOT/'review-k2.png')],check=True)
# Compact lettering inspection.
r=path('M0 0H1100V240H0Z','#ffffff')+embed('clipnoir-wordmark.svg',16,8,648,176,'large')
for height,x in [(48,16),(24,240),(16,380)]:r+=embed('clipnoir-wordmark.svg',x,184,648*height/176,height,'test'+str(height))
save('work/k2/wordmark-check.svg',svg('0 0 1100 240',r,'Native-size and 48/24/16 px wordmark test.'));subprocess.run(['rsvg-convert',str(WORK/'wordmark-check.svg'),'-w','1100','-h','240','-o',str(WORK/'wordmark-check.png')],check=True)
print('Archived K1 files:',', '.join(moved));print('iconutil exit:',result.returncode,'review height:',y)
