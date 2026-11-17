"""Original E3 geometry. New files only; refuses to overwrite existing output."""
from pathlib import Path
import math,re,json,hashlib
P=Path(__file__).parent
snapshot={f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in P.iterdir() if f.is_file()}
def write(name,comment,paths):
    with (P/name).open('x') as f:
        f.write(f'<!-- {comment} -->\n<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" role="img" aria-label="Clipnoir {name[:-4]}">\n')
        for d in paths:f.write(f'  <path fill="#000000" fill-rule="evenodd" d="{d}"/>\n')
        f.write('</svg>\n')
def dot(x,y,r):return f'M{x-r:.2f} {y:.2f} A{r} {r} 0 1 1 {x+r:.2f} {y:.2f} A{r} {r} 0 1 1 {x-r:.2f} {y:.2f} Z'
def pt(r,a,dx=0):
    a=math.radians(a);return f'{128+dx+r*math.cos(a):.2f} {128+r*math.sin(a):.2f}'
def arc(small=False):
    w,radius,dr,start,end,angles=(40,84,22,-45,120,[70,20]) if small else (20,94,11,-30,90,[70,50,30])
    # Centre the actual outer extents, then add 5 units (~2%) rightward optical overshoot.
    right=max(128+104*math.cos(math.radians(start)),*(128+radius*math.cos(math.radians(a))+dr for a in angles))
    dx=133-(24+right)/2
    d=f'M{pt(104,start,dx)} A104 104 0 1 0 {pt(104,end,dx)} L{pt(104-w,end,dx)} A{104-w} {104-w} 0 1 1 {pt(104-w,start,dx)} Z'
    dots=' '.join(dot(128+dx+radius*math.cos(math.radians(a)),128+radius*math.sin(math.radians(a)),dr) for a in angles)
    comment=f'Arc control. Grid 2 units for radii; exact polar construction. Outer radius 104, inner radius {104-w}, centreline radius {radius}, stroke {w}; solid sweep {(start-end)%360} degrees from {start} to {end}. {len(angles)} dots radius {dr}, equal angular spacing {angles[0]-angles[1]} degrees, diameter 10 percent above stroke. Actual horizontal extent is centred at x=133 (5-unit optical overshoot); centre shifted right {dx:.2f}. Coordinates rounded to two decimals.'
    write('e3-arc-'+('small' if small else 'symbol')+'.svg',comment,[d,dots])
def moved(d,dx,dy):
    # Explicit coordinate construction below uses pairs only, with H/V expanded here.
    tokens=re.findall(r'[A-Za-z]|-?\d+(?:\.\d+)?',d);out=[];i=0
    while i<len(tokens):
        cmd=tokens[i];i+=1;out.append(cmd)
        n={'M':2,'L':2,'C':6,'A':7,'H':1,'V':1,'Z':0}[cmd]
        values=list(map(float,tokens[i:i+n]));i+=n
        if cmd in ('M','L','C'):
            values=[v+(dx if j%2==0 else dy) for j,v in enumerate(values)]
        elif cmd=='A':values[-2]+=dx;values[-1]+=dy
        elif cmd=='H':values[0]+=dx
        elif cmd=='V':values[0]+=dy
        out.extend(f'{v:g}' for v in values)
    return ' '.join(out)
def baseline(small=False):
    w=40 if small else 24
    inner=104-w;lower=56-w;iy=208-w
    d=f'M128 24 H232 V{24+w} H128 A{inner} {inner} 0 0 0 {24+w} 128 V152 A{lower} {lower} 0 0 0 80 {iy} V208 A56 56 0 0 1 24 152 V128 A104 104 0 0 1 128 24 Z'
    dr,gap,centres=(22,24,[126,194]) if small else (13,12,[105,143,181,219])
    y=208-w/2;dx=5;dy=8 if small else 12
    dots=' '.join(dot(x+dx,y+dy,dr) for x in centres)
    comment=f'Baseline C. Grid 4 units, plus 5-unit rightward optical correction and {dy}-unit vertical correction. Upper circular corner radii 104/{inner}; lower circular corner radii 56/{lower}; stroke {w}. Lower arc ends horizontally at x=85. {len(centres)} baseline dots radius {dr}, diameter {(2*dr/w-1)*100:.2f} percent above stroke, clear gaps {gap} including the transition from solid to first dot. Outer bounds centre x=133. No circular dot trail.'
    write('e3-baseline-'+('small' if small else 'symbol')+'.svg',comment,[moved(d,dx,dy),dots])
