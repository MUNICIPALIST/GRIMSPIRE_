exec(open('lm_common.py',encoding='utf8').read())
# Четыре сооружения внешнего кольца: реактор, радар, ракета на старте, буровая.
import json
def ring(k,m,R,z,r,seg=48,sub=8): k.tube(m,[(R*math.cos(2*PI*i/seg),R*math.sin(2*PI*i/seg),z) for i in range(seg+1)],r,sub)
def plate(k,m,r0,r1,z,h,seg=48):
    b=bmesh.new(); V=[[b.verts.new((r*math.cos(2*PI*i/seg),r*math.sin(2*PI*i/seg),y)) for i in range(seg)] for r,y in((r0,z),(r1,z),(r1,z+h),(r0,z+h))]
    for i in range(seg):
        for p in range(4): b.faces.new((V[p][i],V[p][(i+1)%seg],V[(p+1)%4][(i+1)%seg],V[(p+1)%4][i]))
    bmesh.ops.recalc_face_normals(b,faces=b.faces); k.put(b,m)
def lattice(k,cx,cy,w0,w1,z0,z1,n,m='t_paint',d='t_steel',r=.16):
    Z=[z0+(z1-z0)*j/n for j in range(n+1)]; W=lambda z:w0+(w1-w0)*(z-z0)/(z1-z0); C=lambda z,s,q:(cx+s*W(z)/2,cy+q*W(z)/2,z)
    S=((-1,-1),(1,-1),(1,1),(-1,1))
    for s,q in S: k.tube(m,[C(z,s,q) for z in Z],r,6)
    for j in range(n):
        for i in range(4):
            a,b=S[i],S[(i+1)%4]; k.tube(d,[C(Z[j],*a),C(Z[j+1],*b)],r*.45,4); k.tube(d,[C(Z[j+1],*a),C(Z[j+1],*b)],r*.45,4)
def rail(k,R,z,seg=24):
    for y in(.55,1.05): ring(k,'t_steel',R,z+y,.045,48,5)
    [k.cyl('t_steel',R*math.cos(2*PI*i/seg),R*math.sin(2*PI*i/seg),z+.55,.05,1.1,6) for i in range(seg)]
def ramp(k,x0,y0,x1,y1,z1,w=3.0):
    L=math.hypot(x1-x0,y1-y0); a=math.atan2(y1-y0,x1-x0); s=math.atan2(z1,L)
    k.box('t_metal',(x0+x1)/2,(y0+y1)/2,z1/2-.12,math.hypot(L,z1),w,.24,.02,(0,-s,a))
    for t in(-1,1):
        ox,oy=-math.sin(a)*t*w/2,math.cos(a)*t*w/2
        k.tube('t_steel',[(x0+ox,y0+oy,1.0),(x1+ox,y1+oy,z1+1.0)],.05,5); [k.tube('t_steel',[(x0+(x1-x0)*f+ox,y0+(y1-y0)*f+oy,z1*f),(x0+(x1-x0)*f+ox,y0+(y1-y0)*f+oy,z1*f+1.0)],.045,5) for f in(0,.33,.66,1)]
    return ('box',(math.hypot(L,z1),.24,w),((x0+x1)/2,z1/2-.12,-(y0+y1)/2),a,s)
