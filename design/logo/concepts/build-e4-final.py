"""Construct the L4 weight comparison with exact circular spacing; new files only."""
from pathlib import Path
import math,re,json,hashlib
P=Path(__file__).parent
snapshot={str(f.relative_to(P)):hashlib.sha256(f.read_bytes()).hexdigest() for f in P.rglob('*') if f.is_file()}
DEG=math.pi/180
records=[]
def cap_gap(R,w,dr,delta):
    projection=max(R-w/2,min(R+w/2,R*math.cos(delta)))
    return math.sqrt(R*R+projection*projection-2*R*projection*math.cos(delta))-dr

def cap_delta(R,w,dr,g):
    lo,hi=0,math.pi/2
    for _ in range(70):
        mid=(lo+hi)/2
        if cap_gap(R,w,dr,mid)<g:lo=mid
        else:hi=mid
    return (lo+hi)/2

def draw(weight,kind,w,D,nominal_gap,shared=None):
    R=104-w/2;dr=D/2;start=-45*DEG
    if shared is None:
        # Pitch measured along the centreline equals diameter + nominal gap.
        pitch=(D+nominal_gap)/R
        gap=2*R*math.sin(pitch/2)-D
        angles=[45*DEG+2*pitch,45*DEG+pitch,45*DEG]
        end=angles[0]+cap_delta(R,w,dr,gap)
        if kind=='symbol':
            end=(135 if weight==32 else 120)*DEG
            lo,hi=.45*D,.65*D
            for _ in range(70):
                gap=(lo+hi)/2
                pitch=2*math.asin((D+gap)/(2*R))
                candidate=45*DEG+2*pitch+cap_delta(R,w,dr,gap)
                if candidate<end:lo=gap
                else:hi=gap
            gap=(lo+hi)/2;pitch=2*math.asin((D+gap)/(2*R))
            angles=[45*DEG+2*pitch,45*DEG+pitch,45*DEG]
        maxx=max(128+104*math.cos(start),128+R/math.sqrt(2)+dr)
        maxy=max(128+104*math.sin(end),*(128+R*math.sin(a)+dr for a in angles))
        dx=133-(24+maxx)/2
        dy=126-(24+maxy)/2
    else:
        end,dx,dy=shared['end'],shared['dx'],shared['dy']
        # Solve actual cap-to-dot and dot-to-dot gaps together for two dots.
        lo,hi=0,min(2*R-D,100)
        for _ in range(70):
            gap=(lo+hi)/2
            pitch=2*math.asin((D+gap)/(2*R))
            first=45*DEG+pitch
            delta=end-first
            if delta<0 or cap_gap(R,w,dr,delta)<gap:hi=gap
            else:lo=gap
        gap=(lo+hi)/2;pitch=2*math.asin((D+gap)/(2*R))
        angles=[45*DEG+pitch,45*DEG]
    cx,cy=128+dx,128+dy
    def point(r,a):return f'{cx+r*math.cos(a):.2f} {cy+r*math.sin(a):.2f}'
    sweep=(start-end)%(2*math.pi);large=int(sweep>math.pi)
    solid=f'M{point(104,start)} A104 104 0 {large} 0 {point(104,end)} L{point(104-w,end)} A{104-w} {104-w} 0 {large} 1 {point(104-w,start)} Z'
    dots=[]
    for a in angles:
        x,y=cx+R*math.cos(a),cy+R*math.sin(a)
        dots.append(f'M{x-dr:.2f} {y:.2f} A{dr} {dr} 0 1 1 {x+dr:.2f} {y:.2f} A{dr} {dr} 0 1 1 {x-dr:.2f} {y:.2f} Z')
    name=f'e4-arc-{weight}-{kind}.svg'
    comment=f'E4 arc {weight}, {kind}. Unit 0.5 for dimensions; circular endpoints solved analytically and rounded to two decimals. Outer/inner radii 104/{104-w}, centreline {R}; stroke {w}; {len(angles)} equal opaque dots diameter {D}. Start -45 degrees, end {end/DEG:.2f}, solid sweep {sweep/DEG:.2f}; dot angles '+', '.join(f'{a/DEG:.2f}' for a in angles)+f' degrees. Centreline dot pitch {R*pitch:.2f}; actual clear dot and transition gaps {gap:.2f}. Nominal arc-length gap {R*pitch-D:.2f}; chord gap is shorter because the row curves. Optical centre ({cx:.2f},{cy:.2f}); horizontal bounds centre 133, menu 1x retains identical arc/placement as its 2x cut. Constant stroke, no fading or taper. This glyph must never be rotated or animated as a loop; static rotated review tests are diagnostic only.'
    with (P/name).open('x') as f:f.write(f'<!-- {comment} -->\n<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" role="img" aria-label="Clipnoir E4 arc {weight} {kind}">\n  <path fill="#000000" fill-rule="evenodd" d="{solid}"/>\n  <path fill="#000000" fill-rule="evenodd" d="'+ ' '.join(dots)+'"/>\n</svg>\n')
    item=dict(file=name,stroke=w,outer=104,inner=104-w,R=R,diameter=D,dot_count=len(angles),dot_angles=[a/DEG for a in angles],end_degrees=end/DEG,sweep_degrees=sweep/DEG,clear_gap=gap,centreline_pitch=R*pitch,nominal_gap=R*pitch-D,dx=dx,dy=dy,end=end)
    records.append(item)
    return item
