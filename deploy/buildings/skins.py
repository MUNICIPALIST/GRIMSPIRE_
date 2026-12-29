# Второй слой зданий: рёбра стен, цоколь, водостоки, вентиляция, таблички, техника на крыше.
# Запуск: blender -b -P deploy/buildings/skins.py -- <папка проекта>
# Выход: assets/models/rooms/skin_<имя>.glb. Сами здания и их столкновения не меняются:
# по кускам стен сервер и игрок сверяют разрушения.
# Со стены детали выступают не дальше 0.35 м: дальше их не достанет дыра от взрыва (BuildingRuin.SKIN_REACH).
import sys,os
_here=os.path.dirname(os.path.abspath(sys.argv[sys.argv.index('-P')+1]))
_src=open(os.path.join(_here,'rooms.py'),encoding='utf-8').read(); _cut=_src.index('# ============ 1.'); exec(_src[:_cut])
TEXT={'hangar':'HANGAR 07','barracks':'BARRACKS','lab':'LAB 03','power':'POWER 01','warehouse':'DEPOT 12','command':'COMMAND','post':'POST','terminal':'TERMINAL A','factory':'ASSEMBLY 02','research':'RESEARCH'}
TH=.15 # половина толщины стены
_shell=B.shell; _sign=B.sign
def shell(s,w,d,h,front=(),back=(),left=(),right=(),out='clad',inn='panel',y0=0.,top=True,floor='floorc',parapet=.8):
    s.__dict__.setdefault('floors',[]).append((w,d,h,front,back,left,right,out,y0,top,parapet)); return _shell(s,w,d,h,front,back,left,right,out,inn,y0,top,floor,parapet)
def sign(s,x,y,z,w,h,yaw,m='t_accent'):
    s.__dict__.setdefault('signs',[]).append((x,y,z,w,h)); return _sign(s,x,y,z,w,h,yaw,m)
def letters(k,m,txt,h,place):
    c=D.curves.new('t','FONT'); c.body=txt; c.size=h*1.4; c.align_x='CENTER'; c.align_y='CENTER'; c.extrude=.012; c.resolution_u=2; c.space_character=1.12
    o=D.objects.new('t',c); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.update()
    me=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); b=bmesh.new(); b.from_mesh(me)
    bmesh.ops.triangulate(b,faces=b.faces); b.transform(place); k.put(b,m); D.objects.remove(o); D.curves.remove(c); D.meshes.remove(me)
class Wall:
    # Стена вдоль оси ax. a — место вдоль стены, y — высота, o — насколько выступает.
    def __init__(s,b,k,ax,q,side,a0,a1,y0,y1,holes): s.b,s.k,s.ax,s.q,s.side,s.a0,s.a1,s.y0,s.y1=b,k,ax,q,side,a0,a1,y0,y1; s.holes=[(h[0]-.2,h[1]+.2,h[2]-.1,h[3]+(.45 if h[4] in 'dg' else .2)) for h in holes]; s.src=holes
    def box(s,m,a,y,o,L,H,Dp,bev=.015):
        c=s.q+s.side*(TH+o+Dp/2)
        if s.ax=='x': s.k.box(m,a,-c,y,L,Dp,H,bev)
        else: s.k.box(m,c,-a,y,Dp,L,H,bev)
    def pt(s,a,y,o): c=s.q+s.side*(TH+o); return (a,-c,y) if s.ax=='x' else (c,-a,y)
    def tube(s,m,P,r,seg=6): s.k.tube(m,[s.pt(*p) for p in P],r,seg)
    def disc(s,m,a,y,o,r,h,seg=14): s.k.cyl(m,*s.pt(a,y,o+h/2),r,h,seg,None,(PI/2,0,0) if s.ax=='x' else (0,PI/2,0))
    def free(s,a,L,lo,hi,pad=.0): return s.a0+.35<=a-L/2 and a+L/2<=s.a1-.35 and lo>=s.y0 and hi<=s.y1-.3 and not any(a+L/2+pad>h[0] and a-L/2-pad<h[1] and hi+pad>h[2] and lo-pad<h[3] for h in s.holes)
    def take(s,a,L,lo,hi): s.holes.append((a-L/2-.1,a+L/2+.1,lo-.1,hi+.1))
    def spans(s,a,L,lo,hi):
        cut=sorted((h[2],h[3]) for h in s.holes if a+L/2>h[0] and a-L/2<h[1]); y=lo; R0=[]
        for c0,c1 in cut:
            if c0-y>.5: R0.append((y,c0))
            y=max(y,c1)
        if hi-y>.5: R0.append((y,hi))
        return R0
