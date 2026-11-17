from pathlib import Path
import re,json,html,subprocess,shutil
R=Path('design/logo/kit');P=R/'presentation';W=R/'work/k3';spec=json.loads((P/'presentation.json').read_text())
shutil.copyfile(P/'presentation.html',W/'presentation-generated.html')
font='Thonburi, Sukhumvit Set, sans-serif'
def text(x,y,s,size=24,color='#101114'):
 return f'<text x="{x}" y="{y}" fill="{color}" font-family="{font}" font-size="{size}">{html.escape(s)}</text>'
def rect(x,y,w,h,c,r=0):return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{c}"/>'
counter=0
def art(file,x,y,w,h):
 global counter
 counter+=1;s=(P/file).read_text();vb=re.search(r'viewBox="([^"]+)"',s)[1];body=s[s.index('>',s.index('<svg'))+1:s.rindex('</svg>')];body=body.replace('bodyTone',f'tone{counter}')
 return f'<svg x="{x}" y="{y}" width="{w}" height="{h}" viewBox="{vb}">{body}</svg>'
slides=[]
def slide(title,body):
 n=len(slides)+1
 s=f'<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="800" viewBox="0 0 1280 800" lang="th">'+rect(0,0,1280,800,'#f3f5f8')+text(64,64,'Clipnoir / อัตลักษณ์ฉบับสมบูรณ์',18,'#5f6b78')+text(64,128,title,36)+body+text(64,762,'17 พฤศจิกายน 2026 · แบบที่อนุมัติแล้ว',16,'#5f6b78')+text(1190,762,str(n),16,'#5f6b78')+'</svg>'
 slides.append(s);(P/'slides'/f'slide-{n:02}.svg').write_text(s);subprocess.run(['rsvg-convert',str(P/'slides'/f'slide-{n:02}.svg'),'-o',str(P/'slides'/f'slide-{n:02}.png')],check=True)
slide('เส้นตัว C ที่กลายเป็นจุด',art('../clipnoir-wordmark-color-light.svg',80,240,730,200)+art('../appicon/appicon.svg',890,235,290,290)+text(80,515,'ข้อความที่ถูกซ่อน',32)+text(80,570,'เรียบง่ายในชื่อ มีความหมายในรายละเอียด',24,'#5f6b78'))
b=text(64,205,'แอปจัดการคลิปบอร์ดบน Mac ที่ช่วยซ่อนความลับ',28)+text(64,252,'จากผู้ชมขณะแชร์หน้าจอ โดยยังคงใช้งานได้อย่างเรียบง่าย',28)
for j,a in enumerate(spec['adjectives']):b+=rect(64,310+j*102,1152,82,'#ffffff',12)+text(96,363+j*102,a,30)
b+=text(64,670,'ตัว C ต้องชัด จุดต้องเท่ากัน และชื่อ Clipnoir ต้องอ่านง่าย',24)
slide('บุคลิกที่ต้องการ',b)
b=''
for i,j in enumerate(spec['journey']):
 x=64+i*292;b+=rect(x,195,272,420,'#ffffff',12)+art(j['file'],x+28,225,216,216)+text(x+20,490,j['name'],26)
 # Deliberate Thai line wrapping avoids clipping vowels/tone marks.
 lines=[['เริ่มจากตัว C','ที่เส้นกลายเป็นจุด'],['เพิ่มส่วนเส้นทึบ','ให้ตัวอักษรเด่นขึ้น'],['คืนความหนา 32','และเปิดช่องตัว C ให้ชัด'],['เพิ่มรัศมี 4','คงหน้าตัดแบนและจุดเดิม']][i]
 for k,line in enumerate(lines):b+=text(x+20,540+36*k,line,20)