BOX={}
# ================= РЕАКТОР
k=K('Reactor'); B=[]
k.cyl('trim',0,0,.4,21,.8,8); k.cyl('t_metal',0,0,.95,19.5,.3,8); k.cyl('t_accent',0,0,.85,20.2,.12,8)
RT,ZT,rt=11.0,7.4,3.1
ring(k,'t_paint',RT,ZT,rt,64,18)
for i in range(16):
    a=2*PI*i/16; e=Vector((math.cos(a),math.sin(a),0)); c=e*RT+Vector((0,0,ZT))
    k.tube('t_metal',[c+(e*math.cos(2*PI*j/20)+Vector((0,0,1))*math.sin(2*PI*j/20))*(rt+.25) for j in range(21)],.42,6)
    k.box('glow_blue',*(e*(RT+rt+.5)+Vector((0,0,ZT))),.12,1.3,.5,.02,(0,0,a))
    if i%4==2:
        k.box('t_metal',*(e*RT+Vector((0,0,2.0))),3.4,3.4,2.6,.25,(0,0,a)); k.box('t_paint',*(e*RT+Vector((0,0,3.6))),2.6,2.6,1.0,.2,(0,0,a)); B.append(('box',(3.4,4.2,3.4),(e.x*RT,2.1,-e.y*RT),a))
        for t in(-1,1): k.tube('t_steel',[e*(RT+t*4.5)+Vector((0,0,.8)),e*(RT+t*1.8)+Vector((0,0,ZT-2.4))],.22,6)
# сердце: колонна с открытым светящимся ядром
k.cyl('t_metal',0,0,2.2,4.2,3.0,24,3.4); k.cyl('glow_blue',0,0,9.5,1.5,12,20); k.cyl('t_metal',0,0,16.5,3.4,2.0,24,4.0); k.cyl('t_paint',0,0,18.6,4.0,2.2,24,2.2); k.cyl('t_steel',0,0,21,.5,3,10); k.cyl('glow_red',0,0,22.7,.3,.5,8)
for i in range(6): a=PI/3*i; k.cyl('t_steel',2.9*math.cos(a),2.9*math.sin(a),9.5,.32,12.5,8); [k.box('t_metal',2.9*math.cos(a),2.9*math.sin(a),z,.9,.9,.3,.05,(0,0,a)) for z in(6,9.5,13)]
for i in range(8): a=PI/4*i+PI/8; k.tube('t_steel',[(3.2*math.cos(a),3.2*math.sin(a),15.5),((RT-rt+.3)*math.cos(a),(RT-rt+.3)*math.sin(a),ZT+1.2)],.2,6); k.tube('glow_blue',[(1.7*math.cos(a),1.7*math.sin(a),ZT),((RT-rt)*math.cos(a),(RT-rt)*math.sin(a),ZT)],.12,5)
B.append(('cyl',(4.2,20),(0,10,0),0))
# градирни по углам и трубы
for i in range(4):
    a=PI/4+PI/2*i; x,y=17*math.cos(a),17*math.sin(a)
    k.cyl('t_steel',x,y,3.3,3.0,5.0,24,2.2); k.cyl('t_steel',x,y,7.3,2.2,3.0,24,2.7); k.cyl('t_metal',x,y,.95,3.3,.5,24); k.cyl('t_accent',x,y,8.85,2.75,.14,24); k.cyl('burnt',x,y,8.7,2.3,.1,20)
    k.tube('t_paint',[(x,y,4),(x*.82,y*.82,6.5),(RT*math.cos(a),RT*math.sin(a),ZT+rt+.2)],.5,8); k.tube('t_orange',[(x+1.5,y-1.5,.9),(x*.7,y*.7,.95),(4*math.cos(a),4*math.sin(a),1.2)],.3,6)
    B.append(('cyl',(3.1,9),(x,4.5,-y),0))
