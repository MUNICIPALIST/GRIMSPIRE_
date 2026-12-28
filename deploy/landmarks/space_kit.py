exec(open('lm_common.py',encoding='utf8').read())
# Космические постройки для всех видов карты: g15/assets/models/style/style_kit3.glb
# Запуск из папки со stylekit.py и lm_common.py: blender -b -P space_kit.py
def ring(k,m,R,z,r,seg=24,sub=6): k.tube(m,[(R*math.cos(2*PI*i/seg),R*math.sin(2*PI*i/seg),z) for i in range(seg+1)],r,sub)
def legs(k,R,z,n=4,r=.12,foot=.45):
    for i in range(n):
        a=2*PI*(i+.5)/n; c,s=math.cos(a),math.sin(a); k.tube('t_steel',[(R*.55*c,R*.55*s,z),(R*c,R*s,.12)],r,6); k.cyl('t_metal',R*c,R*s,.06,foot,.12,8)
NAMES=[]
def fin(k): NAMES.append(k.n); return k.done()
# --- тарелка связи
k=K('Dish'); k.cyl('trim',0,0,.2,2.2,.4,8); k.cyl('t_metal',0,0,1.6,.75,2.6,10,.55); k.cyl('t_steel',0,0,3.0,.95,.35,12)
k.box('t_paint',0,-.2,3.7,1.1,1.3,1.1,.12); t=.62
b=bmesh.new(); bmesh.ops.create_cone(b,cap_ends=True,segments=20,radius1=.5,radius2=3.4,depth=1.1); bmesh.ops.rotate(b,cent=(0,0,0),matrix=Matrix.Rotation(t,3,'X'),verts=b.verts); bmesh.ops.translate(b,vec=(0,-1.2,5.0),verts=b.verts); k.put(b,'t_paint')
c=Vector((0,-1.2,5.0)); ax=Vector((0,-math.sin(t),math.cos(t)))
for i in range(3):
    a=2*PI*i/3; u=Vector((math.cos(a),math.sin(a)*math.cos(t),math.sin(a)*math.sin(t)))*3.0; k.tube('t_steel',[c+ax*.5+u,c+ax*3.2],.05,5)
p=c+ax*3.2; k.cyl('t_metal',p.x,p.y,p.z,.22,.5,8,rot=(t,0,0)); k.cyl('glow_red',p.x,p.y,p.z+.35,.08,.12,6)
k.box('t_accent',1.5,.9,.75,.8,.6,.9,.05); k.box('glow_blue',1.5,.58,.9,.5,.04,.25,0); fin(k)
# --- жилой купол
k=K('Habitat'); k.cyl('trim',0,0,.25,4.6,.5,10); k.cyl('t_paint',0,0,1.3,4.0,1.7,16)
b=bmesh.new(); bmesh.ops.create_uvsphere(b,u_segments=16,v_segments=8,radius=4.0); bmesh.ops.delete(b,geom=[v for v in b.verts if v.co.z<-.01],context='VERTS'); bmesh.ops.scale(b,vec=(1,1,.62),verts=b.verts); bmesh.ops.translate(b,vec=(0,0,2.15),verts=b.verts); k.put(b,'t_paint')
ring(k,'t_metal',4.02,2.15,.16,16); ring(k,'t_metal',2.9,3.85,.12,16); k.cyl('t_steel',0,0,4.75,.8,.35,10); k.cyl('glow_blue',0,0,4.95,.5,.08,10)
for i in range(8):
    a=2*PI*i/8+.2
    if i!=0: k.box('glow_warm',4.02*math.cos(a),4.02*math.sin(a),1.5,.1,.9,.5,0,(0,0,a))
    k.box('t_metal',4.05*math.cos(a+PI/8),4.05*math.sin(a+PI/8),1.3,.3,.3,1.8,.04,(0,0,a+PI/8))
