import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'air'))
import airkit
from airkit import *
g=bpy.data.materials.new('glass'); MATS['glass']=g; ORDER.append('glass')
WHO=sys.argv[-2]; OUTP=sys.argv[-1]; S=(-1,1); T=math.tau
def ring(r,y,n,turn=0): return [(r*math.sin(T*i/n+turn),y,r*math.cos(T*i/n+turn)) for i in range(n)]
def lathe(p,prof,n=16,mat='plate',turn=None,bevel=.05): p.loft([ring(r,y,n,(math.pi/n if turn is None else turn)) for r,y in prof],mat,bevel)
def shell(p,prof,n,mat,turn=None,thick=.0):   # тонкая стенка без крышек
    t=math.pi/n if turn is None else turn; b=bmesh.new(); L=[[b.verts.new(G2B@Vector(q)) for q in ring(r,y,n,t)] for r,y in prof]
    for i in range(len(L)-1):
        for j in range(n): b.faces.new((L[i][j],L[i][(j+1)%n],L[i+1][(j+1)%n],L[i+1][j]))
    p._raw(b,mat)
def beam(p,a,b,w,mat='dark',h=None):
    a,b=Vector(a),Vector(b); d=b-a; e=(G2B@d).to_track_quat('Z','Y').to_matrix().to_4x4(); e.translation=G2B@((a+b)/2)
    m=bmesh.new(); bmesh.ops.create_cube(m,size=1); bmesh.ops.scale(m,vec=(w,h or w,d.length),verts=m.verts[:]); bmesh.ops.transform(m,matrix=e,verts=m.verts[:]); p._raw(m,mat)
def at(r,y,a): return (r*math.sin(a),y,r*math.cos(a))
def turret(p,r,y,a,k=1.0):
    c=Vector(at(r,y,a)); f=Vector((math.sin(a),0,math.cos(a))); s=Vector((f.z,0,-f.x)); d=math.degrees(a)
    p.cyl(.62*k,.3*k,tuple(c),'dark',seg=14); p.box((1.0*k,.7*k,1.3*k),tuple(c+Vector((0,.5*k,0))),rot=(0,d,0),bevel=.12*k,taper=(.8,.8)); p.box((.6*k,.08*k,.05),tuple(c+f*.68*k+Vector((0,.62*k,0))),'glow',rot=(0,d,0),bevel=0)
    for q in S: beam(p,c+s*.25*k*q+f*.5*k+Vector((0,.5*k,0)),c+s*.25*k*q+f*2.0*k+Vector((0,.55*k,0)),.13*k); beam(p,c+s*.25*k*q+f*1.7*k+Vector((0,.54*k,0)),c+s*.25*k*q+f*2.05*k+Vector((0,.55*k,0)),.2*k,'plate')
def fin(p,a,pts,w,mat='plate'):    # ребро: точки (радиус, высота), толщина w
    f=Vector((math.sin(a),0,math.cos(a))); s=Vector((f.z,0,-f.x))*w/2
    p.loft([[f*r+Vector((0,y,0))+s for r,y in pts],[f*r+Vector((0,y,0))-s for r,y in pts]],mat,.05)
def base(p,n,r):                   # подножие: стена с воротами, гнёзда, ступени
    lathe(p,[(r+.5,-.2),(r+.35,.5),(r,.7),(r-.25,2.2),(r-.6,2.5)],n); lathe(p,[(r-.7,2.4),(r-1.6,3.3),(r-2.6,3.6)],n,'dark')
    for i in range(n):
        a=T*i/n; fin(p,a+math.pi/n,[(r-.3,0),(r+.75,0),(r+.55,1.5),(r+.05,2.75),(r-.6,2.75)],.42)
        if i%2==0: q=at(r-.02,1.35,a); p.box((1.5,.12,.08),q,'glow',rot=(-7,math.degrees(a),0),bevel=0)
        else: p.box((1.5,.9,.16),at(r+.02,1.2,a),'dark',rot=(-7,math.degrees(a),0),bevel=.04)
    p.box((1.9,2.0,.5),(0,1.0,-(r+.1)),'dark',bevel=.08); p.box((1.3,1.7,.1),(0,.9,-(r+.37)),'plate',bevel=.03); p.box((1.3,.08,.05),(0,1.85,-(r+.4)),'glow',bevel=0)
