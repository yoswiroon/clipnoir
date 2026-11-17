"""Reproduce original L2 geometry; refuses to overwrite any generated asset."""
from pathlib import Path
import math
import re
import sys
P = Path(__file__).parent

def write(name, comment, paths):
    with (P / name).open('x') as f:
        f.write(f'<!-- {comment} -->\n<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" role="img" aria-label="Clipnoir concept {name[0].upper()}">\n')
        for d in paths:
            f.write(f'  <path fill="#000000" fill-rule="evenodd" d="{d}"/>\n')
        f.write('</svg>\n')

def rect(x,y,w,h):
    return f'M{x} {y} H{x+w} V{y+h} H{x} Z'

def rr(x,y,w,h,r):
    return f'M{x+r} {y} H{x+w-r} A{r} {r} 0 0 1 {x+w} {y+r} V{y+h-r} A{r} {r} 0 0 1 {x+w-r} {y+h} H{x+r} A{r} {r} 0 0 1 {x} {y+h-r} V{y+r} A{r} {r} 0 0 1 {x+r} {y} Z'

def point(r,a):
    a=math.radians(a)
    return (128+r*math.cos(a),128+r*math.sin(a))

def xy(p): return f'{p[0]:.2f} {p[1]:.2f}'

def dot(x,y,r):
    return f'M{x-r:.2f} {y:.2f} A{r} {r} 0 1 1 {x+r:.2f} {y:.2f} A{r} {r} 0 1 1 {x-r:.2f} {y:.2f} Z'

def dotted(end,angles,r):
    # Clockwise convention for polar angles; solid walks counterclockwise from upper terminal.
    solid=f'M{xy(point(104,-45))} A104 104 0 0 0 {xy(point(104,end))} L{xy(point(72,end))} A72 72 0 0 1 {xy(point(72,-45))} Z'
    return [solid,' '.join(dot(*point(88,a),r) for a in angles)]

def note(fold,line_count):
    x=216-fold; y=24+fold
    d=f'M64 24 H{x} L216 {y} V208 A24 24 0 0 1 192 232 H64 A24 24 0 0 1 40 208 V48 A24 24 0 0 1 64 24 Z M72 48 H{x} V{y} H192 V200 A8 8 0 0 1 184 208 H72 A8 8 0 0 1 64 200 V56 A8 8 0 0 1 72 48 Z'
    return [d,rect(80,136,88,16)]+([rect(80,176,56,16)] if line_count==2 else [])

def shutter(version):
    if version==1:
        frame=rr(16,72,224,112,56)+' '+rr(32,88,192,80,40)
        slide='M56 104 H152 A24 24 0 0 1 152 152 H56 A8 8 0 0 1 48 144 V112 A8 8 0 0 1 56 104 Z M152 112 A16 16 0 0 1 152 144 Z '+rect(72,116,8,24)
    else:
        frame=rr(16,64,224,128,24)+' '+rr(32,80,192,96,8)
        slide='M52 88 H152 A40 40 0 0 1 152 168 H52 A12 12 0 0 1 40 156 V100 A12 12 0 0 1 52 88 Z M152 104 A24 24 0 0 1 152 152 Z '+rect(64,112,12,32)+' '+rect(92,112,12,32)
    return [frame,slide]

def sheet(version, output, small=False):
    s=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 840"><path fill="#ffffff" d="M0 0H1024V840H0Z"/>']
    transforms=['','translate(256 0) scale(-1 1)','translate(256 256) rotate(180)','']
    def paths(name):return ''.join(re.findall(r'<path[^>]+/>',(P/name).read_text()))
    for row,t in enumerate(transforms):
        for col,n in enumerate('defg'):
            d=paths(f'{n}-symbol-v{version}.svg')
            if row==3:
                s.append(f'<path fill="#000000" d="M{col*256} 576h256v192h-256Z"/>')
                d=d.replace('#000000','#ffffff')
            s.append(f'<g transform="translate({col*256+40} {row*192+8}) scale(.6875)"><g transform="{t}">{d}</g></g>')
    for col,n in enumerate('defg'):
        for i,size in enumerate((16,18,32)):
            name=f'{n}-small.svg' if small and size<32 else f'{n}-symbol-v{version}.svg'
            s.append(f'<g transform="translate({col*256+60+i*48} 796) scale({size/256})">{paths(name)}</g>')
    s.append('</svg>')
    with (P/output).open('x') as f:f.write('\n'.join(s))