k.box('t_metal',4.6,0,1.15,1.8,2.0,2.3,.1); k.box('t_accent',5.52,0,1.05,.06,1.3,1.9,0); k.box('glow_red',5.56,0,2.15,.04,.5,.12,0)
k.tube('t_steel',[(-2,-2,4.0),(-2.4,-2.4,6.3)],.04,5); k.cyl('t_metal',-3.4,2.6,.9,.7,1.5,10); k.cyl('t_metal',-2.4,3.5,.7,.5,1.1,10); fin(k)
# --- посадочный модуль
k=K('Lander'); legs(k,4.2,2.0,4,.14,.6)
k.box('hull',0,0,2.9,4.2,7.4,2.0,.5); k.box('t_metal',0,0,1.95,3.4,6.2,.4,.12); k.box('hull',0,-4.3,3.0,2.6,2.2,1.5,.45); k.box('glow_blue',0,-5.38,3.25,1.9,.06,.5,0)
for e in(-1,1):
    k.box('t_paint',e*3.1,.6,3.1,2.4,3.4,.3,.08,(0,-e*.18,0)); k.cyl('t_metal',e*4.1,.6,2.85,.75,1.7,10); k.cyl('glow_warm',e*4.1,.6,1.97,.5,.06,10); k.box('t_accent',e*2.15,-1.2,3.2,.08,2.2,.5,0)
    k.cyl('t_metal',e*1.1,3.9,2.9,.7,.9,10,.55,(PI/2,0,0)); k.cyl('dark',e*1.1,4.36,2.9,.5,.05,10,rot=(PI/2,0,0))
k.box('t_metal',0,1.2,4.05,1.6,2.4,.35,.1); k.tube('t_steel',[(.5,2,4.2),(.5,2.3,5.6)],.035,5); k.box('t_metal',0,-1.0,1.0,1.6,.12,2.2,.02,(.5,0,0)); fin(k)
# --- вышка связи
k=K('Relay'); k.cyl('trim',0,0,.2,1.8,.4,8)
S=((-1,-1),(1,-1),(1,1),(-1,1)); Z=[.3+i*2.4 for i in range(6)]; W=lambda z:1.5-z*.085
for s,q in S: k.tube('t_paint',[(s*W(z),q*W(z),z) for z in Z],.09,5)
for j in range(5):
    for i in range(4): a,b_=S[i],S[(i+1)%4]; k.tube('t_steel',[(a[0]*W(Z[j]),a[1]*W(Z[j]),Z[j]),(b_[0]*W(Z[j+1]),b_[1]*W(Z[j+1]),Z[j+1])],.04,4); k.tube('t_steel',[(a[0]*W(Z[j+1]),a[1]*W(Z[j+1]),Z[j+1]),(b_[0]*W(Z[j+1]),b_[1]*W(Z[j+1]),Z[j+1])],.04,4)
k.box('t_metal',0,0,12.5,1.3,1.3,.5,.08); k.tube('t_steel',[(0,0,12.7),(0,0,16.2)],.06,5); k.cyl('glow_red',0,0,16.3,.13,.22,6)
for a,z in((.4,9.2),(2.5,10.4),(4.4,8.0)): k.cyl('t_paint',1.05*math.cos(a),1.05*math.sin(a),z,.75,.3,10,.15,(0,PI/2,a))
k.box('t_metal',1.6,-1.2,.9,1.2,.9,1.3,.06); k.box('glow_blue',1.6,-1.67,1.1,.7,.04,.3,0); fin(k)
# --- энергопилон
k=K('Pylon'); k.cyl('trim',0,0,.25,2.0,.5,6); k.cyl('t_metal',0,0,1.4,1.1,1.9,6,.75)
for i in range(3):
    a=2*PI*i/3; c_,s_=math.cos(a),math.sin(a); k.tube('hull_dark',[(1.3*c_,1.3*s_,.5),(1.05*c_,1.05*s_,5.0),(.45*c_,.45*s_,8.6)],.22,5,.1)
k.cyl('glow_blue',0,0,4.6,.42,5.0,8,.2)
for z,r in((3.0,1.1),(4.8,.95),(6.6,.75)): ring(k,'t_steel',r,z,.09,12,5)
k.cyl('t_metal',0,0,8.7,.5,.5,6,.2); k.cyl('glow_blue',0,0,9.15,.16,.5,6,.02); fin(k)
# --- топливные баки
k=K('Tanks'); k.box('trim',0,0,.15,6.4,4.4,.3,.05)
for x,r,h in((-1.8,1.35,4.2),(1.1,1.35,3.6),(3.0,.75,2.4)):
    k.cyl('t_paint',x,0,.3+h/2,r,h,14); k.cyl('t_metal',x,0,.3+h+.12,r*.8,.25,14,r*.4); [ring(k,'t_steel',r+.02,.3+h*f,.05,14,4) for f in(.25,.75)]; k.box('t_accent',x,-r-.01,.3+h*.5,.7,.03,.45,0)