def dress(s):
    k=K('Skin'); told=set(); r=random.Random(len(s.name)*7+int(s.w)); written=0; small=s.name=='post'
    for w,d,h,front,back,left,right,out,y0,top,par in s.floors:
        X,Z=w/2,d/2; W=[Wall(s,k,'x',Z,1,-X,X,y0,y0+h,list(front)),Wall(s,k,'x',-Z,-1,-X,X,y0,y0+h,list(back)),Wall(s,k,'z',-X,-1,-Z,Z,y0,y0+h,list(left)),Wall(s,k,'z',X,1,-Z,Z,y0,y0+h,list(right))]
        for x,y,z,sw,sh in s.__dict__.get('signs',[]):
            if y0<y<y0+h: W[0].holes.append((x-sw/2-.15,x+sw/2+.15,y-sh/2-.1,y+sh/2+.1))
        # перекрытия внешних пристроек (навес терминала) тоже занимают стену
        if s.name=='terminal': W[0].holes.append((-7,7,5.4,8.4))
        for i,q in enumerate(W):
            L=q.a1-q.a0
            # Табличка с названием
            t=TEXT[s.name]; H=.95 if not small else .34; TW=len(t)*H*1.02+.5
            if i in(0,2,3) and i not in told and L>TW+1:
                spots=[(a,y) for y in([y0+h-1.5-.4*n for n in range(int(h/.4)-5)] if not small else [y0+h-.62]) for a in sorted([q.a0+.8+TW/2+.4*n for n in range(int((L-TW-1.6)/.4)+1)],key=lambda a:abs(a-(q.a0+TW/2+1.4)))]
                for a,y in spots:
                    if q.free(a,TW,y-H*.72,y+H*.72):
                        q.box('t_metal',a,y,.13,TW,H*1.44,.05,.02); q.box('t_accent',a,y-H*.66,.18,TW-.1,.05,.015,0)
                        F=Matrix(((1,0,0),(0,0,-1),(0,1,0))).to_4x4(); Y=Matrix.Rotation({('x',1):0,('x',-1):PI,('z',1):PI/2,('z',-1):-PI/2}[(q.ax,q.side)],4,'Z')
                        letters(k,'t_paint',t,H*.78,Matrix.Translation(q.pt(a,y+.02,.19))@Y@F); q.take(a,TW,y-H*.72,y+H*.72); written+=1; told.add(i); break
            # Цоколь: прерывается у дверей
            if y0==0:
                a=q.a0+.3
                for g in sorted([g for g in q.src if g[2]<.5])+[(q.a1-.3,q.a1,0,0,'')]:
                    e=g[0]-(.12 if g[4] else 0)
                    if e-a>.3: q.box('concrete2',(a+e)/2,.24,0,e-a,.48,.11,.03)
                    a=g[1]+.12
            # Водостоки у углов
            for a in(([q.a0+.72,q.a1-.72] if i<2 else [q.a0+.72]) if not small else []):
                if len(q.spans(a,.25,y0,y0+h-.35))==1 and q.free(a,.25,y0,y0+h-.35):
                    q.tube('t_steel',[(a,y0+h-.32,.03),(a,y0+h-.5,.17),(a,y0+.6,.17)]+([(a,.35,.17),(a,.16,.3)] if y0==0 else [(a,y0,.17)]),.075,8)
                    for n in range(max(int(h/2),1)): q.box('t_metal',a,y0+.9+n*2,.0,.26,.07,.26,.008)
                    q.take(a,.3,y0,y0+h-.35)
            # Рёбра
            n=max(round(L/3.6),1)
            for j in range(1,n):
                a=q.a0+j*L/n
                for lo,hi in q.spans(a,.3,y0+(.48 if y0==0 else .05),y0+h-.3):
                    q.box('trim2',a,(lo+hi)/2,0,.26,hi-lo,.13,.03)
                    if hi-lo>1.6: q.box('t_metal',a,lo+.12,.0,.4,.22,.17,.02); q.box('t_metal',a,hi-.1,.0,.4,.18,.17,.02)
            # Козырьки и отливы у окон
            for g in q.src:
                m=(g[0]+g[1])/2; b0=g[1]-g[0]
                if g[4]=='w' : q.box('trim2',m,g[3]+.17,0,b0+.4,.07,.34,.015); q.box('trim2',m,g[2]-.08,0,b0+.3,.06,.2,.012)
                elif g[4] in 'dg' and i: q.box('trim2',m,g[3]+.38,0,b0+.5,.1,.35,.02)
            # Кабель под крышей
            y=y0+h-.62
            for g in range(n):
                a,e=q.a0+g*L/n+.2,q.a0+(g+1)*L/n-.2
                if q.free((a+e)/2,e-a,y-.06,y+.06): q.tube('t_metal',[(a,y,.06),(e,y,.06)],.035,6)
            # Навесное: решётки, кондиционеры, щитки
            for j in range(n):
                a=q.a0+(j+.5)*L/n
                if small and j: break
                kind=r.choice(['vent','ac','box','vent','ac','none','twin']); y=y0+r.choice([h*.72,h*.6,min(2.6,h*.5)])
                if kind=='vent' and q.free(a,1.5,y-.55,y+.55):
                    q.box('t_metal',a,y,0,1.35,.95,.1,.02); [q.box('trim2',a,y-.34+z*.17,.1,1.15,.09,.04,.01) for z in range(5)]
                elif kind=='twin' and q.free(a,2.2,y-.5,y+.5):
                    for z in(-.55,.55): q.disc('t_metal',a+z,y,0,.46,.14,18); q.disc('trim',a+z,y,.14,.38,.012,18); [q.box('t_metal',a+z,y+v*.18,.15,.7,.04,.02,0) for v in(-1,0,1)]
                elif kind=='ac' and q.free(a,1.5,y-.7,y+.7):
                    q.box('t_paint',a,y,.03,1.05,.8,.3,.03); q.disc('trim',a-.16,y,.33,.3,.012,16); q.disc('t_metal',a-.16,y,.335,.09,.02,8); [q.box('trim',a+.36,y-.2+z*.1,.33,.2,.04,.01,0) for z in range(5)]
                    [q.box('t_metal',a+z,y-.45,0,.06,.08,.34,.01) for z in(-.35,.35)]
                    if q.free(a+.45,.2,y0+.5,y-.45): q.tube('t_metal',[(a+.4,y-.4,.05),(a+.4,y0+.6,.05)],.03,6)
                elif kind=='box' and y0==0 and q.free(a,1.0,.9,2.1):
                    q.box('t_paint',a,1.5,0,.75,1.05,.24,.03); q.box('t_metal',a,1.5,.24,.62,.92,.02,.01); q.box('t_accent',a,1.72,.26,.2,.16,.01,0); q.box('t_steel',a+.22,1.4,.26,.04,.18,.03,.006)
                    if q.free(a,.5,2.1,y0+h-.7): q.tube('t_metal',[(a-.15,2.0,.07),(a-.15,y0+h-.62,.07)],.04,6); q.tube('t_metal',[(a+.08,2.0,.07),(a+.08,y0+h-.62,.07)],.03,6)
        if top and not small: roof_kit(s,k,r,w,d,y0+h+.33)
    # Лестница на крышу: сзади, где нашлось место
    H=max(f[2]+f[8] for f in s.floors)
    if not small:
        w,d=s.floors[0][:2]; bad=[g for f in s.floors for g in f[4]]
        for a in[w/2-1.7-.4*n for n in range(int(w/.4)-8)]:
            if not any(a+.7>g[0] and a-.7<g[1] for g in bad):
                q=Wall(s,k,'x',-d/2,-1,-w/2,w/2,0,H,[])
                for z in(-.26,.26): q.tube('t_accent',[(a+z,.5,.26),(a+z,H+1.1,.26)],.035,6)
                for n in range(int(H/.34)): q.tube('t_accent',[(a-.26,.6+n*.34,.26),(a+.26,.6+n*.34,.26)],.02,5)
                for n in range(int(H/2.2)+1): q.box('t_metal',a,.9+n*2.2,0,.62,.06,.27,.008)
                break
    tris=sum(len(f.verts)-2 for f in k.bm.faces); k.done(.7); print('SKIN',s.name,tris,'треугольников, таблички',written)