b+=text(64,685,'ปลายเส้นยังแบน — ไม่ทำเป็นหัวกลม เพราะจะดูเหมือนจุดอีกเม็ด',24)
slide('จากแนวคิดสู่แบบสุดท้าย',b)
b=rect(64,184,365,460,'#ffffff',12)+art('../clipnoir-symbol.svg',96,220,300,300)+text(96,596,'สัญลักษณ์ / รัศมีมุม 4',22)
b+=rect(461,184,755,220,'#ffffff',12)+art('../clipnoir-wordmark-color-light.svg',491,215,685,160)
b+=rect(461,424,755,220,'#101114',12)+art('../clipnoir-wordmark-color-dark.svg',491,455,685,160)
b+=text(64,690,'ตัว C คือสัญลักษณ์อยู่แล้ว · จุดบนตัว i คงเป็นสีหมึกหรือสีขาว',24)
slide('สัญลักษณ์และชื่อที่ใช้จริง',b)
# Six software contexts, rendered with the approved colour artwork.
b='';titles=['ไอคอนแอป','ส่วนหัว README','แท็บเบราว์เซอร์','เว็บไซต์','สติกเกอร์','สื่อสังคม']
for i,title in enumerate(titles):
 x=64+(i%3)*392;y=180+(i//3)*264;dark=i in (1,5);b+=rect(x,y,368,240,'#101114' if dark else '#ffffff',12)+text(x+20,y+216,title,20,'#ffffff' if dark else '#101114')
 if i==0:b+=art('../appicon/appicon.svg',x+108,y+10,150,150)
 if i==1:b+=text(x+20,y+38,'Clipnoir / README',16,'#a9b3bf')+art('../clipnoir-wordmark-color-dark.svg',x+24,y+60,320,88)+text(x+24,y+174,'คลิปบอร์ดที่รู้จักเก็บความลับ',16,'#ffffff')
 if i==2:
  b+=rect(x+16,y+30,336,46,'#e4e9ef',7)+art('../web/clipnoir-favicon.svg',x+28,y+45,16,16)+text(x+54,y+61,'Clipnoir',18)+text(x+24,y+130,'เก็บไว้ให้คุณเห็น',23)
 if i==3:b+=art('../clipnoir-wordmark-color-light.svg',x+24,y+24,210,58)+text(x+24,y+130,'แชร์งาน ไม่แชร์ความลับ',24)+text(x+24,y+168,'ดาวน์โหลดสำหรับ Mac',18)
 if i==4:b+=art('../clipnoir-symbol.svg',x+112,y+12,144,144)
 if i==5:b+=art('../appicon/appicon.svg',x+20,y+20,80,80)+text(x+114,y+66,'Clipnoir',26,'#ffffff')+text(x+24,y+145,'รู้ทัน มีลูกเล่นนิดๆ',23,'#ffffff')
slide('เมื่ออยู่ในชีวิตประจำวัน',b)
menu=(R/'clipnoir-menubar.svg').read_text();paths=''.join(re.findall(r'<path[^>]+/>',menu))
b=''
for i,(label,color,op) in enumerate([('ปกติ','#101114',1),('โหมดแชร์','#F2A23A',1),('พักการบันทึก','#101114',.4)]):
 x=64+i*392;b+=rect(x,210,368,350,'#ffffff',12)+text(x+24,260,label,28)
 body=paths.replace('#000000',color);b+=f'<svg x="{x+120}" y="300" width="128" height="128" viewBox="0 0 256 256" opacity="{op}">{body}</svg>'
 b+=text(x+24,506,['ภาพแม่แบบ','สีอำพัน เต็มความทึบ','ภาพแม่แบบ ความทึบ 40%'][i],20)
b+=text(64,620,'เปิดโหมดแชร์พร้อมพักการบันทึก → ใช้สีอำพันเต็มความทึบ',26)+text(64,680,'ใช้รูปทรงเดียวกันทุกสถานะ · ห้ามหมุนหรือทำภาพเคลื่อนไหววน',23)
slide('แถบเมนูสามสถานะ',b)
b=''
for i,(name,col,rgb) in enumerate([('Noir','#101114','16, 17, 20'),('พื้นเข้ม','#1c1e22','28, 30, 34'),('ขอบด้านใน','#30363e','48, 54, 62'),('ขาว','#ffffff','255, 255, 255'),('Share amber','#F2A23A','242, 162, 58')]):
 x=64+i*232;b+=rect(x,196,208,146,col,10)+text(x,386,name,22)+text(x,424,col,21)+text(x,458,'RGB '+rgb,17)
b+=text(64,535,'ในแอป: อำพันหมายถึงโหมดแชร์เท่านั้น',26)+text(64,580,'ในแบรนด์: จุดอำพันสื่อถึงความลับที่ซ่อนอยู่ เป็นเพียงการตกแต่ง',24)+text(64,625,'อำพันบนขาวมีคอนทราสต์ประมาณ 2:1 ห้ามใช้สื่อความหมายลำพัง',23)+text(64,680,'ชื่อโลโก้สูงอย่างน้อย 24 px · เล็กกว่านี้ใช้ไอคอนหรือข้อความธรรมดา',23)
slide('สีและหลักการใช้งาน',b)
# The SVG-backed HTML and PNGs use the same exact slide sources.
(P/'presentation.html').write_text('<!doctype html><html lang="th"><meta charset="utf-8"><title>Clipnoir — อัตลักษณ์ฉบับสมบูรณ์</title><style>body{margin:0;background:#d5dce5;font-family:Thonburi,"Sukhumvit Set",sans-serif}section{width:1280px;margin:24px auto}svg{display:block} @media print{section{margin:0;break-after:page}}</style>'+''.join('<section>'+s+'</section>' for s in slides)+'</html>')
# Keep the requested skill-generated board too, localised for Thai readers.
s=(W/'presentation-generated.html').read_text().replace("lang='en'","lang='th'").replace('system-ui,-apple-system,Segoe UI,sans-serif','Thonburi,"Sukhumvit Set",system-ui,sans-serif')
for a,b in {'What we heard':'สิ่งที่ต้องการ','The brief':'โจทย์การออกแบบ',' · in use':' · การใช้งานจริง','App icon':'ไอคอนแอป','Website':'เว็บไซต์','Sticker':'สติกเกอร์','Social':'สื่อสังคม','Favicon':'ไอคอนแท็บ'}.items():s=s.replace(a,b)
s=s.replace('letter-spacing:-.02em','letter-spacing:0').replace('letter-spacing:-.01em','letter-spacing:0')
(P/'tool-board.html').write_text(s)
(P/'README.md').write_text('''# Thai presentation

Open `presentation.html` for the complete seven-slide deck; `slides/slide-01.png` through `slide-07.png` are 1280 × 800 exports, with matching SVG sources. Content is Thai and uses the installed Thonburi / Sukhumvit Set font stack.

`presentation.json` is the input spec for the logo-design skill's `presentation_board.py`, with software industry, all six requested mockups and explicit colour artwork (`symbol_on_tile`, `lockup_on_dark`). Its four-slide board is preserved as `tool-board.html`, localised to Thai. The complete deck adds the journey, states and palette and uses consistent SVG layouts.

The requested `--png-dir presentation/slides` browser export was attempted. Chrome was detected but produced no screenshot in the sandbox. The seven delivered PNGs were rendered with rsvg-convert from the matching SVG slides instead. This is not a browser screenshot of tool-board.html. No renderer was installed or downloaded.
''')
print('Rendered 7 slides via rsvg-convert.')