stage=sys.argv[1]
if stage=='v1':
    d=['M56 24 H216 V56 H24 Z']+[rect(24,y,48,32) for y in (68,112,156)]+['M24 200 H216 V232 H56 Z']
    write('d-symbol-v1.svg','Privacy blinds v1. Grid 4 units; five slats, each 32 high with 12-unit gaps. Upper and lower slats form 45-degree chamfered C arms; three 48-wide left slats establish the open counter.',d)
    write('e-symbol-v1.svg','C into dots v1. Grid 4 units; centre (128,128), centreline radius 88, solid radii 104 and 72, top terminal -45 degrees, solid end 180 degrees. Four radius-14 dots at 150,120,90,60 degrees share the centreline and equal 30-degree spacing. Polar coordinates rounded to two decimals.',dotted(180,[150,120,90,60],14))
    write('f-symbol-v1.svg','Turned corner v1. Grid 8 units; portrait note width 176, height 208, frame 24; outer radius 24 and inner radius 8. Black flap is 64 wide (36.4 percent of note width) at exactly 45 degrees. Two text lines are 16 high; flap and frame form one compound outline.',note(64,2))
    write('g-symbol-v1.svg','Shutter v1. Grid 4 units; horizontal track radius 56, frame 16. The left solid cover continues into the left half of a radius-24 lens, leaving a radius-16 semicircular lens hole. One 8 by 24 grip slot identifies the movable cover.',shutter(1))
    sheet(1,'craft-review-l2-v1.svg')
elif stage=='v2':
    d=['M72 24 H216 V56 H40 A32 32 0 0 1 72 24 Z']+[rect(24,y,48,32) for y in (68,112,156)]+['M40 200 H216 V232 H72 A32 32 0 0 1 40 200 Z']
    write('d-symbol-v2.svg','Privacy blinds v2. Grid 4 units; five slats, each 32 high with 12-unit gaps. Radius-32 outer arm corners replace the chamfers; three 48-wide left slats hold the open C silhouette. The right opening contains no crossbar.',d)
    ds=['M72 32 H216 V80 H24 A48 48 0 0 1 72 32 Z',rect(24,104,48,48),'M24 176 H216 V224 H72 A48 48 0 0 1 24 176 Z']
    write('d-small.svg','Privacy blinds small. Grid 8 units; three slats, each 48 high with equal 24-unit gaps. Radius-48 outer corners; middle slat only 48 wide, preserving the right-facing C counter at 16-18 px.',ds)
    write('e-symbol-v2.svg','C into dots v2. Grid 4 units for radii; centre (128,128), centreline radius 88, solid radii 104/72. Solid starts -45 degrees and ends 180 degrees; four radius-16 dots at 150,115,80,45 degrees, equally spaced by 35 degrees. Last dot mirrors the upper terminal. Polar coordinates rounded to two decimals.',dotted(180,[150,115,80,45],16))
    write('e-small.svg','C into dots small. Grid 4 units for radii; centreline radius 88, solid radii 104/72, terminals -45/45 degrees. Solid ends 180 degrees; three radius-18 dots at 145,95,45 degrees, equally spaced by 50 degrees to preserve separation. Polar coordinates rounded to two decimals.',dotted(180,[145,95,45],18))
    write('f-symbol-v2.svg','Turned corner v2. Grid 4 units; note width 176, height 208, frame 24; outer radius 24 and inner radius 8. Flap enlarged to 68 units (38.6 percent of width), exactly 45 degrees. One 88 by 16 text line gives the generous black underside priority.',note(68,1))
    write('f-small.svg','Turned corner small. Grid 4 units; same 68-unit fold, radius-24 exterior, radius-8 counter and 24-unit frame as v2. Text line removed so the black underside survives 16-18 px without competing interior detail.',note(68,0)[:1])
    write('g-symbol-v2.svg','Shutter v2. Grid 4 units; track radius 24, inner radius 8, frame 16. A radius-12 rectangular cover occupies the left half of the radius-40 lens; exposed half has a radius-24 real hole. Two 12 by 32 grip slots. The track is squared off to avoid a toggle silhouette.',shutter(2))
    gs=shutter(2);gs[1]=gs[1].replace(rect(64,112,12,32)+' '+rect(92,112,12,32),rect(76,108,16,40))
    write('g-small.svg','Shutter small. Grid 4 units; same radius-24 track, 16-unit frame, radius-40 lens and half-cover as v2. One enlarged 16 by 40 grip slot replaces two narrow slots for 16-18 px. All counters are genuine holes.',gs)
    sheet(2,'craft-review-l2.svg',True)
else: raise SystemExit('Use v1 or v2')
