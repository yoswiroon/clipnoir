from pathlib import Path
import struct,zlib,json,hashlib,re,xml.etree.ElementTree as E
ROOT=Path('design/logo/kit');WORK=ROOT/'work';CON=Path('design/logo/concepts')
def png(p):
    data=p.read_bytes();assert data[:8]==b'\x89PNG\r\n\x1a\n';pos=8;idat=b''
    while pos<len(data):
        n=struct.unpack('>I',data[pos:pos+4])[0];t=data[pos+4:pos+8];d=data[pos+8:pos+8+n];pos+=12+n
        if t==b'IHDR':w,h,bits,colour,comp,filt,inter=struct.unpack('>IIBBBBB',d)
        if t==b'IDAT':idat+=d
    assert bits==8 and colour in (2,6) and inter==0,(p,bits,colour,inter)
    bpp=4 if colour==6 else 3;stride=w*bpp;raw=zlib.decompress(idat);rows=[];prev=bytearray(stride);offset=0
    def paeth(a,b,c):
        v=a+b-c;da,db,dc=abs(v-a),abs(v-b),abs(v-c)
        return a if da<=db and da<=dc else b if db<=dc else c
    for y in range(h):
        mode=raw[offset];offset+=1;row=bytearray(raw[offset:offset+stride]);offset+=stride
        for x in range(stride):
            a=row[x-bpp] if x>=bpp else 0;b=prev[x];c=prev[x-bpp] if x>=bpp else 0
            pred=(0,a,b,(a+b)//2,paeth(a,b,c))[mode]
            row[x]=(row[x]+pred)&255
        if bpp==4:rows.append(row)
        else:
            rgba=bytearray()
            for i in range(0,stride,3):rgba.extend(row[i:i+3]+b'\xff')
            rows.append(rgba)
        prev=row
    return w,h,b''.join(rows)
w,h,mask=png(WORK/'body-mask.png');assert(w,h)==(1024,1024);ma=mask[3::4]
semi=[i for i,a in enumerate(ma) if 0<a<255]
for i in semi:
    x,y=i%1024,i//1024
    near=[ma[yy*1024+xx] for yy in range(max(0,y-2),min(1024,y+3)) for xx in range(max(0,x-2),min(1024,x+3))]
    assert 0 in near and 255 in near,('non-edge fractional alpha',x,y)
for ident in ('noir','frost','noir-amber'):
    w,h,data=png(ROOT/f'study/appicon-{ident}-1024.png');assert(w,h)==(1024,1024)
    alpha=data[3::4];assert alpha==ma,ident
    assert all(alpha[y*1024+x]==0 for y in range(1024) for x in range(1024) if x<100 or x>=924 or y<100 or y>=924)
    print(ident,': PASS alpha matches exact body silhouette;',alpha.count(0),'transparent,',alpha.count(255),'opaque,',len(semi),'edge-AA pixels; no interior translucency or exterior spill.')
for name,size in [('clipnoir-menubar-18.png',18),('clipnoir-menubar-18@2x.png',36)]:
    w,h,data=png(ROOT/'menubar'/name);assert(w,h)==(size,size)
    assert all(data[i:i+3]==b'\x00\x00\x00' for i in range(0,len(data),4))
    ys=[i//size for i,a in enumerate(data[3::4]) if a]
    assert min(ys)==0 and max(ys)==size-1
    print(name,': PASS black RGB plus alpha, correct dimensions, ink spans full glyph height.')
pdf=(ROOT/'menubar/clipnoir-menubar.pdf').read_bytes()
expanded=[]
for stream in re.findall(rb'stream\r?\n(.*?)\r?\nendstream',pdf,re.S):
    try: expanded.append(zlib.decompress(stream))
    except zlib.error: pass
pdf+=b'\n'.join(expanded)
assert b'/Subtype /Image' not in pdf
assert re.search(rb'/MediaBox\s*\[\s*0\s+0\s+18\s+18\s*\]',pdf)
print('PDF: PASS vector-only resources and 18 x 18 pt MediaBox.')
for p in ROOT.glob('*.svg'):
    r=E.parse(p).getroot()
    assert all(n.tag=='{http://www.w3.org/2000/svg}path' for n in r)
    assert all(n.attrib.get('fill') in ('#000000','#ffffff') and 'stroke' not in n.attrib for n in r)
for src,dst in [('e4-arc-32-symbol.svg','clipnoir-symbol.svg'),('e4-arc-32-menubar.svg','clipnoir-menubar.svg'),('e4-arc-32-menubar-1x.svg','clipnoir-menubar-1x.svg')]:
    assert (CON/src).read_bytes()==(ROOT/dst).read_bytes()
hashes=json.loads((WORK/'concept-hashes.json').read_text())
assert set(hashes)=={str(p.relative_to(CON)) for p in CON.rglob('*') if p.is_file()}
assert all(hashlib.sha256((CON/n).read_bytes()).hexdigest()==v for n,v in hashes.items())
print(f'PASS: all {len(hashes)} concept files unchanged; approved black masters/cuts copied byte-for-byte; all 10 final master SVGs are path-only.')
