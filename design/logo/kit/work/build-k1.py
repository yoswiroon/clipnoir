from pathlib import Path
import math,re,json,hashlib,subprocess,html
ROOT=Path('design/logo/kit');WORK=ROOT/'work';CON=Path('design/logo/concepts')
SNAP={str(p.relative_to(CON)):hashlib.sha256(p.read_bytes()).hexdigest() for p in CON.rglob('*') if p.is_file()}
(WORK/'concept-hashes.json').write_text(json.dumps(SNAP,indent=2))
def save(name,text):
    p=ROOT/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(text)
def svg(view,body,comment):return f'<!-- {comment} -->\n<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}" role="img" aria-label="Clipnoir">\n{body}\n</svg>\n'
def path(d,colour='#000000'):return f'<path fill="{colour}" fill-rule="evenodd" d="{d}"/>'
def extract(s):return re.findall(r'<path[^>]* d="([^"]+)"[^>]*/>',s)
def transform(d,s=1,tx=0,ty=0):
    toks=re.findall(r'[A-Za-z]|-?\d+(?:\.\d+)?',d);out=[];i=0
    while i<len(toks):
        c=toks[i];i+=1;out.append(c);n={'M':2,'L':2,'H':1,'V':1,'A':7,'C':6,'Z':0}[c];a=list(map(float,toks[i:i+n]));i+=n
        if c in ('M','L','C'):a=[v*s+(tx if j%2==0 else ty) for j,v in enumerate(a)]
        elif c=='H':a[0]=a[0]*s+tx
        elif c=='V':a[0]=a[0]*s+ty
        elif c=='A':a[0]*=s;a[1]*=s;a[-2]=a[-2]*s+tx;a[-1]=a[-1]*s+ty
        out.extend(f'{v:.2f}'.rstrip('0').rstrip('.') if v else '0' for v in a)
    return ' '.join(out)
def circle(x,y,r):return f'M{x-r:.4f} {y} A{r:.4f} {r:.4f} 0 1 1 {x+r:.4f} {y} A{r:.4f} {r:.4f} 0 1 1 {x-r:.4f} {y} Z'
def rect(x,y,w,h):return f'M{x} {y} H{x+w} V{y+h} H{x} Z'
for src,dst in [('e4-arc-32-symbol.svg','clipnoir-symbol.svg'),('e4-arc-32-menubar.svg','clipnoir-menubar.svg'),('e4-arc-32-menubar-1x.svg','clipnoir-menubar-1x.svg')]:
    save(dst,(CON/src).read_text())
black=extract((ROOT/'clipnoir-symbol.svg').read_text())
records=json.loads((CON/'e4-geometry.json').read_text());record=next(r for r in records if r['file']=='e4-arc-32-symbol.svg')
cx,cy=128+record['dx'],128+record['dy'];a=-math.pi/4;b=record['end'];w=32*.97;ro=88+w/2;ri=88-w/2
pt=lambda r,t:f'{cx+r*math.cos(t):.2f} {cy+r*math.sin(t):.2f}'
white=[f'M{pt(ro,a)} A{ro} {ro} 0 0 0 {pt(ro,b)} L{pt(ri,b)} A{ri} {ri} 0 0 1 {pt(ri,a)} Z',' '.join(circle(cx+88*math.cos(math.radians(a)),cy+88*math.sin(math.radians(a)),17*.97) for a in record['dot_angles'])]
white=[transform(d) for d in white]
save('clipnoir-symbol-white.svg',svg('0 0 256 256','\n'.join(path(d,'#ffffff') for d in white),'Approved E4-arc-32 reversed, no redesign. Centreline radius 88, stroke 31.04 (3 percent reduction), outer/inner radii 103.52/72.48; dot diameter 32.98 (3 percent reduction). Centres and terminal angles preserved. Never rotate or animate the glyph as a loop.'))
# Entirely original path lettering; no font source or font outline conversion.
def wordmark(reverse=False):
    shrink=.97 if reverse else 1;w=20*shrink;inset=(20-w)/2
    R=64-inset;r=44+inset
    def cp(radius,t):return f'{64+radius*math.cos(t):.4f} {96+radius*math.sin(t):.4f}'
    letters=[f'M{cp(R,-math.pi/4)} A{R} {R} 0 1 0 {cp(R,math.pi/4)} L{cp(r,math.pi/4)} A{r} {r} 0 1 1 {cp(r,-math.pi/4)} Z']
    letters.append(transform(rect(inset,32,w,128),tx=132))
    tittle=10.625*shrink
    for x in (170,542):
        letters.append(transform(rect(inset,64,w,96)+' '+circle(10,40,tittle),tx=x))
    # p: a circular bowl united with its descender.
    ro=48-inset;ri=28+inset;left=20-inset;deltay=math.sqrt(ro*ro-(left-48)**2)
    p=f'M{inset} 64 H{left} V{112-deltay:.4f} A{ro} {ro} 0 1 1 {left} {112+deltay:.4f} V192 H{inset} Z '+circle(48,112,ri)
    letters.append(transform(p,tx=210))
    # n: circular shoulder, flat stem cuts.
    ro=42-inset;ri=22+inset;left=20-inset;yt=106-math.sqrt(ro*ro-(left-42)**2)
    n=f'M{inset} 160 V64 H{left} V{yt:.4f} A{ro} {ro} 0 0 1 {84-inset} 106 V160 H{64+inset} V106 A{ri} {ri} 0 0 0 {20-inset} 106 V160 Z'
    letters.append(transform(n,tx=324))
    letters.append(transform(circle(48,112,48-inset)+' '+circle(48,112,28+inset),tx=426))
    # r has an open circular shoulder with a flat right terminal.
    ro=42-inset;ri=22+inset;left=20-inset;yt=106-math.sqrt(ro*ro-(left-42)**2);xr=58
    yo=106-math.sqrt(ro*ro-(xr-42)**2);yi=106-math.sqrt(ri*ri-(xr-42)**2)
    r=f'M{inset} 160 V64 H{left} V{yt:.4f} A{ro} {ro} 0 0 1 {xr} {yo:.4f} V{yi:.4f} A{ri} {ri} 0 0 0 {left} 106 V160 Z'
    letters.append(transform(r,tx=582))
    return [transform(d) for d in letters]
