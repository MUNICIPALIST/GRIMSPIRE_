# Ставит реактор, радар, ракету и буровую во внешнее кольцо карты обороны. Запускается один раз.
import json,math,re
from lmscan import N
G='g15/'; f=lambda q:('%.4f'%q).rstrip('0').rstrip('.') if abs(q)>1e-5 else '0'
def scene(name,res,shapes,extra):
    subs=''; nodes=''
    for i,sh in enumerate(shapes):
        kind,size,pos,yaw=sh[:4]; pitch=sh[4] if len(sh)>4 else 0
        n='' if i==0 else str(i); subs+=(f'[sub_resource type="BoxShape3D" id="s{i}"]\nsize = Vector3({", ".join(map(f,size))})\n\n' if kind=='box' else f'[sub_resource type="CylinderShape3D" id="s{i}"]\nheight = {f(size[1])}\nradius = {f(size[0])}\n\n')
        nodes+=f'\n[node name="Shape{n}" type="CollisionShape3D" parent="."]\nposition = Vector3({", ".join(map(f,pos))})\n'+(f'rotation = Vector3(0, {f(yaw)}, {f(pitch)})\n' if yaw or pitch else '')+f'shape = SubResource("s{i}")\n'
    o=f'[gd_scene format=3]\n\n[ext_resource type="PackedScene" path="res://assets/models/landmarks/{res}.glb" id="model"]\n[ext_resource type="Script" path="res://scenes/field/landmark.gd" id="script"]\n\n{subs}[node name="{name}" type="StaticBody3D"]\ncollision_mask = 0\nscript = ExtResource("script")\n'+extra+f'\n[node name="Model" parent="." instance=ExtResource("model")]\n'+nodes
    open(G+f'scenes/field/{res}.tscn','w',encoding='utf8',newline='\n').write(o)
V=lambda L:'PackedVector3Array('+', '.join(f(c) for x,y,z in L for c in(x,z,-y))+')'
BOX=json.load(open('lmk/new.json'))
base=lambda r,h:[('cyl',(r,h),(0,h/2,0),0)]
scene('Reactor','reactor',base(20,.8)+BOX['reactor'],f'smokes = {V([(17*math.cos(math.pi/4+math.pi/2*i),17*math.sin(math.pi/4+math.pi/2*i),9.5) for i in range(4)])}\nsmoke_size = 3.0\nsparks = {V([(12,-3,4.5)])}\nblink = 0.6\n')
scene('Radar','radar',base(14.5,.6)+BOX['radar'],'spin = 0.12\nblink = 1.0\n')
scene('Launch','launch',base(16.5,1.2)+BOX['launch'],'blink = 0.8\n')
scene('Rig','rig',base(15.5,.5)+BOX['rig'],f'smokes = {V([(17,13,24)])}\nsmoke_size = 2.5\nsparks = {V([(0,0,8.5)])}\nblink = 2.0\n')
PL={'Reactor':(0,250,25),'Rig':(60,250,26),'Radar':(120,250,19),'Launch':(300,252,22)}
p=G+'scenes/defense/defense_level.tscn'; s=open(p,encoding='utf8',newline='').read(); nl='\r\n' if '\r\n' in s else '\n'; s=s.replace('\r\n','\n')
gone=set()
for n,(d,r,rad) in PL.items():
    a=math.radians(d); cx,cz=r*math.cos(a),r*math.sin(a)
    for nm,q,v,z in N:
        if re.match('Cliff|Edge|Side',nm): continue
        if math.hypot(v[0]-cx,v[2]-cz)<rad+3: gone.add(nm); print(n,'убирает',nm,q)
hard=[n for n in gone if re.search('Portal|Post|Gate|Lane|Skyrail|Wreck|Spire|Colossus',n)]; assert not hard,hard
gone|={g[:-4] for g in gone if g.endswith('Body')}
B=re.split(r'\n(?=\[)',s); keep=[]
for b in B:
    m=re.match(r'\[node name="([^"]+)"[^\n]*parent="([^"]+)"',b)
    if m and (m.group(1) in gone or m.group(1).removesuffix('Body') in gone or m.group(2).split('/')[-1] in gone or m.group(2).split('/')[-1].removesuffix('Body') in gone): continue
    if b.startswith('[editable path=') and b.split('"')[1].split('/')[-1] in gone: continue
    keep.append(b)
print('убрано узлов',len(B)-len(keep)); B=keep
new=[]
for n,(d,r,rad) in PL.items():
    a=math.radians(d); new.append(f'[node name="{n}" parent="Field" groups=["navigation_source"] instance=ExtResource("f_{n.lower()}")]\nposition = Vector3({f(r*math.cos(a))}, 0, {f(r*math.sin(a))})\nrotation = Vector3(0, {f(-a-math.pi/2)}, 0)\n')
i=max(j for j,b in enumerate(B) if re.match(r'\[node name="[^"]+" parent="Field"',b)); B[i+1:i+1]=new
i=max(j for j,b in enumerate(B) if b.startswith('[ext_resource')); B[i]=B[i].rstrip('\n'); B[i+1:i+1]=[f'[ext_resource type="PackedScene" path="res://scenes/field/{n.lower()}.tscn" id="f_{n.lower()}"]' for n in PL][:-1]+[f'[ext_resource type="PackedScene" path="res://scenes/field/launch.tscn" id="f_launch"]\n']
open(p,'w',encoding='utf8',newline='').write('\n'.join(B).replace('\n',nl))