def roof_kit(s,k,r,w,d,y):
    # Где на крыше уже что-то стоит
    busy=[(v.co.x,-v.co.y) for v in s.p['Shell'].bm.verts if v.co.z>y+.12 and abs(v.co.x)<w/2-.4 and abs(v.co.y)<d/2-.4]
    def clear(x,z,a,b):
        if abs(x)+a/2>w/2-1.0 or abs(z)+b/2>d/2-1.0: return False
        return not any(x-a/2-.5<p<x+a/2+.5 and z-b/2-.5<q<z+b/2+.5 for p,q in busy)
    def take(x,z,a,b):
        n=int(a/.4)+2; m=int(b/.4)+2; busy.extend((x-a/2+a*i/(n-1),z-b/2+b*j/(m-1)) for i in range(n) for j in range(m))
    bx=lambda m,x,yy,z,a,h,b,bev=.02:k.box(m,x,-z,yy,a,b,h,bev)
    cy=lambda m,x,yy,z,rad,h,seg=18:k.cyl(m,x,-z,yy,rad,h,seg)
    def seek(a,b,tries=60):
        for _ in range(tries):
            x,z=r.uniform(-w/2,w/2),r.uniform(-d/2,d/2)
            if clear(x,z,a,b): take(x,z,a,b); return x,z
    def cooler(x,z,L=3.2):
        # Большой охладитель с двумя вентиляторами
        for a in(-L/2+.3,L/2-.3): bx('t_metal',x+a,y+.12,z,.16,.24,1.8)
        bx('t_paint',x,y+.95,z,L,1.4,1.7,.04); bx('t_metal',x,y+1.68,z,L+.1,.1,1.8,.02); bx('t_accent',x,y+.36,z,L+.02,.08,1.72,0)
        for a in(-L/4,L/4): cy('trim',x+a,y+1.76,z,.62,.1); cy('t_metal',x+a,y+1.83,z,.14,.06,10); [k.box('t_steel',x+a,-z,y+1.8,1.1,.1,.02,0,(0,0,q)) for q in(0,PI/3,2*PI/3)]
        for i in range(7): bx('trim',x,y+.52+i*.15,z+.86,L-.3,.06,.03,0); bx('trim',x,y+.52+i*.15,z-.86,L-.3,.06,.03,0)
        k.tube('t_steel',[(x+L/2,-z,y+.6),(x+L/2+.4,-z,y+.6),(x+L/2+.4,-z,y+.05)],.08,8)
    def sky(x,z,a=2.2,b=3.4):
        # Световой фонарь: тёплый свет из зала
        bx('t_metal',x,y+.16,z,a+.24,.34,b+.24,.03); bx('skyl',x,y+.35,z,a,.06,b,0)
        for i in(-1,0,1): bx('t_metal',x,y+.4,z+i*b/3.1,a+.1,.07,.09,.01)
        bx('t_metal',x,y+.4,z,.09,.07,b+.1,.01)
    big=w*d>380
    for f,a,b,n in((cooler,4.3,2.4,3 if big else 1),(sky,2.7,3.9,4 if big else 2)):
        for i in range(n):
            p=seek(a,b)
            if p: f(*p)
    # Дорожка из решётки и трубы вдоль края
    for z in(d/2-1.55,-d/2+1.55):
        run=[]; x=-w/2+1.2
        while x<w/2-1.2:
            if not any(abs(p-x-.5)<.62 and abs(q-z)<.55 for p,q in busy): bx('tread',x+.5,y+.05,z,.98,.05,.85,0)
            x+=1.0
    zz=d/2-.75
    for i,o in enumerate((0,.2,.4)): k.tube(('t_steel','t_rust','t_metal')[i],[(-w/2+.8,-(zz-o+.2),y+.12),(w/2-.8,-(zz-o+.2),y+.12)],.055,6)
    for i in range(int(w/3)): bx('t_metal',-w/2+1.2+i*3,y+.06,zz,.14,.12,.7,.01)
    # Антенны и грибки вентиляции
    for i in range(5 if big else 3):
        p=seek(.7,.7)
        if p: x,z=p; cy('t_steel',x,y+.3,z,.14,.6,10); cy('t_metal',x,y+.66,z,.26,.14,12)
    p=seek(1.2,1.2)
    if p: x,z=p; k.tube('t_metal',[(x,-z,y),(x,-z,y+3.4)],.05,6); [k.tube('t_steel',[(x-.5,-z,y+q),(x+.5,-z,y+q)],.02,5) for q in(2.2,2.6,3.0,3.3)]
def done(s):
    dress(s); os.makedirs(f'{G}/assets/models/rooms',exist_ok=True)
    for o in list(D.objects):
        if o.name.split('.')[0]!='Skin': D.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=f'{G}/assets/models/rooms/skin_{s.name}.glb',export_format='GLB',export_yup=True,export_apply=False,export_animations=False,export_image_format='NONE',export_tangents=False)
    for o in list(D.objects): D.objects.remove(o)
B.shell,B.sign,B.done=shell,sign,done
# В rooms.py в конце лепится ещё и тайник: он нам не нужен
exec(_src[_cut:_src.index('# ============ Тайник')])
_two=open(os.path.join(_here,'rooms2.py'),encoding='utf-8').read(); exec(_two[_two.index('def upper('):].replace('ONLY','[]') if 0 else 'ONLY=[]\n'+_two[_two.index('def upper('):])