for reverse in (False,True):
    suffix='-white' if reverse else '';colour='#ffffff' if reverse else '#000000';wm=wordmark(reverse);sym=white if reverse else black
    desc='Original path-built Clipnoir: capital C only. Cap height 128 (y32-160), x-height 96 (y64-160), descender 32; nominal stroke 20; circular C radii 64/44, bowls 48/28. Two i tittles diameter 21.25, matching symbol dot/stroke ratio 34/32. Optical origins C0 l132 i170 p210 n324 o426 i542 r582; 20-unit straight stem gaps are opened in lip and ir; round p/n/o neighbours sit closer. '+('Reverse lettering strokes and dots reduced 3 percent.' if reverse else 'No font was used.')
    save('clipnoir-wordmark'+suffix+'.svg',svg('0 24 648 176','\n'.join(path(d,colour) for d in wm),desc))
    # Actual master right bound 224.61; 32 symbol-unit gap becomes 24 lockup units.
    start=8+.75*224.61+24
    horizontal=[transform(d,.75,8,2) for d in sym]+[transform(d,1,start,0) for d in wm]
    save('clipnoir-lockup-horizontal'+suffix+'.svg',svg('0 0 856 216','\n'.join(path(d,colour) for d in horizontal),desc+' Symbol scale 0.75: visible height about 155.4, 1.214 times cap height 128. Gap 32 source-symbol units = 24 lockup units. Symbol optical position retained; no repeated dotted C in lettering.'))
    stacked=[transform(d,.75,228,2) for d in sym]+[transform(d,1,0,176) for d in wm]
    save('clipnoir-lockup-stacked'+suffix+'.svg',svg('0 0 648 392','\n'.join(path(d,colour) for d in stacked),desc+' Symbol scale 0.75, visible height/cap ratio 1.214; centred over wordmark. Wordmark baseline y336, descender y368; about 34 source-layout units between symbol bottom and cap top.'))
# AppKit export viewBoxes crop only empty padding: glyph height exactly 18 pt.
for one in (False,True):
    source=ROOT/('clipnoir-menubar-1x.svg' if one else 'clipnoir-menubar.svg');body='\n'.join(path(d) for d in extract(source.read_text()))
    top=21.32;bottom=227.48 if one else 230.68;height=bottom-top;left=133-height/2
    export=svg(f'{left:.2f} {top} {height:.2f} {height:.2f}',body,'Export-only tight height crop. Approved geometry unchanged; black plus alpha, centred square; ink height equals canvas height. Set NSImage logical size to 18 by 18 pt. Never rotate or animate the glyph as a loop.')
    name='work/menubar-export-1x.svg' if one else 'work/menubar-export-2x.svg';save(name,export)
    out=ROOT/'menubar'/('clipnoir-menubar-18.png' if one else 'clipnoir-menubar-18@2x.png');size=18 if one else 36
    subprocess.run(['rsvg-convert',str(ROOT/name),'-w',str(size),'-h',str(size),'-o',str(out)],check=True)
    if not one:subprocess.run(['rsvg-convert',str(ROOT/name),'-f','pdf','-w','18pt','-h','18pt','-o',str(ROOT/'menubar/clipnoir-menubar.pdf')],check=True)