k.tube('t_steel',[(-1.8,-1.2,1.0),(-.4,-1.6,1.0),(1.1,-1.2,1.0)],.1,6); k.tube('t_steel',[(1.1,1.2,.8),(2.2,1.3,.8),(3.0,.6,.8)],.08,6); k.box('t_metal',-.4,1.7,.8,1.1,.7,1.0,.05); k.box('glow_warm',-.4,2.06,.9,.6,.03,.25,0); fin(k)
# --- упавшая капсула
k=K('Pod'); k.blob('burnt',0,0,-.1,2.6,2.3,.5,.2,2)
k.cyl('hull',0,.2,1.15,1.25,2.6,12,.7,(.5,.25,0)); k.cyl('burnt',-.45,-.75,.35,1.3,.5,12,1.0,(.5,.25,0)); k.cyl('t_metal',.36,.9,2.1,.5,.4,10,.3,(.5,.25,0))
k.box('t_accent',.95,-.3,1.3,.05,.9,1.0,0,(.5,.25,.3)); k.box('glow_red',-1.0,.1,1.25,.05,.4,.14,0,(.5,.25,-.3)); k.tube('cloth',[(.4,1.0,2.3),(1.6,2.4,1.2),(2.6,3.4,.1)],.05,4); k.blob('cloth',2.9,3.7,.12,1.4,1.0,.12,.3,2); fin(k)
# --- монолит
k=K('Monolith'); k.blob('burnt',0,0,0,2.4,2.2,.45,.2,2)
for x,y,h,w,t_ in((0,0,10.5,1.5,.1),(1.5,.7,5.2,.9,-.16),(-1.3,-.9,3.6,.75,.2)):
    k.cyl('obsidian',x,y,h/2,w,h,5,w*.35,(t_,t_*.6,.3)); k.cyl('glow_violet',x,y,h*.55,w*.72,h*.5,5,w*.5,(t_,t_*.6,.3+PI/5))
ring(k,'glow_violet',2.6,.12,.06,18,4); fin(k)
# --- грузовой челнок на площадке
k=K('Shuttle'); k.cyl('trim',0,0,.15,6.2,.3,8); k.cyl('t_accent',0,0,.31,5.4,.03,8); legs(k,2.6,1.5,3,.12,.5)
k.cyl('hull',0,0,2.3,1.7,6.6,10,1.05,(PI/2,0,0)); k.cyl('hull',0,-4.1,2.3,1.05,1.7,10,.3,(PI/2,0,0)); k.box('glow_blue',0,-4.3,2.85,1.0,.9,.12,.02,(-.45,0,0))
for e in(-1,1): k.box('t_paint',e*2.6,1.4,2.2,3.4,2.2,.16,.05,(0,-e*.12,-e*.3)); k.box('t_paint',e*.9,2.7,3.6,.12,1.5,1.7,.04,(.35,e*.3,0)); k.cyl('t_metal',e*1.9,3.0,2.2,.55,1.6,10,.4,(PI/2,0,0)); k.cyl('glow_warm',e*1.9,3.82,2.2,.33,.05,10,rot=(PI/2,0,0))
k.box('t_metal',3.6,-3.2,.8,1.2,1.2,1.0,.05); k.box('t_accent',3.9,-1.6,.6,.9,.9,.6,.04); fin(k)
for n in('glow_blue','glow_warm','glow_red','glow_violet','obsidian','dark','cloth','hull','hull_dark','burnt'): mat(n)
VIEW.update(glow_warm=(1,.7,.3),glow_violet=(.7,.3,1),obsidian=(.03,.03,.05),dark=(.02,.02,.02),hull=(.6,.62,.65),hull_dark=(.16,.17,.2),cloth=(.5,.42,.3))
x=0
for n in NAMES: D.objects[n].location.x=x; x+=16
shots('sk',[((x/2-8,-95,26),(x/2-8,0,4)),((x/2-8,95,30),(x/2-8,0,4))])
for n in NAMES: D.objects[n].location.x=0
bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath='g15/assets/models/style/style_kit3.glb',export_format='GLB',export_yup=True,export_animations=False,use_selection=False)