for weight,D,g,mw,mD in [(32,34,18,40,43),(26,28,16.8,36,39)]:
    draw(weight,'symbol',weight,D,g)
    menu=draw(weight,'menubar',mw,mD,18)
    draw(weight,'menubar-1x',mw,mD,18,menu)
with (P/'e4-geometry.json').open('x') as f:json.dump(records,f,indent=2)

def paths(name):return ''.join(re.findall(r'<path[^>]+/>',(P/name).read_text()))
cols=[('e-symbol-v2.svg','e-small.svg','e-small.svg'),('e3-arc-symbol.svg','e3-arc-small.svg','e3-arc-small.svg'),('e4-arc-32-symbol.svg','e4-arc-32-menubar.svg','e4-arc-32-menubar-1x.svg'),('e4-arc-26-symbol.svg','e4-arc-26-menubar.svg','e4-arc-26-menubar-1x.svg')]
s=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2048 3008"><path fill="#ffffff" d="M0 0H2048V3008H0Z"/>']
for row,t in enumerate(['','translate(256 0) scale(-1 1)','translate(256 256) rotate(180)','']):
    for col,files in enumerate(cols):
        d=paths(files[0])
        if row==3:
            s.append(f'<path fill="#000000" d="M{col*512} 1536h512v512h-512Z"/>');d=d.replace('#000000','#ffffff')
        s.append(f'<g transform="translate({col*512} {row*512}) scale(2)"><g transform="{t}">{d}</g></g>')
small=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 960"><path fill="#ffffff" d="M0 0H1024V960H0Z"/>']
for dark in (False,True):
    for row,(idx,size) in enumerate([(0,64),(0,32),(1,32),(1,36),(2,16)]):
        y=(row+5*int(dark))*96
        for target,width,offset in [(s,512,2048),(small,256,0)]:
            if dark:target.append(f'<path fill="#000000" d="M0 {y+offset}h{width*4}v96H0Z"/>')
            for col,files in enumerate(cols):
                d=paths(files[idx]);d=d.replace('#000000','#ffffff') if dark else d
                target.append(f'<g transform="translate({col*width+(width-size)/2} {offset+y+(96-size)/2}) scale({size/256})">{d}</g>')
s.append('</svg>');small.append('</svg>')
for name,items in [('craft-review-e4.svg',s),('e4-size-review.svg',small)]:
    with (P/name).open('x') as f:f.write('\n'.join(items))
assert all(hashlib.sha256((P/n).read_bytes()).hexdigest()==h for n,h in snapshot.items())
with (P/'e4-preserved-files.json').open('x') as f:json.dump(snapshot,f,indent=2)
print(f'Created six E4 files; {len(snapshot)} existing files unchanged.')
for r in records:print(r['file'], 'sweep',round(r['sweep_degrees'],3),'dots',[round(a,3) for a in r['dot_angles']], 'gap',round(r['clear_gap'],3))
