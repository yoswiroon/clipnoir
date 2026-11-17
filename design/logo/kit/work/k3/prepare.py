from pathlib import Path
import json,hashlib,re
R=Path('design/logo/kit');W=R/'work/k3';C=Path('design/logo/concepts')
(W/'preserve.json').write_text(json.dumps({str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in list(C.rglob('*'))+[R/'appicon/Clipnoir.icns',Path('design/mocks/panel.html')] if p.is_file()},indent=2))
moved=[]
for p in R.rglob('*amber-i*.svg'):
 if 'work' not in p.relative_to(R).parts:
  q=W/p.relative_to(R);q.parent.mkdir(parents=True,exist_ok=True);p.rename(q);moved.append(str(p))
(W/'moved.json').write_text(json.dumps(moved,indent=2))
p=Path('design/mocks/menubar.html');s=p.read_text();(W/'menubar-before.html').write_text(s)
paths=''.join(re.findall(r'<path[^>]+/>',(R/'clipnoir-menubar.svg').read_text())).replace('fill="#000000"','fill="currentColor"')
glyph='<svg viewBox="0 0 256 256" aria-hidden="true">'+paths+'</svg>'
s,n=re.subn(r'<svg viewBox="0 0 20 20".*?</svg>',glyph,s,flags=re.S);assert n==4
# Remove copied panel-only rules, retaining shared board caption geometry.
a=s.index('.board{');b=s.index('.menu-board{')
s=s[:a]+'''figure{margin:0 0 32px}figcaption{font-size:12px;color:var(--muted);margin:8px 0 0 48px}
html[data-transparency=reduce]{--glass:var(--base);--veil:var(--line)}
html[data-transparency=reduce] .menu{backdrop-filter:none;-webkit-backdrop-filter:none}
html[data-contrast=more]{--muted:var(--ink);--glass:var(--paper);--veil:var(--paper)}
html[data-contrast=more] .menu,html[data-contrast=more] button{outline:1px solid var(--ink)}
@media(prefers-reduced-transparency:reduce){html:not([data-transparency]){--glass:var(--base);--veil:var(--line)}}
@media(prefers-contrast:more){html:not([data-contrast]){--muted:var(--ink);--glass:var(--paper);--veil:var(--paper)}}

'''+s[b:]
p.write_text(s)
spec={'brand':'Clipnoir','deck_title':'อัตลักษณ์ฉบับสมบูรณ์','label':'แบบที่อนุมัติแล้ว','date':'17 พฤศจิกายน 2026','tagline':'เส้นตัว C ที่กลายเป็นจุด — ข้อความที่ถูกซ่อน','brief':'แอปจัดการคลิปบอร์ดบน Mac ที่ช่วยซ่อนความลับจากผู้ชมขณะแชร์หน้าจอ โดยยังคงใช้งานได้อย่างเรียบง่าย','adjectives':['สงบ ไว้ใจได้','รู้ทัน มีลูกเล่นนิดๆ','ประณีต เรียบ'],'criteria':'ตัว C ต้องอ่านได้ก่อนเป็นภาพเคลื่อนไหว จุดมีขนาดเท่ากัน ปลายเส้นยังแบน และคำว่า Clipnoir ต้องอ่านง่าย','industry':'software','mockups':['app-icon','readme','favicon-tab','website','sticker','social'],'nav':['วิธีใช้','ความเป็นส่วนตัว','ดาวน์โหลด'],'brand_color':'#F2A23A','tile_color':'#101114','greyscale':False,'final':True,'concepts':[{'name':'ตัว C ที่กลายเป็นจุด','symbol':'../clipnoir-symbol.svg','lockup':'../clipnoir-wordmark-color-light.svg','avatar':'../web/clipnoir-favicon.svg','symbol_on_tile':'../appicon/appicon.svg','symbol_on_dark':'../web/favicon.svg','lockup_on_dark':'../clipnoir-wordmark-color-dark.svg','idea':'เส้นตัว C ที่กลายเป็นจุด — ข้อความที่ถูกซ่อน','rationale':['เส้นโค้งต่อเนื่องให้ความรู้สึกสงบและมั่นคง','จุดสื่อถึงข้อความที่ถูกปิดบัง โดยไม่ใช้รูปกุญแจหรือโล่','มุมปลายเส้นมนเล็กน้อย แต่ยังแยกจากจุดกลมได้','ตัว C ในชื่อคือสัญลักษณ์เดียวกัน จุดบนตัว i ยังคงเป็นสีหมึกหรือสีขาว']}], 'journey':[{'name':'v2','file':'../../concepts/e-symbol-v2.svg','line':'เริ่มจากตัว C ที่เส้นค่อยๆ กลายเป็นจุด'}, {'name':'E3-arc','file':'../../concepts/e3-arc-symbol.svg','line':'เพิ่มส่วนเส้นทึบ ให้ตัวอักษรเด่นขึ้น'}, {'name':'E4','file':'../../concepts/e4-arc-32-symbol.svg','line':'คืนความหนา 32 และเปิดช่องตัว C ให้ชัด'}, {'name':'มุมปลายเส้นมน','file':'../clipnoir-symbol.svg','line':'เพิ่มรัศมี 4 โดยคงหน้าตัดแบนและจุดเดิม'}]}
(R/'presentation/presentation.json').write_text(json.dumps(spec,ensure_ascii=False,indent=2))
print('Moved:',moved,'; replaced glyphs:',n)
