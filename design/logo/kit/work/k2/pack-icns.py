from pathlib import Path
import ast,struct,zlib,subprocess
R=Path('design/logo/kit');W=R/'work/k2'
for n in ast.parse((R/'work/check-k1.py').read_text()).body:
 if isinstance(n,ast.FunctionDef) and n.name=='png':exec(compile(ast.Module(body=[n],type_ignores=[]),'<PNG reader>','exec'))
chunks=[]
def chunk(tag,data):chunks.append(tag.encode()+struct.pack('>I',len(data)+8)+data)
# Legacy 1x 16/32 RGB + explicit alpha ensures iconutil and older icon consumers decode them.
for name,rgbtag,alphatag in [('icon_16x16.png','is32','s8mk'),('icon_32x32.png','il32','l8mk')]:
 _,_,data=png(R/'appicon/Clipnoir.iconset'/name)
 encoded=bytearray()
 for channel in range(3):
  values=data[channel::4]
  for i in range(0,len(values),128):
   packet=values[i:i+128];encoded.append(len(packet)-1);encoded.extend(packet)
 chunk(rgbtag,bytes(encoded));chunk(alphatag,data[3::4])
for tag,name in [('ic11','icon_16x16@2x.png'),('ic12','icon_32x32@2x.png'),('ic07','icon_128x128.png'),('ic13','icon_128x128@2x.png'),('ic08','icon_256x256.png'),('ic14','icon_256x256@2x.png'),('ic09','icon_512x512.png'),('ic10','icon_512x512@2x.png')]:chunk(tag,(R/'appicon/Clipnoir.iconset'/name).read_bytes())
body=b''.join(chunks);(W/'Clipnoir-compat.icns').write_bytes(b'icns'+struct.pack('>I',len(body)+8)+body)
r=subprocess.run(['iconutil','-c','iconset',str(W/'Clipnoir-compat.icns'),'-o',str(W/'compat-roundtrip.iconset')],capture_output=True,text=True)
log=f'decode exit={r.returncode}\n{r.stdout}{r.stderr}';assert r.returncode==0
for f in (R/'appicon/Clipnoir.iconset').glob('*.png'):
 a=png(f);b=png(W/'compat-roundtrip.iconset'/f.name)
 assert a==b,f.name
log+='All 10 decoded images match original RGBA pixels exactly.\n'
r=subprocess.run(['iconutil','-c','icns',str(W/'compat-roundtrip.iconset'),'-o',str(R/'appicon/Clipnoir.icns')],capture_output=True,text=True)
log+=f'encode exit={r.returncode}\n{r.stdout}{r.stderr}'
if r.returncode:
 (R/'appicon/Clipnoir.icns').write_bytes((W/'Clipnoir-compat.icns').read_bytes())
 log+='Delivered compatible packed ICNS; native decode verified, native encode unavailable.\n'
(W/'iconutil-final.txt').write_text(log);print(log)