def console(p,z,y,w=1.7):
    p.box((w,.1,.55),(0,y,z),'plate',rot=(18,0,0),bevel=.04); p.box((w*.9,.02,.4),(0,y+.06,z+.01),'glow',rot=(18,0,0),bevel=0); p.box((.5,y*.0+.5,.3),(0,y-.35,z-.05),'dark',bevel=.05)
t=Part('Tower'); c=Part('Console'); F=0
if WHO=='A':      # диспетчерская вышка: стекло от пола до потолка, наклон наружу
    F=13.2; base(t,8,6.2)
    lathe(t,[(3.2,3.2),(2.3,5.2),(1.95,8.4),(2.5,11.2),(3.0,11.6)],8); 
    for i in range(4):
        a=T*i/4+T/8; fin(t,a,[(1.6,3.4),(4.4,3.4),(2.95,6.2),(2.7,10.2),(3.9,11.9),(1.6,11.9)],.34); beam(t,at(3.05,5.9,a),at(2.86,10.0,a),.1,'glow')
        turret(t,4.55,7.75,T*i/4,.95); beam(t,at(1.8,7.4,T*i/4),at(4.9,7.55,T*i/4),.7,'dark',.3)
    for y in (5.0,5.5,9.4,9.9): lathe(t,[(2.42 if y<8 else 2.3,y),(2.42 if y<8 else 2.35,y+.18)],8,'dark',bevel=.02)
    lathe(t,[(2.8,11.5),(4.6,12.75),(4.75,13.0),(4.7,13.15),(2.6,13.2)],16); shell(t,[(4.72,12.86),(4.79,12.96)],16,'glow')
    shell(t,[(4.7,13.15),(5.75,16.35)],16,'glass'); [beam(t,at(4.7,13.1,T*(i+.5)/8),at(5.75,16.4,T*(i+.5)/8),.075) for i in range(8)]; lathe(t,[(4.78,13.12),(4.8,13.3),(4.62,13.3),(4.6,13.12)],16,'plate',bevel=.015)
    lathe(t,[(5.95,16.35),(6.0,16.5),(4.6,16.95),(1.6,17.2)],16); shell(t,[(5.99,16.38),(6.02,16.47)],16,'glow'); lathe(t,[(1.5,17.1),(1.3,17.9),(.6,18.1)],8,'dark'); beam(t,(0,18,0),(0,21.5,0),.09); beam(t,(0,18,0),(0,19.6,0),.22,'plate'); t.box((1.6,.5,.12),(0,18.7,-.7),'plate',bevel=.03); t.box((.14,.14,.14),(0,21.5,0),'glow',bevel=0)
    for i in range(4): beam(t,at(4.2,16.9,T*i/4+.4),at(4.4,18.6,T*i/4+.4),.05)
    console(c,-3.0,F+.72,1.6)
if WHO=='B':      # открытая палуба: крыши нет, её держит поле между четырьмя клыками
    F=12.0; base(t,6,6.4)
    lathe(t,[(4.4,3.2),(4.1,5.6),(3.3,6.0),(3.0,8.6),(3.5,9.4)],6); lathe(t,[(4.25,5.0),(4.25,5.35)],6,'glow',bevel=0)
    for i in range(6):
        a=T*i/6; t.box((1.7,1.7,.2),at(3.62,4.5,a),'dark',rot=(-4,math.degrees(a),0),bevel=.05); [t.box((1.4,.1,.12),at(3.72,4.0+k*.32,a),'plate',rot=(0,math.degrees(a),0),bevel=0) for k in range(4)]
        turret(t,5.0,9.0,a,.85) if i%2 else None
    for i in (1,3,5): beam(t,at(2.6,8.4,T*i/6),at(5.4,8.85,T*i/6),.8,'dark',.35)
    lathe(t,[(3.3,9.3),(5.3,11.1),(5.9,11.5),(5.9,11.95),(5.5,12.0)],12); shell(t,[(5.62,11.3),(5.92,11.52)],12,'glow'); lathe(t,[(5.95,11.9),(6.05,12.28),(5.85,12.3),(5.7,11.95)],12,'plate',bevel=.02); lathe(t,[(5.5,12.0),(5.4,12.03)],12,'dark',bevel=0)
    for i in range(3):
        a=T*i/3+T/6; fin(t,a,[(3.0,6.2),(5.6,8.2),(7.1,11.2),(7.0,14.6),(5.6,17.6),(5.35,17.4),(6.35,14.4),(6.3,11.6),(4.9,9.4),(3.0,8.4)],.36); beam(t,at(7.06,11.4,a),at(6.9,14.6,a),.12,'glow'); beam(t,at(5.75,17.0,a),at(5.2,17.75,a),.3,'glow')
    shell(t,[(5.85,12.3),(5.8,14.2),(5.0,16.2),(3.2,17.6),(.3,18.1)],24,'glass')
    lathe(t,[(1.3,12.0),(1.2,12.5)],12,'dark'); console(c,-2.9,F+.72,1.8)
