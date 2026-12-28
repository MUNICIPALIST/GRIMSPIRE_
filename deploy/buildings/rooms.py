# Здания с помещениями. Координаты как в Godot: x вправо, y вверх, z на зрителя (вход, лицом к базе).
# Выход: assets/models/rooms/<имя>.glb (вид) и scenes/buildings/<имя>.tscn (столкновения, свет).
import sys,os
G=sys.argv[-1]; src=open(os.path.join(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index('-P')+1])),'..','landmarks','stylekit.py'),encoding='utf-8').read(); exec(src[:src.index('# ================= ГОРОД')])
class B:
    def __init__(s,name,title,w,d,h):
        s.name,s.title,s.w,s.d,s.h=name,title,w,d,h; s.p={k:K(k) for k in('Shell','Props')}; s.cur='Shell'; s.cols=[]; s.lamps=[]; s.cache=None
    def on(s,n): s.cur=n; return s
    def solid(s,x,y,z,sx,sy,sz,yaw=0,tilt=0): s.cols.append((x,y,z,sx,sy,sz,yaw,tilt)); return s
    def b(s,m,x,y,z,sx,sy,sz,bev=.02,yaw=0,sol=False,tilt=0,roll=0):
        s.p[s.cur].box(m,x,-z,y,sx,sz,sy,bev,(tilt,roll,yaw))
        if sol: s.solid(x,y,z,sx,sy,sz,yaw,tilt)
        return s
    def c(s,m,x,y,z,r,h,ax='y',seg=16,r2=None,sol=False):
        s.p[s.cur].cyl(m,x,-z,y,r,h,seg,r2,{'y':(0,0,0),'x':(0,PI/2,0),'z':(PI/2,0,0)}[ax])
        if sol: s.solid(x,y,z,*{'y':(r*1.8,h,r*1.8),'x':(h,r*1.8,r*1.8),'z':(r*1.8,r*1.8,h)}[ax])
        return s
    def t(s,m,P,r,seg=8): s.p[s.cur].tube(m,[(x,-z,y) for x,y,z in P],r,seg); return s
    def lamp(s,x,y,z,color=(1,.9,.75),e=2.4,r=10): s.lamps.append((x,y,z,color,e,r)); return s
    # стена вдоль оси ax; q — постоянная координата; holes: (от, до, низ, верх, вид) вид: d дверь, w окно, g ворота
    def wall(s,ax,q,a0,a1,y0,y1,holes=(),out='clad',inn='panel',side=0,th=.3):
        def piece(a,e,lo,hi):
            if e-a<.02 or hi-lo<.02: return
            m=(a+e)/2; y=(lo+hi)/2; L=e-a; H=hi-lo
            for k,mt in((-1,out if side<0 else inn),(1,out if side>0 else inn)):
                o=q+k*th/4
                if ax=='x': s.b(mt,m,y,o,L,H,th/2,0)
                else: s.b(mt,o,y,m,th/2,H,L,0)
            s.solid(*((m,y,q,L,H,th) if ax=='x' else (q,y,m,th,H,L)))
        a=a0
        for h0,h1,lo,hi,kind in sorted(holes):
            piece(a,h0,y0,y1); piece(h0,h1,hi,y1); piece(h0,h1,y0,lo); a=h1
            f={'d':'t_accent','w':'t_metal','g':'t_accent','o':'t_metal'}[kind]; T=th+.14; w=.14 if kind!='g' else .3; my=(lo+hi)/2; mm=(h0+h1)/2
            def fr(m,A,Y,L,H,extra=0): s.b(m,A,Y,q,L,H,T+extra,.02) if ax=='x' else s.b(m,q,Y,A,T+extra,H,L,.02)
            fr('t_metal',h0+w/2-.04,my,w,hi-lo); fr('t_metal',h1-w/2+.04,my,w,hi-lo); fr(f,mm,hi-w/2+.04,h1-h0+.1,w,.06)
            if lo>y0+.05: fr('t_metal',mm,lo,h1-h0+.1,.1,.1)
            if kind=='w':
                for i in range(1,max(int((h1-h0)/1.3),1)): fr('t_metal',h0+i*(h1-h0)/max(int((h1-h0)/1.3),1),my,.06,hi-lo,-.3)
            if kind in 'dg' and side: s.b('lampw',*((mm,hi+.22,q+side*(th/2+.06)) if ax=='x' else (q+side*(th/2+.06),hi+.22,mm)),*((min(h1-h0,2)*.7,.1,.1) if ax=='x' else (.1,.1,min(h1-h0,2)*.7)),.02)
        piece(a,a1,y0,y1); return s
    def shell(s,w,d,h,front=(),back=(),left=(),right=(),out='clad',inn='panel',y0=0.,top=True,floor='floorc',parapet=.8):
        X,Z=w/2,d/2; s.on('Shell')
        s.wall('x',Z,-X,X,y0,y0+h,front,out,inn,1); s.wall('x',-Z,-X,X,y0,y0+h,back,out,inn,-1); s.wall('z',-X,-Z,Z,y0,y0+h,left,out,inn,-1); s.wall('z',X,-Z,Z,y0,y0+h,right,out,inn,1)
        if y0==0: s.b(floor,0,.0,0,w,.04,d,0); s.b('concrete2',0,.25,Z+.18,w+.7,.5,.08,.02) if not front else None
        for a in(-X,X):
            for b in(-Z,Z): s.b('trim2',a,y0+h/2,b,.6,h,.6,.05)
        for b in(-Z,Z): s.b('trim2',0,y0+h-.15,b+.02,w+.5,.3,.5,.04)
        for a in(-X,X): s.b('trim2',a+.02,y0+h-.15,0,.5,.3,d+.5,.04)
        if top: s.roof(0,0,w,d,y0+h,parapet)
        return s
    def roof(s,x,z,w,d,y,parapet=.8):
        s.on('Shell'); s.b('ceil',x,y+.04,z,w-.3,.08,d-.3,0); s.b('concrete2',x,y+.2,z,w+.3,.26,d+.3,.03); s.solid(x,y+.17,z,w+.3,.33,d+.3)
        if parapet:
            for sx,sz,px,pz in((w+.3,.25,0,d/2),(w+.3,.25,0,-d/2),(.25,d+.3,w/2,0),(.25,d+.3,-w/2,0)): s.b('trim2',x+px,y+.33+parapet/2,z+pz,sx,parapet,sz,.03); s.solid(x+px,y+.33+parapet/2,z+pz,sx,parapet,sz)
        return s
    def junk(s,x,z,y,w,d,n,seed=1):
        R.seed(seed); s.on('Shell')
        for i in range(n):
            a,b=x+R.uniform(-.4,.4)*w,z+R.uniform(-.38,.38)*d; q=R.uniform(1,1.9)
            if i%3==0: s.b('t_paint',a,y+q*.35,b,q,q*.7,q*.8,.05); s.c('t_metal',a,y+q*.72,b,q*.28,.08); s.c('t_steel',a,y+q*.77,b,q*.08,.06)
            elif i%3==1: s.c('t_steel',a,y+.6,b,.28,1.2,seg=14); s.c('t_metal',a,y+1.25,b,.42,.14,seg=14)
            else: s.t('t_steel',[(a,y,b),(a,y+.35,b),(a+1.4,y+.35,b),(a+1.4,y+.35,b+1.8),(a+1.4,y,b+1.9)],.09)
        return s
    def ramp(s,x,z,yaw,L,h,w,rail=True,m='tread'):
        # низ наката в (x,z), подъём в сторону yaw (0 — к -z)
        tl=math.atan2(h,L); H=math.hypot(L,h); dx,dz=-math.sin(yaw),-math.cos(yaw); cx,cz=x+dx*L/2,z+dz*L/2; s.b(m,cx,h/2-.09,cz,w,.18,H,.02,yaw,True,tl)
        n=int(H/.45); rx,rz=math.cos(yaw),-math.sin(yaw)
        for i in range(n): k=(i+.5)/n; s.b('t_metal',x+dx*L*k,h*k+.015,z+dz*L*k,w-.1,.03,.06,0,yaw)
        for q in(-1,1):
            s.b('t_metal',cx+rx*q*w/2,h/2,cz+rz*q*w/2,.1,.3,H,.02,yaw,False,tl)
            if rail: s.t('t_accent',[(x+dx*L*k+rx*q*w/2,h*k+1.0,z+dz*L*k+rz*q*w/2) for k in(0,.5,1)],.035); [s.c('t_metal',x+dx*L*k+rx*q*w/2,h*k+.5,z+dz*L*k+rz*q*w/2,.03,1.0,seg=6) for k in(0,.33,.66,1)]
        return s
    def deck(s,x,z,w,d,y,rails='',legs=()):
        s.b('tread',x,y-.08,z,w,.16,d,0,sol=True); s.b('t_metal',x,y-.22,z,w-.2,.14,.16,.01)
        for k in(-1,1): s.b('t_metal',x+k*(w/2-.08),y-.2,z,.16,.26,d,.02); s.b('t_metal',x,y-.2,z+k*(d/2-.08),w,.26,.16,.02)
        for a,b in legs: s.b('t_metal',a,y/2-.1,b,.22,y-.2,.22,.02,sol=True)
        for r in rails:
            P={'n':((x-w/2,z-d/2),(x+w/2,z-d/2)),'s':((x-w/2,z+d/2),(x+w/2,z+d/2)),'w':((x-w/2,z-d/2),(x-w/2,z+d/2)),'e':((x+w/2,z-d/2),(x+w/2,z+d/2))}[r]; s.rail(*P,y)
        return s
    def rail(s,a,b,y):
        L=math.hypot(b[0]-a[0],b[1]-a[1]); n=max(int(L/1.5),1)
        for h in(.5,1.0): s.t('t_accent' if h>.9 else 't_metal',[(a[0],y+h,a[1]),(b[0],y+h,b[1])],.035)
        for i in range(n+1): s.c('t_metal',a[0]+(b[0]-a[0])*i/n,y+.5,a[1]+(b[1]-a[1])*i/n,.03,1.0,seg=6)
        s.solid((a[0]+b[0])/2,y+.5,(a[1]+b[1])/2,max(abs(b[0]-a[0]),.08),1.0,max(abs(b[1]-a[1]),.08)); return s
    # ---------- предметы
    def P(s,x,z,yaw): 
        c,q=math.cos(yaw),math.sin(yaw); return lambda a,b:(x+a*c+b*q,z-a*q+b*c)
    def tube_lamp(s,x,y,z,L=2,yaw=0): s.b('t_metal',x,y-.04,z,L+.2,.1,.34,.02,yaw); s.b('lampw',x,y-.1,z,L,.05,.2,.01,yaw); return s
    def shelf(s,x,z,yaw,L=4,h=3.2,seed=1):
        s.on('Props'); r=random.Random(seed); P=s.P(x,z,yaw); s.solid(x,h/2,z,L,h,1.0,yaw)
        for a in(-L/2,0,L/2):
            for b in(-.45,.45): s.b('t_metal',*(lambda p:(p[0],h/2,p[1]))(P(a,b)),.09,h,.09,.01,yaw)
        for k in range(4):
            y=.25+k*(h-.35)/3; s.b('t_accent',*(lambda p:(p[0],y,p[1]))(P(0,-.47)),L,.12,.06,.01,yaw); s.b('t_accent',*(lambda p:(p[0],y,p[1]))(P(0,.47)),L,.12,.06,.01,yaw); s.b('wood',x,y+.05,z,L-.1,.04,.9,0,yaw)
            a=-L/2+.45
            while a<L/2-.4 and k<4:
                w=r.uniform(.45,.85); hh=r.uniform(.3,.75); p=P(a+w/2-.2,r.uniform(-.08,.08))
                if r.random()<.85 and y+hh<h+.5: s.b(r.choice(['t_paint','wood','t_green','t_metal','cloth','t_orange']),p[0],y+.08+hh/2,p[1],w,hh,.7,.03,yaw+r.uniform(-.05,.05))
                a+=w+.12
        return s
    def crates(s,x,z,yaw=0,n=4,y=0):
        s.on('Props'); P=s.P(x,z,yaw)
        for i in range(n):
            a,b,k=((0,0,0),(1.15,.05,0),(.5,.0,1),(0,1.2,0),(1.2,1.2,0),(.6,1.2,1))[i]; p=P(a,b); c=['t_green','t_paint','t_metal','t_green','t_orange','t_paint'][i]; q=yaw+(.1 if i%2 else -.06); s.b(c,p[0],y+.5+k,p[1],1.05,.98,1.05,.05,q,True); [s.b('t_metal',p[0],y+.5+k+h,p[1],1.1,.1,1.1,.015,q) for h in(-.4,.4)]
        return s
    def lockers(s,x,z,yaw,n=5):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,1,z,n*.5,2,.55,yaw)
        for i in range(n):
            a=(i-(n-1)/2)*.5; p=P(a,0); s.b('t_paint',p[0],1,p[1],.48,2,.5,.02,yaw); p=P(a,.26); s.b('t_metal',p[0],1.05,p[1],.4,1.75,.02,.008,yaw); [s.b('trim',*(lambda q:(q[0],1.6+j*.07,q[1]))(P(a,.275)),.24,.025,.01,0,yaw) for j in range(4)]; p=P(a+.13,.285); s.b('t_steel',p[0],1.0,p[1],.03,.16,.03,.005,yaw)
        return s
    def desk(s,x,z,yaw,L=1.8,chair=True,screens=2):
        s.on('Props'); P=s.P(x,z,yaw); s.b('t_paint',x,.76,z,L,.06,.8,.015,yaw); s.solid(x,.4,z,L,.8,.8,yaw)
        for a in(-L/2+.2,L/2-.2): p=P(a,0); s.b('t_metal',p[0],.37,p[1],.34,.74,.7,.02,yaw)
        for i in range(screens): p=P((i-(screens-1)/2)*.62,-.2); s.b('t_metal',p[0],1.12,p[1],.58,.38,.05,.012,yaw); q=P((i-(screens-1)/2)*.62,-.168); s.b('monitor',q[0],1.12,q[1],.52,.32,.01,0,yaw); s.c('t_metal',p[0],.86,p[1],.03,.2,seg=6)
        p=P(0,.15); s.b('trim',p[0],.8,p[1],.5,.03,.18,.005,yaw)
        if chair: p=P(.1,.95); s.b('cloth_dark',p[0],.48,p[1],.5,.1,.5,.03,yaw+.3); q=P(.16,1.2); s.b('cloth_dark',q[0],.85,q[1],.48,.6,.08,.03,yaw+.3); s.c('t_steel',p[0],.24,p[1],.035,.45,seg=6); s.c('t_metal',p[0],.05,p[1],.28,.05,seg=5)
        return s
    def rack(s,x,z,yaw,n=3):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,1.05,z,n*.72,2.1,.9,yaw)
        for i in range(n):
            a=(i-(n-1)/2)*.72; p=P(a,0); s.b('t_metal',p[0],1.05,p[1],.68,2.1,.88,.025,yaw)
            for j in range(8): q=P(a,.445); s.b('trim',q[0],.3+j*.22,q[1],.58,.17,.02,.004,yaw); q=P(a+(.2 if j%3 else -.1),.458); s.b('t_glow' if j%2 else 'ledg',q[0],.3+j*.22,q[1],.12 if j%3 else .22,.025,.01,0,yaw)
        return s
    def console(s,x,z,yaw,L=3):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,.5,z,L,1.0,.9,yaw); s.b('t_metal',x,.42,z,L,.84,.8,.03,yaw); s.b('t_paint',x,.92,z,L-.06,.08,.86,.02,yaw,False,.35)
        for i in range(int(L/.55)):
            a=(i+.5)*.55-L/2+.05; p=P(a,.05); s.b('monitor' if i%2 else 'trim',p[0],.97,p[1],.44,.012,.4,.002,yaw,False,.35)
            if i%2==0: [s.b(['ledg','ledr','t_glow'][j],*(lambda q:(q[0],.985,q[1]))(P(a-.12+j*.12,.05)),.05,.02,.05,.004,yaw,False,.35) for j in range(3)]
        return s
    def bunk(s,x,z,yaw):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,.9,z,1.0,1.8,2.1,yaw)
        for a in(-.47,.47):
            for b in(-1,1): p=P(a,b); s.b('t_metal',p[0],.95,p[1],.07,1.9,.07,.01,yaw)
        for y in(.42,1.35): s.b('t_metal',x,y,z,.95,.08,2.0,.01,yaw); s.b('cloth',x,y+.12,z,.88,.17,1.94,.06,yaw); p=P(0,-.7); s.b('t_paint',p[0],y+.24,p[1],.6,.12,.38,.05,yaw); p=P(0,.35); s.b('t_green' if y<1 else 'cloth_dark',p[0],y+.2,p[1],.92,.08,1.15,.03,yaw)
        return s
    def table(s,x,z,yaw,L=2.6):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,.4,z,L,.8,.9,yaw); s.b('t_steel',x,.76,z,L,.06,.9,.02,yaw)
        for a in(-L/2+.3,L/2-.3): p=P(a,0); s.b('t_metal',p[0],.37,p[1],.08,.74,.7,.01,yaw)
        for b in(-.8,.8): p=P(0,b); s.b('wood',p[0],.45,p[1],L-.2,.07,.34,.015,yaw); [s.b('t_metal',*(lambda q:(q[0],.21,q[1]))(P(a,b)),.06,.42,.28,.01,yaw) for a in(-L/2+.4,L/2-.4)]
        for i in range(3): p=P(-.8+i*.75,.15*(-1)**i); s.c(['t_paint','t_accent','t_steel'][i],p[0],.85,p[1],.045,.11,seg=8); s.b('t_paint',p[0]+.2,.8,p[1],.3,.02,.22,.005,yaw+i)
        return s
    def kitchen(s,x,z,yaw,L=4):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,.5,z,L,1,.7,yaw); s.b('t_paint',x,.44,z,L,.88,.65,.02,yaw); s.b('t_steel',x,.92,z,L+.04,.06,.7,.015,yaw); s.b('t_paint',*(lambda p:(p[0],2.05,p[1]))(P(0,-.15)),L,.7,.36,.02,yaw)
        for i in range(int(L/.6)): a=(i+.5)*.6-L/2; [s.b('t_metal',*(lambda p:(p[0],y,p[1]))(P(a,b)),.03,.16,.03,.005,yaw) for y,b in((.6,.35),(1.85,.05))]; p=P(a+.29,.33); s.b('trim',p[0],.44,p[1],.012,.8,.01,0,yaw)
        p=P(-L/2+.8,0); s.b('trim',p[0],.955,p[1],.6,.015,.5,.004,yaw); [s.c('ledr' if i==1 else 't_metal',*(lambda q:(q[0],.968,q[1]))(P(-L/2+.65+.3*(i%2),-.12+.24*(i//2))),.09,.012,seg=14) for i in range(4)]; p=P(L/2-.8,0); s.b('t_metal',p[0],.95,p[1],.6,.02,.42,.01,yaw); s.t('t_steel',[(p[0],.95,p[1]),(p[0],1.25,p[1]),(p[0]+.1,1.3,p[1]+.12)],.02); p=P(L/2+.5,0); s.b('t_steel',p[0],1,p[1],.8,2,.75,.04,yaw,True); p=P(L/2+.2,.4); s.b('t_metal',p[0],1.2,p[1],.04,.7,.04,.01,yaw)
        return s
    def tank(s,x,z,h=3.2,r=.8,m='liquid'):
        s.on('Props'); s.c('t_metal',x,.22,z,r+.25,.44,seg=20,sol=False); s.solid(x,h/2,z,r*1.9,h,r*1.9); s.c('t_steel',x,.5,z,r+.12,.14,seg=20); s.c(m,x,h/2+.05,z,r-.06,h-1.1,seg=20); s.c('t_metal',x,h-.3,z,r+.2,.5,seg=20); s.c('t_steel',x,h-.6,z,r+.1,.12,seg=20)
        for i in range(6): a=i*PI/3; s.b('t_metal',x+r*math.cos(a),h/2,z+r*math.sin(a),.07,h-1,.07,.01,-a)
        s.t('t_steel',[(x,h-.1,z),(x,h+.4,z),(x+r+.5,h+.4,z),(x+r+.5,h+1.0,z)],.09); return s
    def generator(s,x,z,yaw,k=1.0):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,1.2*k,z,2.4*k,2.4*k,5*k,yaw); s.b('t_metal',x,.2*k,z,2.6*k,.4*k,5.2*k,.05,yaw)
        rot=lambda L,r,m,b,seg=24:s.p['Props'].put(_cyl(P(0,b),1.35*k,r*k,L*k,yaw,seg),m)
        rot(2.6,1.0,'t_paint',.8*k); rot(.3,1.12,'t_metal',2.15*k); rot(.3,1.12,'t_metal',-.55*k); rot(1.5,.78,'t_steel',-1.4*k); rot(.25,.95,'t_accent',-2.2*k); rot(.1,.5,'t_glow',2.35*k); rot(.12,1.06,'t_glow',.25*k); rot(.12,1.06,'t_glow',1.4*k)
        for i in range(7): p=P(0,(-.2+i*.32)*k); s.b('t_metal',p[0],2.36*k,p[1],1.3*k,.1*k,.1*k,.01,yaw)
        for q in(-1,1): p=P(q*1.0*k,1.6*k); r=P(q*1.7*k,1.6*k); s.t('t_rust',[(p[0],1.5*k,p[1]),(r[0],1.5*k,r[1]),(r[0],.1,r[1])],.14*k)
        return s
    def coil(s,x,z,h=4.5):
        s.on('Props'); s.solid(x,h/2,z,1.9,h,1.9); s.b('concrete2',x,.25,z,2,.5,2,.05); s.c('t_metal',x,h/2,z,.4,h,seg=12)
        n=int((h-1.2)/.55)
        for i in range(n): s.c('t_brass',x,.9+i*.55,z,.8,.3,seg=20); s.c('t_glow',x,.9+i*.55+.22,z,.62,.08,seg=20)
        s.c('t_steel',x,h,z,.55,.5,seg=16,r2=.3); return s
    def pipes(s,P0,r=.12,n=3,gap=.32,axis='y',m=('t_steel','t_rust','t_paint')):
        s.on('Props')
        for i in range(n):
            o=(0,-i*gap,0) if axis=='y' else (0,0,i*gap) if axis=='z' else (i*gap,0,0); Q=[tuple(a+b for a,b in zip(p,o)) for p in P0]; s.t(m[i%len(m)],Q,r)
            for a,b in zip(Q,Q[1:]):
                L=math.dist(a,b); k=int(L/2.2)
                for j in range(1,k+1): q=[a[t]+(b[t]-a[t])*j/(k+1) for t in range(3)]; ax=max(range(3),key=lambda t:abs(b[t]-a[t])); s.c('t_metal',*q,r*1.35,.1,'xyz'[ax],10)
        return s
    def barrels(s,x,z,n=3):
        s.on('Props')
        for i in range(n): a,b=((0,0),(.68,.1),(.3,.62),(1.0,.72))[i]; s.c(['t_accent','t_rust','t_paint','t_green'][i],x+a,.45,z+b,.29,.9,seg=16,sol=True); [s.c('t_metal',x+a,h,z+b,.305,.04,seg=16) for h in(.05,.33,.6,.88)]
        return s
    def sofa(s,x,z,yaw):
        s.on('Props'); P=s.P(x,z,yaw); s.solid(x,.4,z,2.2,.8,.9,yaw); s.b('cloth',x,.28,z,2.2,.4,.9,.08,yaw); p=P(0,-.38); s.b('cloth',p[0],.68,p[1],2.2,.6,.24,.09,yaw); [s.b('cloth_dark',*(lambda q:(q[0],.5,q[1]))(P(a,.05)),.98,.16,.72,.06,yaw) for a in(-.5,.5)]; [s.b('cloth',*(lambda q:(q[0],.5,q[1]))(P(a,0)),.2,.4,.9,.07,yaw) for a in(-1.1,1.1)]; return s
    def bigscreen(s,x,y,z,w,h,yaw=0): s.on('Props'); P=s.P(x,z,yaw); s.b('t_metal',x,y,z,w+.2,h+.2,.14,.03,yaw); p=P(0,.08); s.b('mapscreen',p[0],y,p[1],w,h,.02,0,yaw); return s
    def vent(s,P0,w=.6): # короб вентиляции по точкам вдоль осей
        s.on('Props')
        for a,b in zip(P0,P0[1:]):
            m=[(p+q)/2 for p,q in zip(a,b)]; d=[abs(q-p)+w for p,q in zip(a,b)]; s.b('t_steel',*m,*d,.02); ax=max(range(3),key=lambda t:d[t]); n=int(d[ax]/1.5)
            for j in range(1,n): q=list(m); q[ax]+= (j/n-.5)*d[ax]; e=[w+.08]*3; e[ax]=.07; s.b('t_metal',*q,*e,.01)
        return s
    def sign(s,x,y,z,w,h,yaw,m='t_accent'): s.on('Shell'); s.b(m,x,y,z,w,h,.06,.015,yaw); return s
    def done(s):
        for k in s.p.values():
            if k.ms: k.done(.7)
        os.makedirs(f'{G}/assets/models/rooms',exist_ok=True); path=f'{G}/assets/models/rooms/{s.name}.glb'
        bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',export_yup=True,export_apply=False,export_animations=False,export_image_format='NONE',export_tangents=False)
        for o in list(D.objects): D.objects.remove(o)
        sizes={}; o=[]; f=lambda v:f'{v:.4g}'
        for i,(x,y,z,a,b,c,yw,tl) in enumerate(s.cols):
            k=(round(a,3),round(b,3),round(c,3)); sizes.setdefault(k,f'b{len(sizes)}'); cy,sy,ct,st=math.cos(yw),math.sin(yw),math.cos(tl),math.sin(tl)
            m=((cy,sy*st,sy*ct),(0,ct,-st),(-sy,cy*st,cy*ct)); o.append(f'[node name="S{i}" type="CollisionShape3D" parent="Body"]\ntransform = Transform3D({", ".join(f(v) for r in m for v in r)}, {f(x)}, {f(y)}, {f(z)})\nshape = SubResource("{sizes[k]}")\n')
        L=[f'[node name="Lamp{i+1}" type="OmniLight3D" parent="Lights"]\nposition = Vector3({f(x)}, {f(y)}, {f(z)})\nlight_color = Color({c[0]}, {c[1]}, {c[2]}, 1)\nlight_energy = {e*1.35:.3g}\nomni_range = {r}\n' for i,(x,y,z,c,e,r) in enumerate(s.lamps)]
        t='[gd_scene format=3]\n\n[ext_resource type="Script" path="res://scenes/buildings/building.gd" id="1"]\n'+f'[ext_resource type="PackedScene" path="res://assets/models/rooms/{s.name}.glb" id="2"]\n[ext_resource type="PackedScene" path="res://scenes/gadgets/cache.tscn" id="3"]\n\n'
        t+=''.join(f'[sub_resource type="BoxShape3D" id="{v}"]\nsize = Vector3({f(k[0])}, {f(k[1])}, {f(k[2])})\n\n' for k,v in sizes.items())
        nm=''.join(w.capitalize() for w in s.name.split('_')); t+=f'[node name="{nm}" type="Node3D" groups=["buildings", "navigation_source"]]\nscript = ExtResource("1")\ntitle = "{s.title}"\nsize = Vector3({s.w}, {s.h}, {s.d})\n\n[node name="Body" type="StaticBody3D" parent="."]\n\n'+'\n'.join(o)+'\n[node name="Model" parent="." instance=ExtResource("2")]\n\n[node name="Lights" type="Node3D" parent="."]\n\n'+'\n'.join(L)
        if s.cache: t+=f'\n[node name="Cache" parent="." instance=ExtResource("3")]\nposition = Vector3({s.cache[0]}, 0, {s.cache[1]})\nrotation = Vector3(0, {s.cache[2]}, 0)\n'
        open(f'{G}/scenes/buildings/{s.name}.tscn','w',encoding='utf-8',newline='\n').write(t); print('BUILT',s.name,'cols',len(s.cols),'lamps',len(s.lamps))
def _cyl(p,y,r,L,yaw,seg):
    b=bmesh.new(); bmesh.ops.create_cone(b,cap_ends=True,segments=seg,radius1=r,radius2=r,depth=L); b.transform(Matrix.Translation((p[0],-p[1],y))@Matrix.Rotation(yaw,4,'Z')@Matrix.Rotation(PI/2,4,'X')); return b
WARM=(1,.86,.66); COLD=(.86,.95,1); GREEN=(.45,1,.7); ORANGE=(1,.55,.25)
# ============ 1. АНГАР 28x22x8: ворота насквозь, балкон, мастерская
b=B('hangar','Ангар',28,22,8.4); gate=(-4.5,4.5,0,5.6,'g')
b.shell(28,22,8,front=[gate,(8,10,0,2.6,'d'),(-12,-7.5,3.4,5.2,'w')],back=[gate],left=[(-8,-3,4.2,6.2,'w'),(3,8,4.2,6.2,'w')],right=[(-1,1.4,0,2.6,'d'),(-8.5,-4.5,4.2,6.2,'w'),(4,8.5,4.2,6.2,'w')])
for z in(-7.4,-2.5,2.5,7.4):
    b.b('t_metal',0,7.35,z,27.4,.22,.3,.02); b.b('t_metal',0,6.5,z,27.4,.16,.2,.02); [b.b('t_metal',-13.2+i*2.2,6.92,z,.1,1.05,.1,0,0,False,0,(.75 if i%2 else -.75)) for i in range(13)]
    for x in(-13.6,13.6): b.b('t_metal',x,3.9,z,.4,7.8,.5,.03,sol=True)
b.on('Shell').b('floorstripe',0,.03,0,8.4,.02,21.4,0)
b.deck(-11.6,-2,4.4,17,3.4,'e',[(-9.6,-10),(-9.6,-5),(-9.6,0),(-9.6,5)]); b.rail((-13.7,6.5),(-12.6,6.5),3.4); b.on('Shell').ramp(-7.9,3.6,0,10.2,3.4,2.0); b.deck(-8.0,-8.0,2.8,3.2,3.4,'ne'); 
b.cols=[c for c in b.cols if not(abs(c[0]+9.4)<.01 and c[4]==1.0)]; b.rail((-9.4,-6.4),(-9.4,6.5),3.4)
b.desk(-12.2,-8.6,0); b.lockers(-13.3,2,PI/2,6); b.crates(-12.8,-4,0,3,3.4); b.crates(-12.6,4.4,.2,2,3.4)
b.shelf(-12.8,-1,PI/2,5,2.9,3); b.shelf(-12.8,4.5,PI/2,5,2.9,4); b.barrels(-12.4,8.8,4)
b.shelf(12.7,-7.5,PI/2,5,3.2,5); b.shelf(12.7,6.4,PI/2,4.5,3.2,6); b.table(9.2,-8.8,0,3); b.crates(8.6,5,.15,6); b.console(8,-3.2,PI/2,3.2)
b.on('Props').b('t_accent',7.2,.5,.8,2.2,1,1.1,.08,.3,True).c('t_steel',7.2,1.3,.8,.25,1.2).b('t_metal',7.2,1.9,.8,1.4,.25,.35,.03,.3)
b.on('Props').b('t_accent',0,6.1,-2.5,26.8,.5,.5,.04).b('t_metal',2.4,5.75,-2.5,1.4,.6,1.2,.05).c('t_steel',2.4,4.6,-2.5,.03,1.9,seg=6).b('t_accent',2.4,3.6,-2.5,.35,.5,.2,.05)
b.pipes([(13.5,3.6,-10.6),(13.5,3.6,10.6)],.1,3,.3); b.vent([(5.8,6.8,-10),(5.8,6.8,10)],.7)
for x in(-7,0,7):
    for z in(-5,5): b.on('Props').tube_lamp(x,7.2,z,2.6)
for p in((0,6.2,-5.5),(0,6.2,5.5),(9.5,5.4,0),(-11,6,-2)): b.lamp(*p,WARM,3,12)
b.lamp(-11.5,2.6,0,ORANGE,1.6,7); b.junk(0,0,8.33,28,22,8,2); b.sign(0,6.6,11.22,5,.9,0); b.cache=(-12.6,-9.6,1.2); b.done()
# ============ 2. КАЗАРМЫ 24x16, два этажа по 3.2
b=B('barracks','Казармы',24,16,7.4); H=3.2
b.shell(24,16,H,front=[(-1.3,1.3,0,2.5,'d'),(-10,-7,1,2.3,'w'),(-6,-3,1,2.3,'w'),(4,7,1,2.3,'w'),(8,11,1,2.3,'w')],back=[(-1.3,1.3,0,2.5,'d'),(-9,-5,1,2.3,'w'),(5,9,1,2.3,'w')],left=[(-1.2,1.2,0,2.5,'d')],right=[],out='block',inn='plaster',top=False,floor='floorc')
b.shell(24,16,H,front=[(-10,-6,H+1,H+2.3,'w'),(-4,-1,H+1,H+2.3,'w'),(1,4,H+1,H+2.3,'w'),(6,10,H+1,H+2.3,'w')],back=[(-10,-6,H+1,H+2.3,'w'),(-3,3,H+1,H+2.3,'w'),(6,10,H+1,H+2.3,'w')],left=[(-2,2,H+1,H+2.3,'w')],right=[(-6,-3,H+1,H+2.3,'w')],out='clad',inn='plaster',y0=H)
# перекрытие с проёмом над подъёмом (x 9.4..11.8, z -7.8..3)
for x,z,w,d in((-1.3,0,21.4,15.7),(10.6,5.4,2.5,4.9)): b.on('Shell').b('ceil',x,H-.13,z,w,.06,d,0).b('floorc',x,H-.03,z,w,.14,d,0).solid(x,H-.05,z,w,.2,d)
b.ramp(10.6,-7.2,PI,9.9,H+.03,2.2); b.rail((9.4,-7.8),(9.4,2.6),H+.03)
W=lambda *a,**k:b.on('Shell').wall(*a,out='plaster',inn='plaster',th=.2,**k)
W('x',1.6,-11.85,-1.8,0,H-.1,[(-9,-7.4,0,2.4,'o'),(-4.4,-2.8,0,2.4,'o')]); W('x',-1.6,-11.85,-1.8,0,H-.1,[(-7.5,-5.9,0,2.4,'o')]); W('z',-1.8,1.6,7.85,0,H-.1); W('z',-6.2,1.6,7.85,0,H-.1); W('z',-1.8,-7.85,-1.6,0,H-.1); W('z',2,-7.85,7.85,0,H-.1,[(-3.2,-1.4,0,2.4,'o'),(3.4,5.4,0,2.4,'o')])
for x,z,q in((-11.2,6.6,0),(-9.2,6.6,0),(-7,6.6,0),(-5.4,6.6,0),(-3.8,6.6,0),(-2.4,6.6,0)): b.bunk(x,z,0)
b.lockers(-11.5,3.4,PI/2,4); b.lockers(-2.1,3.6,-PI/2,3)
b.kitchen(-8.4,-7.35,0,4.4); b.table(-9.2,-4.4,0,2.8); b.table(-4.6,-4.6,0,2.8)
b.sofa(4.6,6.9,PI); b.sofa(2.8,4.4+1.9,PI/2); b.table(6.2,2.2,0,2.2); b.bigscreen(5,1.9,-7.75,2.6,1.3); b.desk(4,-6.2,PI,1.8); b.shelf(7.4,-7.1,0,2.6,2.4,8); b.crates(7.2,5.6,.1,3)
b.pipes([(-11.6,2.9,0),(1.8,2.9,0)],.07,2,.0,'z') if 0 else b.pipes([(-11.6,2.85,1.25),(1.8,2.85,1.25)],.06,3,.17,'y')
# второй этаж
W('z',-3.5,-7.85,7.85,H,2*H,[(-1,.8,H,H+2.4,'o')]); W('x',0,-11.85,-3.5,H,2*H,[(-6,-4.4,H,H+2.4,'o')]); W('z',4.2,-7.85,7.85,H,2*H,[(2,4,H,H+2.4,'o')])
def up(f): # предмет на втором этаже
    n=len(b.cols); K0=b.p['Props']; b.p['Props']=K('tmp'); f(); T=b.p['Props']; b.p['Props']=K0
    bmesh.ops.translate(T.bm,vec=(0,0,H+.05),verts=T.bm.verts); me=D.meshes.new('u'); T.bm.to_mesh(me); T.bm.free()
    for i,m in enumerate(T.ms):
        q=bmesh.new(); q.from_mesh(me); bmesh.ops.delete(q,geom=[f for f in q.faces if f.material_index!=i],context='FACES'); K0.put(q,m)
    D.meshes.remove(me); b.cols[n:]=[(c[0],c[1]+H+.05,*c[2:]) for c in b.cols[n:]]
up(lambda:[b.desk(-9.5,5.8,PI),b.desk(-6,5.8,PI),b.rack(-11.3,3.2,PI/2,3),b.shelf(-7.5,1.1,0,3,2.4,12),b.bunk(-11,-6.6,0),b.bunk(-9,-6.6,0),b.bunk(-7,-6.6,0),b.lockers(-5.6,-7.4,0,3),b.sofa(-9,-1.0,PI),b.console(.3,-6.9,0,4),b.table(.3,3.4,0,3),b.bigscreen(.3,1.9,7.7,3.4,1.5,PI),b.lockers(-3,-4,PI/2,4),b.crates(5.6,5.4,0,4),b.shelf(7.2,-7.0,0,3.6,2.6,14)])
for y in(H-.2,2*H-.02):
    for x,z in((-9,4.6),(-4,4.6),(-7,-4.6),(-5,0),(0,0),(0,4.5),(0,-4.8),(6,3),(6,-4)): b.on('Props').tube_lamp(x,y,z,1.5)
for p,c in(((-7,2.5,0),WARM),((-7,2.6,-4.8),WARM),((0,2.6,0),WARM),((5.6,2.6,3),WARM),((5.6,2.6,-4.5),COLD),((-7.5,5.7,4.2),COLD),((-7.5,5.7,-4),WARM),((.4,5.7,0),COLD),((8,5.7,0),WARM)): b.lamp(*p,c,1.9,7.5)
b.junk(0,0,2*H+.33,24,16,7,4); b.sign(0,3.0,8.24,3.2,.5,0); b.cache=(7.6,-4.6,-1.2); b.done()
# ============ 3. ЛАБОРАТОРИЯ 26x18x4.4
b=B('lab','Лаборатория',26,18,4.8)
b.shell(26,18,4.4,front=[(-1.6,1.6,0,2.8,'d'),(-11,-5,1,2.8,'w'),(5,11,1,2.8,'w')],back=[(-9,-6.6,0,2.6,'d'),(2,7,1.4,2.8,'w')],left=[(-3,2,1.4,2.8,'w')],right=[(-1.2,1.2,0,2.6,'d')],out='white',inn='labwall',floor='tile')
W=lambda *a,**k:b.on('Shell').wall(*a,out='labwall',inn='labwall',th=.2,**k)
W('x',1.5,-12.85,-4,0,4.4,[(-8.6,-6.6,0,2.5,'o'),(-6,-4.6,1,2.5,'w')]); W('z',-4,1.5,8.85,0,4.4,[(4,6,0,2.5,'o')]); W('z',5,-8.85,-2.4,0,4.4,[(-6.4,-4.6,0,2.5,'o')]); W('x',-2.4,5,12.85,0,4.4,[(8,10,0,2.5,'o')])
for i,(x,z,m) in enumerate(((-1.6,-4.6,'liquid'),(1.6,-4.6,'liquid'),(-1.6,-7.2,'liquid2'),(1.6,-7.2,'liquid'))): b.tank(x,z,3.1,.75,m)
b.console(0,-2.2,0,3.4)
for z in(3.4,6.4): b.table(-9.6,z,0,3.2)
b.lockers(-12.5,7.4,PI/2,4); b.rack(-6.4,8.2,PI,4); b.desk(-11.2,-6.6,0); b.desk(-11.2,-1.6,PI,2.2,True,3); b.shelf(-5.6,-8.2,0,2,2.6,21); b.bigscreen(-12.75,2,-4.4,3,1.5,PI/2)
b.rack(7.2,-8.2,0,3); b.rack(10,-8.2,0,3); b.rack(12.3,-5.4,-PI/2,4); b.console(8.6,-4.4,PI,2.4)
b.table(8,3,PI/2,3); b.desk(11.6,6.8,-PI/2); b.desk(7.4,7.9,PI); b.shelf(3.4,8.2,0,3,2.4,22); b.kitchen(9.2,-1.75,0,3); b.barrels(11.4,3.2,3)
b.on('Props').c('t_metal',1.2,.12,3.2,1.5,.24,seg=24).c('t_glow',1.2,.26,3.2,1.2,.05,seg=24).c('t_metal',1.2,4.1,3.2,1.2,.5,seg=24); b.on('Props').c('holo',1.2,2.0,3.2,.95,3.2,seg=20)
b.vent([(-10,3.95,-.2),(4,3.95,-.2)],.5); b.pipes([(-12.6,4.0,-8.5),(4.6,4.0,-8.5)],.08,3,.22)
for x,z in((-9,5),(-9,-4),(-1,6),(0,-1),(8,4),(9,-6),(4,0)): b.on('Props').tube_lamp(x,4.36,z,2.2)
for p,c,e in(((-8.6,3.6,5),COLD,2.4),((-8.5,3.6,-4),COLD,2.2),((0,2,-6),GREEN,3),((1.2,3.2,3.4),COLD,2.4),((8.6,3.6,3.6),COLD,2.4),((9,3.4,-5.8),(.4,.7,1),2.4)): b.lamp(*p,c,e,8.5)
b.junk(0,0,4.73,26,18,7,6); b.sign(0,3.4,9.24,4,.6,0,'t_glow'); b.cache=(11.6,-3.4,-1.6); b.done()
# ============ 4. ЭЛЕКТРОСТАНЦИЯ 26x20x8
b=B('power','Электростанция',26,20,8.4)
b.shell(26,20,8,front=[(-3,3,0,4.4,'g'),(-11,-6,4.6,6.4,'w'),(6,11,4.6,6.4,'w')],back=[(-3,3,0,4.4,'g')],left=[(-1.2,1.2,0,2.6,'d'),(-8,-4,4.6,6.4,'w'),(4,8,4.6,6.4,'w')],right=[(-1.2,1.2,0,2.6,'d')],out='rustclad',inn='concrete2')
b.generator(-7,-4.5,0,1.15); b.generator(-7,4.2,PI,1.15)
for z in(-6.4,0,6.4): b.coil(6.4,z,5)
b.on('Props'); [b.t('cloth_dark',[(6.4,5.1,z),(6.4,6.6,z+.6),(6.4,6.4,z+3.2),(6.4,6.6,z+5.8),(6.4,5.1,z+6.4)],.07) for z in(-6.4,0)]
b.deck(11.2,0,3.2,19.4,3.4,'',[(9.8,-9),(9.8,-3.4),(9.8,3.4),(9.8,9)]); b.rail((9.6,-9.7),(9.6,6.6),3.4); b.ramp(-.4+0,8.7,-PI/2,10.0,3.4,2.0)
b.console(11.8,-6,-PI/2,4) if 0 else None
b.rack(2.0,-9.2,0,3); b.console(3.4,-6.6,PI,2.8); b.barrels(-12,8.4,4); b.crates(-12,-8.8,.1,4); b.lockers(-9.4,-9.6,0,4)
for z in(-8.6,-7.6,8.2): b.pipes([(-12.6,7,z),(3.4,7,z)],.2,1)
b.pipes([(-12.75,.4,-3),(-12.75,5.8,-3),(-12.75,5.8,3),(-12.75,.4,3)],.16,1); b.pipes([(12.7,6.6,-9.6),(12.7,6.6,9.6)],.13,3,.36); b.vent([(0,7.2,-9),(0,7.2,9)],.9)
for x in(-7,0,9):
    for z in(-5,5): b.on('Props').tube_lamp(x,7.9,z,2.2)
for p,c,e in(((-7,5.4,-4),WARM,3),((-7,5.4,4.5),WARM,3),((4.6,3.4,-3.2),(.35,.75,1),3.6),((4.6,3.4,3.2),(.35,.75,1),3.6),((11.4,6.4,0),ORANGE,2),((11.4,2.4,0),ORANGE,1.6)): b.lamp(*p,c,e,11)
b.on('Shell'); [ (b.c('rustm',x,11,-6.5,1.1,6,seg=18,r2=.85),b.c('t_metal',x,13.9,-6.5,.98,.3,seg=18),b.c('t_accent',x,12.4,-6.5,1.02,.5,seg=18)) for x in(-8,-4.5)]
b.junk(4,2,8.33,16,14,5,8); b.sign(0,5.2,10.24,5,.7,0); b.cache=(12,8.4,-1.6); b.done()
# ============ 5. СКЛАД 28x20x7
b=B('warehouse','Склад',28,20,7.4); g=lambda x:(x-2.2,x+2.2,0,4,'g')
b.shell(28,20,7,front=[g(-8),g(0),g(8)],back=[g(-6),(8,10,0,2.6,'d')],left=[(-1.6,1.6,0,3,'d')],right=[(4,8,3.6,5.4,'w'),(-8,-4,3.6,5.4,'w')],out='clad2',inn='concrete2')
for x in(-9.4,-5.6,-1.8,2.0): b.shelf(x,-4.6,PI/2,6.4,4.4,int(30+x)); b.shelf(x,3.4 if x>-9 else 3.4,PI/2,4.6,4.4,int(40+x))
b.deck(10.6,-5.6,6.2,8.4,3.2,'s',[(8,-1.8),(8,-9),(13,-1.8)]); b.cols=[c for c in b.cols if not(c[4]==1.0 and abs(c[2]+1.4)<.02)]; b.rail((9.8,-1.4),(13.7,-1.4),3.2); b.rail((7.5,-9.8),(7.5,-1.4),3.2); b.ramp(8.65,8.4,0,9.8,3.2,2.1)
W=lambda *a,**k:b.on('Shell').wall(*a,out='panel',inn='panel',th=.2,**k)
W('x',-1.6,7.6,13.85,0,3,[(11.2,12.8,0,2.4,'o'),(8.6,10.6,1,2.2,'w')]); W('z',7.6,-9.85,-1.6,0,3,[(-6,-3,1,2.2,'w')]); b.desk(12.6,-8.6,0); b.desk(9.6,-8.6,0); b.lockers(13.5,-5,-PI/2,5); b.sofa(8.6,-5,PI/2)
b.crates(12.2,1,.1,6); b.crates(11.8,5.6,-.2,5); b.crates(-12.4,-8.6,.1,6); b.crates(-12.6,6.4,0,4); b.barrels(-12.6,3.6,4); b.crates(4.4,-8.4,.3,4); b.crates(4.6,7,.1,3)
b.on('Props').b('t_accent',5,.75,1.4,1.3,1.1,2.2,.12,.5,True).b('t_metal',5,1.9,1.7,1.15,1.3,1.2,.05,.5).b('t_metal',4.35,1.2,.2,.9,2.4,.12,.02,.5).b('t_steel',4.0,.12,-.5,.14,.07,1.3,.01,.5).b('t_steel',4.55,.12,-.2,.14,.07,1.3,.01,.5)
for z in(-6.5,0,6.5): b.on('Props').b('t_metal',0,6.6,z,27.4,.4,.25,.02)
b.vent([(-13,6,-1),(7,6,-1)],.6); b.pipes([(-13.7,5.6,-9.6),(-13.7,5.6,9.6)],.1,2,.3)
for x in(-7.5,0,7.5):
    for z in(-5,1,7.5): b.on('Props').tube_lamp(x,6.35,z,2)
for p,c,e in(((-7.5,5.2,-4),WARM,2.6),((-7.5,5.2,4.5),WARM,2.6),((0,5.2,-4),WARM,2.6),((0,5.2,5),WARM,2.6),((10,5.6,2),WARM,2.4),((10.6,2.5,-5.4),COLD,1.8)): b.lamp(*p,c,e,10)
b.junk(0,0,7.33,28,20,7,9); [b.sign(x,4.9,10.24,2.6,.7,0,m) for x,m in((-8,'t_accent'),(0,'t_accent'),(8,'t_accent'))]; b.cache=(12.9,-3.0,-1.6); b.done()
# ============ 6. КОМАНДНЫЙ ЦЕНТР 24x18x6.4
b=B('command','Командный центр',24,18,6.8)
b.shell(24,18,6.4,front=[(-1.8,1.8,0,3,'d'),(-10,-4,3.6,5.2,'w'),(4,10,3.6,5.2,'w')],back=[(-9.5,-7.3,0,2.6,'d')],left=[(3,5.4,0,2.6,'d')],right=[(-5,0,3.6,5.2,'w')],out='white',inn='panel',floor='hexfloor')
W=lambda *a,**k:b.on('Shell').wall(*a,out='panel',inn='panel',th=.2,**k)
W('z',-5,-8.85,2,0,3.2,[(-7.6,-5.8,0,2.5,'o'),(-3,.5,1,2.3,'w')]); W('x',2,-11.85,-5,0,3.2,[(-8.6,-7,0,2.5,'o')]); b.deck(-8.4,-3.4,6.9,10.9,3.36,'',[]) ; b.rail((-5,-8.8),(-5,2),3.36); b.ramp(-6.2,0,0,0.1,0.01,.1) if 0 else None
b.ramp(4.9,7.6,PI/2,10,3.36,2.0); b.deck(-7.0,5.9,4.2,5.4,3.36,'s'); b.rail((-4.9,3.2),(-4.9,6.5),3.36)
b.bigscreen(3.4,3.6,-8.75,9,3.6); b.bigscreen(-3.2+13.0+1.95,2.7,-5.4,4,2.2,-PI/2)
for z in(-5.2,-1.8): [b.desk(x,z,0,2.0,True,3) for x in(-1,2.2,5.4)]
b.console(3.4,-7.4,0,7); b.rack(11.3,1.6,-PI/2,4); b.rack(11.3,5.4,-PI/2,4); b.sofa(6.6,3.4,0); b.table(2.4,3.2,0,2.4)
b.on('Props').c('t_metal',8.6,.5,-.2,1.1,1.0,seg=24,sol=True).c('t_glow',8.6,1.03,-.2,.95,.05,seg=24).c('holo',8.6,1.8,-.2,.85,1.4,seg=20)
b.desk(-10.6,-7.6,0); b.rack(-11.4,-3,PI/2,4); b.console(-8,1.2,PI,2.6); b.shelf(-7.0,-8.2,0,2.4,2.4,51); b.lockers(-11.5,7,PI/2,4); b.barrels(-10.8,8,2)
n0=len(b.cols); 
b.vent([(-3.4,5.9,-8.2),(-3.4,5.9,8.2)],.55); b.pipes([(11.7,5.9,-8.6),(11.7,5.9,8.6)],.09,3,.25)
for x,z in((0,-5),(6,-5),(0,2),(6,3),(-8,5),(-8,-4)): b.on('Props').tube_lamp(x,6.35,z,2)
for x,z in((-8.4,-6),(-8.4,-1)): b.on('Props').tube_lamp(x,3.1,z,1.6)
for p,c,e in(((3.4,3.4,-6.2),(.35,.7,1),3.4),((2,5.2,1),COLD,2.6),((8.6,2.2,0),(.35,.85,1),2.2),((-8.4,2.6,-4),COLD,2),((-8.4,5.6,-2),WARM,2),((-3,5,6),WARM,2)): b.lamp(*p,c,e,9.5)
b.junk(3,0,6.73,16,14,6,11); b.on('Shell').c('t_metal',-8,8.2,-4,.25,3).c('t_paint',-8,10.2,-4,2.2,.7,seg=24,r2=.5).c('t_steel',-7,13,3,.12,13,seg=8,r2=.05).b('beacon',-7,19.6,3,.25,.25,.25,.02); b.sign(0,3.9,9.24,4,.7,0,'t_glow'); b.cache=(-10.6,-5.4,.6); b.done()
# ============ 7. ПОСТ 5.5x4.5
b=B('post','Пост',5.6,4.6,3.6)
b.shell(5.6,4.6,3.2,front=[(-2.2,1.0,1,2.4,'w')],back=[(-1.8,1.8,1,2.4,'w')],left=[(-1.4,1.4,1,2.4,'w')],right=[(-1,1,0,2.5,'d')],out='block',inn='plaster',parapet=.4)
b.desk(-1.6,1.2,PI,1.8); b.lockers(-2.4,-1.5,PI/2,2) if 0 else b.barrels(-2.2,-1.8,2); b.rack(1.2,-1.75,0,1); b.on('Props').tube_lamp(0,3.16,0,1.6); b.lamp(0,2.6,0,WARM,1.8,6.5); b.on('Shell').c('t_steel',2,5.4,-1.6,.06,4,seg=6).b('beacon',2,7.4,-1.6,.18,.18,.18,.02); b.done()

# ============ Тайник
k=K('Case'); k.box('t_green',0,0,.3,1.3,.75,.6,.05); [k.box('t_metal',x,0,.3,.1,.8,.64,.02) for x in(-.5,.5)]; k.box('t_steel',0,-.39,.42,.22,.04,.16,.01); k.done(.7)
k=K('Glow'); k.box('goldglow',0,0,.595,1.1,.6,.03,.005); k.box('goldglow',0,-.395,.18,.7,.02,.05,.004); k.done(.7)
k=K('Lid'); k.box('t_green',0,-.375,.08,1.3,.75,.16,.05); [k.box('t_metal',x,-.375,.09,.1,.8,.2,.02) for x in(-.5,.5)]; o=k.done(.7)
D.objects['Lid'].location=(0,.375,.62)
bpy.ops.export_scene.gltf(filepath=f'{G}/assets/models/rooms/cache.glb',export_format='GLB',export_yup=True,export_apply=False,export_animations=False,export_image_format='NONE')