def corner_top(x,y,r):
    # Two cubic segments. Curvature is zero at straight joins; first and second
    # derivatives match at the 45-degree join (a=.2r, k=.2r).
    return f'C{x+.8*r} {y} {x+.4*r} {y} {x+.2*r} {y+.2*r} C{x} {y+.4*r} {x} {y+.8*r} {x} {y+r}'
def corner_bottom(x,y,r):
    return f'C{x} {y+.8*r} {x} {y+.4*r} {x+.2*r} {y+.2*r} C{x+.4*r} {y} {x+.8*r} {y} {x+r} {y}'
def squircle(small=False):
    w=40 if small else 24
    # Outer goes top-right around left to bottom-left terminal; inner is reversed.
    outer=f'M232 24 H112 {corner_top(24,24,88)} V160 '
    # Bottom-left quarter from left vertical to horizontal baseline.
    def down(x,y,r):return f'C{x} {y+.2*r} {x} {y+.6*r} {x+.2*r} {y+.8*r} C{x+.4*r} {y+r} {x+.8*r} {y+r} {x+r} {y+r}'
    outer+=down(24,160,56)+' V'+str(216-w)+' '
    # Reverse inner bottom curve, then reverse inner top.
    r=56-w;x=24+w;y=160
    inner=f'C{x+.8*r} {y+r} {x+.4*r} {y+r} {x+.2*r} {y+.8*r} C{x} {y+.6*r} {x} {y+.2*r} {x} {y} V112 '
    r=88-w;x=24+w;y=24+w
    inner+=f'C{x} {y+.8*r} {x} {y+.4*r} {x+.2*r} {y+.2*r} C{x+.4*r} {y} {x+.8*r} {y} 112 {y} H232 Z'
    dr,gap,centres=(22,24,[126,194]) if small else (13,12,[105,143,181,219])
    y=216-w/2;dx=5;dy=4
    comment=f'Squircle C. Grid 4 units; two cubic segments per corner with control fractions .2/.4/.8, zero curvature at straight joins and matched first/second derivatives at the diagonal join. Outer corner modules 88 top and 56 bottom; inner modules {88-w}/{56-w}; nominal stroke {w} on straights. {len(centres)} baseline dots radius {dr}, diameter {(2*dr/w-1)*100:.2f} percent above stroke; {gap}-unit clear gaps, including arc-to-dot transition. Optical correction +5 x, +4 y, horizontal extent centred x=133. No tile container.'
    write('e3-squircle-'+('small' if small else 'symbol')+'.svg',comment,[moved(outer+inner,dx,dy),' '.join(dot(x+dx,y+dy,dr) for x in centres)])
for fn in (arc,baseline,squircle):fn();fn(True)
# Exact 512-pixel master cells, then real-size light/dark small cuts, then masters at 32.
def paths(name):return ''.join(re.findall(r'<path[^>]+/>',(P/name).read_text()))
names=['arc','baseline','squircle']
s=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1536 2320"><path fill="#ffffff" d="M0 0H1536V2320H0Z"/>']
for row,t in enumerate(['','translate(256 0) scale(-1 1)','translate(256 256) rotate(180)','']):
    for col,n in enumerate(names):
        d=paths(f'e3-{n}-symbol.svg')
        if row==3:
            s.append(f'<path fill="#000000" d="M{col*512} 1536h512v512h-512Z"/>');d=d.replace('#000000','#ffffff')
        s.append(f'<g transform="translate({col*512} {row*512}) scale(2)"><g transform="{t}">{d}</g></g>')
for col,n in enumerate(names):
    for row,y in enumerate([2080,2160]):
        d=paths(f'e3-{n}-small.svg')
        if row:
            s.append(f'<path fill="#000000" d="M{col*512} 2136h512v80h-512Z"/>');d=d.replace('#000000','#ffffff')
        for i,size in enumerate([16,18,32]):s.append(f'<g transform="translate({col*512+176+i*64} {y}) scale({size/256})">{d}</g>')
    d=paths(f'e3-{n}-symbol.svg')
    s.append(f'<g transform="translate({col*512+240} 2256) scale(.125)">{d}</g>')
s.append('</svg>')
with (P/'craft-review-e3.svg').open('x') as f:f.write('\n'.join(s))
assert all(hashlib.sha256((P/n).read_bytes()).hexdigest()==h for n,h in snapshot.items())
with (P/'e3-preserved-files.json').open('x') as f:json.dump(snapshot,f,indent=2)
print(f'Created six masters/cuts; verified {len(snapshot)} pre-existing files unchanged.')