if WHO=='C':      # «Око»: глухой бронешар, внутри стены-экраны
    F=11.6; base(t,6,5.8)
    for i in range(3):
        a=T*i/3+T/6; fin(t,a,[(4.4,2.6),(5.8,2.6),(5.0,6.5),(3.6,9.8),(2.4,10.4),(2.2,9.6),(3.6,6.2)],.8); beam(t,at(5.75,3.2,a),at(5.0,6.6,a),.16,'glow'); beam(t,at(3.9,3.4,a),at(1.0,7.6,a),.22)
        turret(t,4.3,7.2,a+T/6,.9); beam(t,at(1.2,7.0,a+T/6),at(4.6,7.0,a+T/6),.7,'dark',.3)
    lathe(t,[(1.9,3.3),(1.5,5.5),(1.5,8.6),(2.4,9.6)],12,'dark'); [lathe(t,[(1.75,y),(1.75,y+.2)],12,'plate',bevel=.03) for y in (4.6,5.6,6.6,7.6)]
    R=4.6; cy=13.2; prof=lambda a,b,n:[(R*math.cos(a+(b-a)*k/n),cy+R*math.sin(a+(b-a)*k/n)) for k in range(n+1)]
    lathe(t,prof(-1.35,-.2,6),20,bevel=.02); lathe(t,[(R*.97*math.cos(q),cy+R*.97*math.sin(q)) for q in (-.2,-.05,.12,.28)],20,'dark',bevel=0); lathe(t,prof(.28,1.45,6),20,bevel=.02)
    shell(t,[(R*.99*math.cos(q),cy+R*.99*math.sin(q)) for q in (-.02,.1)],20,'glow')
    for i in range(10): a=T*i/10; q=.72; t.box((1.0,.1,.9),at((R+.05)*math.cos(q),cy+(R+.05)*math.sin(q),a),'dark' if i%2 else 'plate',rot=(90-math.degrees(math.pi/2-q)*1.0-0,math.degrees(a),0) if 0 else (math.degrees(q)*-0+48,math.degrees(a),0),bevel=.03)
    lathe(t,[(R+.5,cy-.85),(R+.7,cy-.7),(R+.7,cy-.45),(R+.1,cy-.35)],20,'plate',bevel=.03); lathe(t,[(1.5,cy+4.3),(1.2,cy+5.0),(.5,cy+5.2)],10,'dark'); beam(t,(0,cy+5,0),(0,cy+7.4,0),.12)
    beam(t,(-1.6,cy+5.6,0),(1.6,cy+5.6,0),.1); t.box((.16,.16,.16),(0,cy+7.4,0),'glow',bevel=0); console(c,-2.4,F+.62,1.4)