# Two C2 cubic pieces per continuous corner, zero curvature at straight joins.
def squircle(x,y,size,r):
    points=[('M',[x+r,y]),('H',[x+size-r])]
    # Top-right canonical corner rotates around centre for all four corners.
    def corner(cx,cy,angle):
        base=[(0,-r),(.2*r,-r),(.6*r,-r),(.8*r,-.8*r),(r,-.6*r),(r,-.2*r),(r,0)]
        co,si=math.cos(angle),math.sin(angle)
        q=[(cx+a*co-b*si,cy+a*si+b*co) for a,b in base]
        return 'C'+' '.join(f'{a:.2f} {b:.2f}' for a,b in q[1:4])+' C'+' '.join(f'{a:.2f} {b:.2f}' for a,b in q[4:])
    d=f'M{x+r} {y} H{x+size-r} '+corner(x+size-r,y+r,0)+f' V{y+size-r} '+corner(x+size-r,y+size-r,math.pi/2)+f' H{x+r} '+corner(x+r,y+size-r,math.pi)+f' V{y+r} '+corner(x+r,y+r,3*math.pi/2)+' Z'
    return d
body=squircle(100,100,824,185);inside=squircle(101,101,822,184)
save('work/body-mask.svg',svg('0 0 1024 1024',path(body,'#ffffff'),'Reference alpha silhouette: opaque 824-square continuous-corner body at (100,100), corner module 185; no shadows.'))
subprocess.run(['rsvg-convert',str(WORK/'body-mask.svg'),'-o',str(WORK/'body-mask.png')],check=True)
for ident in ('noir','frost','noir-amber'):
    light=ident=='frost';c1,c2=('#ffffff','#f3f5f8') if light else ('#101114','#1c1e22');rim='#d5dce5' if light else '#292b30';ink='#1c1e22' if light else '#ffffff'
    def icon(menu=False):
        glyph=extract((ROOT/'clipnoir-menubar.svg').read_text()) if menu else black
        bounds_width=184.90 if menu else 183.22
        scale=824*.58/bounds_width
        # Retain approved +5-unit optical overshoot; shift glyph centre 8 px upward.
        tx=512-128*scale;ty=504-126*scale
        defs=f'<defs><linearGradient id="bodyTone" x1="0" y1="100" x2="0" y2="924" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></linearGradient></defs>'
        drawing=defs+path(body,rim)+path(inside,'url(#bodyTone)')+path(transform(glyph[0],scale,tx,ty),ink)+path(transform(glyph[1],scale,tx,ty),'#f2a23a' if ident=='noir-amber' else ink)
        return svg('0 0 1024 1024',drawing,f'K1 colour study {ident}, not a production icon. Canvas 1024; body (100,100), 824 square; continuous corner module 185; one-pixel inset rim, fully opaque body, no shadow. Glyph visible width 477.92 = 58 percent body width; approved optical offset retained, vertical target 504. '+('Heavier three-dot menu-bar geometry for 16/32 px.' if menu else 'Approved E4-arc-32 master.')+' Exact neutral token endpoints; quiet linear gradient only. Amber, if present, colours only the three dots and is an outside-UI exception to the One Job Rule.')
    save(f'study/appicon-{ident}.svg',icon())
    save(f'work/appicon-{ident}-small.svg',icon(True))
    subprocess.run(['rsvg-convert',str(ROOT/f'study/appicon-{ident}.svg'),'-w','1024','-h','1024','-o',str(ROOT/f'study/appicon-{ident}-1024.png')],check=True)
# The decision sheet uses UI fonts for labels only; logo lettering is always paths.
def inner(file):
    s=(ROOT/file).read_text();return s[s.index('>\n',s.index('<svg'))+2:s.rindex('</svg>')]
def embed(file,x,y,w,h,prefix):
    s=(ROOT/file).read_text();vb=re.search(r'viewBox="([^"]+)"',s)[1];b=inner(file).replace('bodyTone',prefix+'Tone')
    return f'<svg x="{x}" y="{y}" width="{w}" height="{h}" viewBox="{vb}">{b}</svg>'
