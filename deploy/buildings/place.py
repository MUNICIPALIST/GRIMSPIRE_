# Ставит терминал, сборочный цех и исследовательский комплекс на карту обороны. Запускается один раз:
# python deploy/buildings/place.py (из папки проекта). Всё, что стояло на их месте, убирает.
import math,re,sys
PL={'Terminal':(180,250,31),'Factory':(240,250,30),'Research':(0,188,27)}
p='scenes/defense/defense_level.tscn'; s=open(p,encoding='utf8',newline='').read(); nl='\r\n' if '\r\n' in s else '\n'; s=s.replace('\r\n','\n')
f=lambda q:('%.4f'%q).rstrip('0').rstrip('.') if abs(q)>1e-5 else '0'
B=re.split(r'\n(?=\[)',s); N=[]
for b in B:
    m=re.match(r'\[node name="([^"]+)"[^\n]*parent="([^"]+)"',b)
    if not m: continue
    t=re.search(r'\ntransform = Transform3D\(([^)]*)\)',b); q=re.search(r'\nposition = Vector3\(([^)]*)\)',b)
    v=[float(x) for x in t.group(1).split(',')][-3:] if t else [float(x) for x in q.group(1).split(',')] if q else None
    if v and '/' not in m.group(2): N.append((m.group(1),m.group(2),v))
gone=set()
for n,(d,r,rad) in PL.items():
    a=math.radians(d); cx,cz=r*math.cos(a),r*math.sin(a)
    for nm,par,v in N:
        if re.match('Cliff|Edge|Side',nm) or par in('.','HeroBounds'): continue
        if math.hypot(v[0]-cx,v[2]-cz)<rad+3: gone.add(nm); print(n,'убирает',nm,par)
hard=[n for n in gone if re.search('Portal|Post|Gate|Lane|Skyrail|Wreck|Spire|Colossus|Reactor|Radar|Launch|Rig|Pad',n)]; assert not hard,hard
if '--dry' in sys.argv: sys.exit()
gone|={g[:-4] for g in gone if g.endswith('Body')}; keep=[]
for b in B:
    m=re.match(r'\[node name="([^"]+)"[^\n]*parent="([^"]+)"',b)
    if m and (m.group(1) in gone or m.group(1).removesuffix('Body') in gone or m.group(2).split('/')[-1] in gone or m.group(2).split('/')[-1].removesuffix('Body') in gone): continue
    if b.startswith('[editable path=') and b.split('"')[1].split('/')[-1] in gone: continue
    keep.append(b)
print('убрано узлов',len(B)-len(keep)); B=keep
new=[f'[node name="{n}" parent="Buildings" instance=ExtResource("b_{n.lower()}")]\nposition = Vector3({f(r*math.cos(math.radians(d)))}, 0, {f(r*math.sin(math.radians(d)))})\nrotation = Vector3(0, {f(-math.radians(d)-math.pi/2)}, 0)\n' for n,(d,r,rad) in PL.items()]
i=max(j for j,b in enumerate(B) if re.match(r'\[node name="[^"]+" parent="Buildings"',b)); B[i+1:i+1]=new
i=max(j for j,b in enumerate(B) if b.startswith('[ext_resource')); B[i]=B[i].rstrip('\n'); B[i+1:i+1]=[f'[ext_resource type="PackedScene" path="res://scenes/buildings/{n.lower()}.tscn" id="b_{n.lower()}"]' for n in PL][:-1]+[f'[ext_resource type="PackedScene" path="res://scenes/buildings/{list(PL)[-1].lower()}.tscn" id="b_{list(PL)[-1].lower()}"]\n']
open(p,'w',encoding='utf8',newline='').write('\n'.join(B).replace('\n',nl))