# мостик вокруг тора и пандус к нему (со стороны -Y: туда смотрит база)
plate(k,'t_metal',RT+rt+.9,RT+rt+3.4,3.6,.25,64); rail(k,RT+rt+3.3,3.85,32)
for i in range(16): a=2*PI*i/16+PI/16; k.cyl('t_steel',(RT+rt+2.9)*math.cos(a),(RT+rt+2.9)*math.sin(a),2.2,.16,2.9,6)
B.append(ramp(k,0,-27.5,0,-17.0,3.85,3.2))
# пульт у подножия
k.box('t_metal',6,-18.5,1.5,2.4,1.2,1.4,.1); k.box('glow_blue',6,-19.12,1.9,1.8,.05,.5,.01)
k.done(.6); BOX['reactor']=B
glow('glow_red',(1,.08,.03),6); glow('glow_blue',(.3,.8,1),5)
out('reactor',('Reactor',)); shots('reactor',(((-45,-55,26),(0,0,7)),((22,-30,5),(0,0,7)),((0,-30,3),(0,0,8))))
for o in list(D.objects): D.objects.remove(o)
# ================= РАДАР
k=K('Radar'); B=[]
k.cyl('trim',0,0,.3,15,.6,10); k.box('t_paint',-7,4,3.1,11,8,5,.2); k.box('t_metal',-7,4,5.9,11.6,8.6,.6,.1); k.box('t_metal',-7,-.1,1.4,2.2,.25,2.8,.03); k.box('glow_white',-7,-.2,3.4,2.0,.06,.3,.01)
for i in range(4): k.box('glow_blue',-11+2.6*i,-.06,4.4,1.4,.06,.5,.01)
k.box('t_metal',-9.5,5,6.9,3,2.4,1.4,.1); k.cyl('t_steel',-4.5,5.5,7.0,.9,1.6,14)
B.append(('box',(11,6,8),(-7,3,-4),0))
k.cyl('t_metal',5,0,1.6,4.2,2.0,24,3.4); k.cyl('t_paint',5,0,6.5,2.6,8.0,24,2.1); [k.cyl('t_steel',5,0,z,2.75,.3,24) for z in(3,5.5,8,10.3)]; k.cyl('t_metal',5,0,11.2,3.3,1.4,24)
B.append(('cyl',(3.6,12),(5,6,0),0))
for i in range(3):
    a=2*PI*i/3+.5; x,y=11.5*math.cos(a),11.5*math.sin(a)
    if abs(x+7)<7 and abs(y-4)<5: continue
    lattice(k,x,y,1.4,.5,.6,14,7,'t_steel','t_steel',.08); k.cyl('glow_red',x,y,14.3,.18,.4,8); B.append(('cyl',(.9,14),(x,7,-y),0))
for i in range(10): a=2*PI*i/10; k.box('t_accent',14.3*math.cos(a),14.3*math.sin(a),.75,.5,3.2,.5,.08,(0,0,a))
k.done(.6)
k=K('RadarSpin')
# вилка и тарелка: начало координат — верх мачты
for s in(-1,1): k.box('t_metal',0,s*3.0,2.2,1.4,.8,5.2,.12); k.cyl('t_steel',0,s*3.0,4.2,.9,1.2,16,None,(PI/2,0,0))
k.cyl('t_metal',0,0,.3,3.0,.6,24)
T=Matrix.Translation((0,0,4.2))@Matrix.Rotation(math.radians(38),4,'Y')
b=bmesh.new(); RD=12.0; NR=10; SG=40; F=lambda r:r*r/26.0
V=[[b.verts.new((r*math.cos(2*PI*i/SG),r*math.sin(2*PI*i/SG),F(r)+o)) for i in range(SG)] for r,o in [(RD*j/NR if j else .3,0) for j in range(NR+1)]+[(RD*j/NR if j else .3,-.22) for j in range(NR,-1,-1)]]
for j in range(len(V)-1):
    for i in range(SG): b.faces.new((V[j][i],V[j][(i+1)%SG],V[j+1][(i+1)%SG],V[j+1][i]))