if WHO=='D':      # капсула на кольце: стеклянная кабина выезжает за башню и едет туда, куда смотришь
    F=11.4; base(t,8,6.0)
    lathe(t,[(4.0,3.2),(3.5,4.2),(3.3,8.2),(3.7,8.8)],8); lathe(t,[(3.6,6.0),(3.6,6.4)],8,'glow',bevel=0)
    for i in range(8):
        a=T*i/8; t.box((1.5,2.0,.16),at(3.32,7.3-.0,a),'dark' if i%2 else 'plate',rot=(-3,math.degrees(a),0),bevel=.05); fin(t,a+T/16,[(3.0,3.2),(4.5,3.2),(3.9,5.4),(3.85,8.9),(3.0,8.9)],.3)
    lathe(t,[(3.6,8.7),(4.7,9.6),(4.9,9.9),(4.9,10.5),(4.4,10.7)],24); lathe(t,[(4.96,9.95),(5.05,10.0),(5.05,10.35),(4.96,10.4)],24,'dark',bevel=0); shell(t,[(5.07,10.12),(5.07,10.22)],24,'glow')
    lathe(t,[(4.1,10.6),(3.6,12.6),(2.6,13.8),(1.2,14.4)],8); [turret(t,2.7,13.55,T*i/4+T/8,.8) for i in range(4)]; lathe(t,[(1.1,14.3),(.9,15.6),(.4,15.8)],8,'dark'); beam(t,(0,15.6,0),(0,19,0),.12); t.box((2.2,.7,.14),(0,16.6,0),'plate',rot=(-12,0,0),bevel=.04); t.box((.14,.14,.14),(0,19,0),'glow',bevel=0)
    z=-7.6
    for s in S: beam(c,(s*1.2,10.2,-4.6),(s*1.0,10.6,z+1.4),.4,'plate',.55); beam(c,(s*1.2,9.6,-4.7),(s*1.0,10.4,z+1.6),.16)
    c.loft([oct(z+1.9,12.1,1.35,1.35,.5),oct(z+1.5,12.1,1.5,1.5,.5)],'plate'); c.loft([oct(z+2.3,12.0,1.0,1.1,.5),oct(z+1.9,12.0,1.2,1.25,.5)],'dark')
    rr=[oct(z+1.5,12.1,1.46,1.46,.5),oct(z-.3,12.05,1.42,1.42,.5),oct(z-1.5,11.95,1.0,1.05,.5),oct(z-2.0,11.9,.45,.5,.5)]
    b=bmesh.new(); L=[[b.verts.new(G2B@Vector(q)) for q in r] for r in rr]
    for i in range(3):
        for j in range(8): b.faces.new((L[i][j],L[i][(j+1)%8],L[i+1][(j+1)%8],L[i+1][j]))
    b.faces.new(L[3]); c._raw(b,'glass')
    for j in (0,1,3,6): [beam(c,rr[i][j],rr[i+1][j],.05) for i in range(2)]
    for r in rr[1:2]: [beam(c,r[j],r[(j+1)%8],.05) for j in range(8)]
    c.box((1.0,.06,.35),(0,11.15,z-.75),'plate',rot=(20,0,0),bevel=.03); c.box((.86,.02,.24),(0,11.19,z-.75),'glow',rot=(20,0,0),bevel=0); c.box((.7,.9,.2),(0,11.7,z+1.2),'dark',bevel=.08); c.box((.7,.18,.7),(0,11.2,z+.85),'dark',bevel=.08)
    [c.cyl(.06,.5,(s*1.3,10.55,z-.4),'glow',(90,0,0),8,bevel=0) for s in S]

RS={'A':(2.35,6.6,9.2),'B':(3.35,6.6,8.2),'C':(1.62,3.8,8.4),'D':(3.52,4.6,5.9)}[WHO]
random.seed(3)
for i in range(16):
    a=T*i/16+T/32
    for y in [RS[1]+(RS[2]-RS[1])*k/4 for k in range(5)]:
        q=random.random()
        if q<.32: t.box((.34,.09,.08),at(RS[0],y,a),'glow',rot=(0,math.degrees(a),0),bevel=0)
        elif q<.6: t.box((.5,.34,.1),at(RS[0]-.03,y,a),'dark' if q<.45 else 'plate',rot=(0,math.degrees(a),0),bevel=.02)
for i in range(8):
    a=T*i/8+T/16; beam(t,at(5.0,2.4,a),at(5.1,4.2,a),.06); t.box((.12,.12,.12),at(5.1,4.25,a),'glow',bevel=0); beam(t,at(3.4,3.2,a+.2),at(5.6,2.5,a+.2),.14)
t.done(); c.done(); export(OUTP)
