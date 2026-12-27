import sys,math; sys.path.insert(0,sys.argv[sys.argv.index('--')+1])
from gunlib import *
K=.2   # строим в 5 раз меньше: зерно и потёртости материала рассчитаны на размер пушки
class T(Gun):
    def b(s,x,y,z,sx,sy,sz,kind='coat',bev=.012,rot=(0,0,0),cuts=(),ck=None): return s.box(x*K,y*K,z*K,sx*K,sy*K,sz*K,kind,bev*K,rot,cuts,ck)
    def c(s,x,y,z,r,h,kind='metal',ax='Y',seg=32,r2=None,bev=.01,cuts=(),ck=None): return s.rod(x*K,y*K,z*K,r*K,h*K,kind,ax,seg,None if r2 is None else r2*K,bev*K,cuts,ck)
    def t(s,x,y,z,ro,ri,h,kind='metal',ax='Y',seg=36,bev=.007): return s.tube(x*K,y*K,z*K,ro*K,ri*K,h*K,kind,ax,seg,bev*K)
    def pf(s,pts,w,kind='coat',x=0,cuts=(),bev=.014,ck=None,taper=None): return s.prof([(a*K,b*K) for a,b in pts],w*K,kind,x*K,cuts,bev*K,ck,taper and (taper[0]*K,taper[1]*K,taper[2]))
    def bolt(s,x,y,z,ax='X',r=.02): s.c(x,y,z,r,.018,'steel',ax,6,bev=.004)
    def pipe(s,P,r,kind='rubber',seg=10,rings=0):
        # шланг по точкам: гладкая кривая
        P=[Vector(p) for p in P]; pts=[]; n=len(P)
        for i in range(n-1):
            a,b,c,d=P[max(i-1,0)],P[i],P[i+1],P[min(i+2,n-1)]
            for k in range(7): t=k/7; pts.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
        pts.append(P[-1]); m=bmesh.new(); R=[]; up=Vector((.13,.21,.97))
        for i,p in enumerate(pts):
            d=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized(); u=d.cross(up).normalized(); v=d.cross(u); rr=r*(1.18 if rings and i%2 else 1); R.append([m.verts.new((p+rr*(math.cos(2*PI*j/seg)*u+math.sin(2*PI*j/seg)*v))*K) for j in range(seg)])
        for i in range(len(R)-1):
            for j in range(seg): m.faces.new((R[i][j],R[i][(j+1)%seg],R[i+1][(j+1)%seg],R[i+1][j]))
        m.faces.new(R[0][::-1]); m.faces.new(R[-1]); bmesh.ops.recalc_face_normals(m,faces=m.faces); s.put(m,kind,(),0); return s
def cc(x,y,z,sx,sy,sz,rot=(0,0,0)): return cube(x*K,y*K,z*K,sx*K,sy*K,sz*K,rot)
def cr(x,y,z,r,h,ax='Y',seg=20): return rod(x*K,y*K,z*K,r*K,h*K,ax,seg)