bmesh.ops.recalc_face_normals(b,faces=b.faces); bmesh.ops.transform(b,matrix=T,verts=b.verts); k.put(b,'t_paint')
def tp(p): return T@Vector(p)
for i in range(12): a=2*PI*i/12; k.tube('t_steel',[tp((1.2*math.cos(a),1.2*math.sin(a),F(1.2)-.3)),tp((RD*math.cos(a),RD*math.sin(a),F(RD)-.32))],.14,5)
for r in(4,8,RD): k.tube('t_metal',[tp((r*math.cos(2*PI*i/SG),r*math.sin(2*PI*i/SG),F(r)-.3)) for i in range(SG+1)],.16,5)
for i in range(4): a=PI/2*i+PI/4; k.tube('t_steel',[tp((7*math.cos(a),7*math.sin(a),F(7))),tp((0,0,10.5))],.1,5)
k.cyl('t_metal',*tp((0,0,10.4)),.7,1.4,12,None,(0,math.radians(38),0)); k.cyl('glow_red',*tp((0,0,11.3)),.3,.5,8,None,(0,math.radians(38),0))
k.box('t_metal',*tp((0,0,-1.4)),3.2,3.2,2.2,.2,(0,math.radians(38),0)); k.box('t_accent',*tp((-RD+.2,0,F(RD)-.1)),.3,3,.5,.05,(0,math.radians(38),0))
k.done(.6); D.objects['RadarSpin'].location=(5,0,11.9); BOX['radar']=B
out('radar',('Radar','RadarSpin')); shots('radar',(((-30,-38,18),(2,0,10)),((26,-20,6),(3,0,12))))
for o in list(D.objects): D.objects.remove(o)
# ================= РАКЕТА НА СТАРТЕ
k=K('Launch'); B=[]
k.cyl('trim',0,0,.6,17,1.2,8); k.cyl('t_metal',0,0,1.3,15.5,.2,8); k.box('burnt',0,-9,1.32,5,14,.25,.05); k.box('t_accent',0,-16.2,1.0,7,.5,.9,.05)
k.cyl('t_metal',0,0,2.0,4.6,1.4,8,3.9); [k.box('t_steel',4.2*math.cos(PI/2*i+PI/4),4.2*math.sin(PI/2*i+PI/4),3.0,1.2,1.2,2.4,.1,(0,0,PI/2*i+PI/4)) for i in range(4)]
B.append(('cyl',(4.8,4),(0,2,0),0))
# башня обслуживания
lattice(k,9.5,0,5.0,4.0,1.2,40,13,'t_paint','t_steel',.22); k.box('t_metal',9.5,0,40.6,5.2,5.2,1.0,.1); k.cyl('t_steel',9.5,0,44,.14,6,6); k.cyl('glow_red',9.5,0,47.1,.25,.5,8)
for z in(12,22,31): k.box('t_metal',5.2,0,z,5.2,1.6,.5,.06); k.box('t_accent',2.9,0,z+.1,.5,2.2,1.4,.08); [k.tube('t_steel',[(7.3,s*.8,z+.25),(3.0,s*.8,z+.25),],.05,4) for s in(-1,1)]; k.box('glow_white',9.5,-2.56,z+1.5,2.4,.06,.4,.01)
k.box('t_metal',9.5,0,2.6,4.4,4.4,2.8,.15); B.append(('box',(5.2,40,5.2),(9.5,20,0),0))
# баки и трубы
for s in(-1,1):
    x,y=-10.5,s*6.0; k.blob('t_paint',x,y,4.6,3.1,3.1,3.1,0,3); [k.tube('t_steel',[(x+2.2*math.cos(a),y+2.2*math.sin(a),1.3),(x+2.4*math.cos(a),y+2.4*math.sin(a),3.9)],.16,6) for a in(.8,2.4,3.9,5.5)]; k.cyl('t_accent',x,y,4.6,3.14,.3,32)
    k.tube('t_orange',[(x,y,7.6),(x,y,8.4),(-5,s*2.5,8.4),(-4.6,s*2.2,3.2),(-3.2,s*1.4,2.6)],.24,6); B.append(('cyl',(3.2,7.8),(x,3.9,-y),0))