def label(x,y,text,size=16,fill='#1c1e22'):
    return f'<text x="{x}" y="{y}" fill="{fill}" font-family="Helvetica,Arial,sans-serif" font-size="{size}">{html.escape(text)}</text>'
s=[path(rect(0,0,1600,4380),'#f7f7f7'),label(32,42,'Clipnoir / K1 — colour and wordmark decision',28),label(32,74,'Approved E4-arc-32. Choose an icon colour and review the custom path wordmark.',18)]
y=104
for ident,title,note in [('noir','noir','Quiet dark neutrals; white glyph.'),('frost','frost','Light neutral body; dark glyph; echoes the frosted panel.'),('noir-amber','noir-amber','Amber dots are an outside-UI exception to DESIGN.md: amber normally means share mode only.')]:
    s.extend([label(32,y+26,title,24),label(180,y+26,note,16)]);y+=48
    for dark in (False,True):
        bg='#1e1e1e' if dark else '#ececec';fg='#ffffff' if dark else '#1c1e22'
        s.append(path(rect(16,y,1568,552),bg));s.append(label(32,y+24,('Dark' if dark else 'Light')+' desktop / actual canvas sizes',14,fg))
        s.append(embed(f'study/appicon-{ident}.svg',32,y+32,512,512,ident+str(dark)+'big'))
        s.append(label(48,y+536,'512 px',14,fg))
        for j,x in enumerate((584,744)):
            s.append(path(transform(squircle(100,100,824,185),.125,x,y+196),'#737579' if dark else '#c0c1c4'))
        s.append(label(596,y+348,'Neutral placeholders / 128 px',14,fg))
        for i,(size,x) in enumerate([(128,952),(64,1128),(32,1256),(16,1352)]):
            source=f'work/appicon-{ident}-small.svg' if size<=32 else f'study/appicon-{ident}.svg'
            s.append(embed(source,x,y+260-size/2,size,size,ident+str(dark)+str(size)))
            s.append(label(x,y+348,f'{size} px',14,fg))
        y+=568
# y=3656; text decision section
s.append(label(32,y+30,'Wordmark decision / custom geometry, no font outlines',24));y+=52
for dark in (False,True):
    bg='#1e1e1e' if dark else '#ffffff';fg='#ffffff' if dark else '#1c1e22';s.append(path(rect(16,y,1568,104),bg))
    suffix='-white' if dark else '';s.append(label(32,y+22,('Dark' if dark else 'White')+' README header',14,fg))
    file=f'clipnoir-lockup-horizontal{suffix}.svg'
    s.append(embed(file,240,y+35,856*48/216,48,'lock48'+suffix));s.append(label(240,y+94,'48 px tall',12,fg))
    s.append(embed(file,720,y+47,856*24/216,24,'lock24'+suffix));s.append(label(720,y+94,'24 px tall',12,fg));y+=120
s.append(label(32,y+24,'Stacked lockup',18));s.append(embed('clipnoir-lockup-stacked.svg',240,y,324,196,'stack'))
s.append(label(720,y+24,'Wordmark letter test / 24 px tall',18));s.append(embed('clipnoir-wordmark.svg',720,y+56,648*24/176,24,'letters'))
s.append(label(720,y+112,'Read: Clipnoir — capital C only; both i dots match the symbol ratio.',16))
s.append(label(720,y+148,'Decisions requested: noir / frost / noir-amber; approve or revise the lettering.',16));y+=216
height=y+24
s[0]=path(rect(0,0,1600,height),'#f7f7f7')
save('work/decision-k1.svg',svg(f'0 0 1600 {height}','\n'.join(s),'K1 decision sheet. Live UI text labels are presentation-only; all Clipnoir wordmarks and glyphs are paths. No third-party icons.'))
subprocess.run(['rsvg-convert',str(WORK/'decision-k1.svg'),'-w','1600','-h',str(height),'-o',str(ROOT/'decision-k1.png')],check=True)
# Wordmark close-up plus actual 24px test.
review=path(rect(0,0,900,240),'#ffffff')+embed('clipnoir-wordmark.svg',24,8,648,176,'big')+embed('clipnoir-wordmark.svg',24,200,648*24/176,24,'small')
save('work/wordmark-review.svg',svg('0 0 900 240',review,'Wordmark inspection at native 176-unit canvas height and actual 24 pixels.'))
subprocess.run(['rsvg-convert',str(WORK/'wordmark-review.svg'),'-o',str(WORK/'wordmark-review.png')],check=True)
assert all(hashlib.sha256((CON/n).read_bytes()).hexdigest()==h for n,h in SNAP.items())
print('Built K1; concepts unchanged. Decision sheet height',height)