for i in range(3): a=2*PI*i/3+PI/6; x,y=15.2*math.cos(a),15.2*math.sin(a); lattice(k,x,y,1.3,.3,1.2,46,12,'t_steel','t_steel',.07); B.append(('cyl',(.8,45),(x,23,-y),0))
k.box('t_metal',-3,13,2.2,3.0,1.4,1.6,.1); k.box('glow_blue',-3,12.28,2.6,2.2,.05,.5,.01)
k.done(.6)
k=K('RocketBody')
# ракета: начало координат — у сопел
k.cyl('t_paint',0,0,13.5,2.5,22,32); k.cyl('t_paint',0,0,27.5,2.5,6,32,1.5); k.cyl('t_paint',0,0,32,1.5,3,32,.5); k.cyl('t_accent',0,0,33.9,.5,.8,16,.08)
for z in(6,14.5,23): k.cyl('t_metal',0,0,z,2.56,.5,32)
k.cyl('t_accent',0,0,19,2.54,2.2,32); k.cyl('t_metal',0,0,2.2,2.55,.9,32)
for i in range(4):
    a=PI/2*i+PI/4; x,y=3.5*math.cos(a),3.5*math.sin(a)
    k.cyl('t_paint',x,y,8.5,1.15,13,20); k.cyl('t_accent',x,y,16,1.15,2,20,.2); k.cyl('t_metal',x,y,1.3,.7,1.6,16,1.05); k.cyl('burnt',x,y,.48,1.0,.05,14)
    k.box('t_metal',2.4*math.cos(a),2.4*math.sin(a),10,1.6,.4,.6,.05,(0,0,a)); k.box('t_metal',2.4*math.cos(a),2.4*math.sin(a),4,1.6,.4,.6,.05,(0,0,a))
    b=a+PI/4; k.box('t_metal',3.2*math.cos(b),3.2*math.sin(b),3.6,2.4,.16,4.2,.03,(0,.25,b))
for i in range(5): a=2*PI*i/5; k.cyl('t_metal',1.3*math.cos(a),1.3*math.sin(a),1.6,.5,1.8,14,.85); k.cyl('burnt',1.3*math.cos(a),1.3*math.sin(a),.68,.8,.05,12)
k.box('glow_blue',0,-2.52,21.5,.9,.06,.9,.01)
k.done(.6); D.objects['RocketBody'].location=(0,0,3.6); BOX['launch']=B
out('launch',('Launch','RocketBody')); shots('launch',(((-40,-52,24),(2,0,18)),((20,-26,5),(2,0,14))))
for o in list(D.objects): D.objects.remove(o)
# ================= БУРОВАЯ
k=K('Rig'); B=[]
DZ=7.0
k.cyl('trim',0,0,.25,16,.5,10)
for sx in(-1,1):
    for sy in(-1,1):
        x,y=sx*9,sy*7; k.cyl('t_paint',x,y,DZ/2,1.25,DZ,18); k.cyl('t_metal',x,y,.8,1.9,.6,18); k.cyl('t_accent',x,y,DZ-.6,1.32,.4,18); B.append(('cyl',(1.4,DZ),(x,DZ/2,-y),0))
    k.tube('t_steel',[(sx*9,-7,1.5),(sx*9,7,DZ-1)],.22,6); k.tube('t_steel',[(sx*9,7,1.5),(sx*9,-7,DZ-1)],.22,6)
for sy in(-1,1): k.tube('t_steel',[(-9,sy*7,1.5),(9,sy*7,DZ-1)],.22,6); k.tube('t_steel',[(9,sy*7,1.5),(-9,sy*7,DZ-1)],.22,6)
k.box('t_metal',0,0,DZ+.3,22,18,.6,.06); k.box('trim',0,0,DZ+.62,21,17,.06,0)
for x0,y0,x1,y1 in((-11,-9,11,-9),(11,-9,11,9),(11,9,-11,9),(-11,9,-11,-9)):
    for z in(.55,1.05): k.tube('t_steel',[(x0,y0,DZ+.6+z),(x1,y1,DZ+.6+z)],.05,5)
    n=8; [k.cyl('t_steel',x0+(x1-x0)*i/n,y0+(y1-y0)*i/n,DZ+1.15,.055,1.1,6) for i in range(n)]
# вышка и бур
lattice(k,0,0,6.5,1.8,DZ+.6,DZ+33,11,'t_paint','t_steel',.2); k.box('t_metal',0,0,DZ+33.4,2.6,2.6,.8,.08); k.cyl('t_steel',0,0,DZ+36,.12,4.5,6); k.cyl('glow_red',0,0,DZ+38.4,.25,.5,8)
k.cyl('t_steel',0,0,DZ/2+8,.4,DZ+16,12); k.cyl('t_accent',0,0,DZ+17,1.0,2.2,14); k.cyl('t_metal',0,0,.9,1.6,1.4,16,1.0); k.box('t_metal',0,0,DZ+1.4,3.4,3.4,1.4,.12)
# надстройки на палубе
k.box('t_paint',-6.5,4.5,DZ+2.3,6,6,3.4,.15); k.box('t_metal',-6.5,4.5,DZ+4.2,6.4,6.4,.4,.08); [k.box('glow_white',-6.5+1.8*i-1.8,1.46,DZ+2.8,1.1,.06,.6,.01) for i in range(3)]
k.box('t_metal',6.5,-5,DZ+1.7,5,4,2.2,.15); k.cyl('t_steel',7.5,5,DZ+2.2,1.6,3.2,18); k.cyl('t_steel',4.0,5.5,DZ+2.2,1.3,3.2,18)
# кран
k.cyl('t_metal',-8,-6,DZ+1.8,.9,2.4,14); k.tube('t_accent',[(-8,-6,DZ+3),(-17,-12,DZ+10)],.3,6); k.tube('t_steel',[(-8,-6,DZ+6),(-17,-12,DZ+10)],.06,4); k.tube('t_steel',[(-8,-6,DZ+3),(-8,-6,DZ+6.2)],.2,6); k.tube('t_steel',[(-17,-12,DZ+10),(-17,-12,DZ+4)],.04,4); k.box('t_orange',-17,-12,DZ+3.3,1.6,1.6,1.4,.08)
# факел
k.tube('t_steel',[(11,9,DZ+.6),(17,13,DZ+15)],.3,6); k.tube('t_steel',[(11,5,DZ+.6),(17,13,DZ+11)],.12,5); k.cyl('burnt',17,13,DZ+15.4,.5,1.0,10,.7); k.cyl('glow_red',17,13,DZ+16.1,.45,.4,10)
# баки на земле и трубы
for i,(x,y) in enumerate(((-15,3),(-15,-4.5),(14.5,-10))):
    k.cyl('t_paint',x,y,3.6,2.9,6.2,24); k.cyl('t_metal',x,y,.75,3.1,.5,24); k.cyl('t_paint',x,y,7.0,2.9,.7,24,1.6); k.cyl('t_accent',x,y,5.5,2.94,.3,24)
    k.tube('t_orange',[(x,y,7.3),(x,y,8.2),(x*.6,y*.6,8.2),(x*.55,y*.55,DZ+.4)],.22,6); B.append(('cyl',(3.0,7.4),(x,3.7,-y),0))
B.append(ramp(k,0,-23.5,0,-9.0,DZ+.6,3.2)); B.append(('box',(22,.6,18),(0,DZ+.3,0),0,0))
k.box('t_metal',3,-7.5,DZ+1.3,2.4,1.2,1.4,.1); k.box('glow_blue',3,-8.12,DZ+1.7,1.8,.05,.5,.01)
k.done(.6); BOX['rig']=B
out('rig',('Rig',)); shots('rig',(((-42,-50,24),(0,0,14)),((24,-28,10),(0,0,12))))
json.dump(BOX,open('lmk/new.json','w'))
