extends SceneTree
# Движения Крушителя и Хирурга: позы формулами, ноги обратной кинематикой.
# Запуск: godot_console --headless --path . --script deploy/mobs/moves_new.gd
var P={}; var REST={}; var LEGS={}; var HIPS:Vector2
func ang(v:Vector2)->float: return atan2(v.x,-v.y)
func bump(t,a,b,c,d): return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t))
func solve(l,hip:Vector2,ank:Vector2)->Array:
	var l1=(l[1]-l[0]).length(); var l2=(l[2]-l[1]).length(); var d=ank-hip; var n=clampf(d.length(),absf(l1-l2)+.01,l1+l2-.0005); d=d.normalized()*n
	var a=ang(d)+acos(clampf((l1*l1+n*n-l2*l2)/(2*l1*n),-1,1)); var k=hip+Vector2(sin(a),-cos(a))*l1; return [a-ang(l[1]-l[0]), ang(hip+d-k)-ang(l[2]-l[1])]
# поза: "Имя детали": поворот; pos: сдвиг таза (вбок, вперёд, вверх); "@нога": (вперёд, вверх, наклон ступни)
func make(length,n,f,loop):
	var an=Animation.new(); an.length=length; an.loop_mode=Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE; var tr={}
	for k in P: tr[k]=an.add_track(Animation.TYPE_ROTATION_3D); an.track_set_path(tr[k],P[k])
	var hp=an.add_track(Animation.TYPE_POSITION_3D); an.track_set_path(hp,P.Hips)
	for i in n+1:
		var t=length*i/n; var p=f.call(float(i)/n,t); var o:Vector3=p.get("pos",Vector3.ZERO); an.position_track_insert_key(hp,t,Vector3(o.x,HIPS.y+o.z,-(HIPS.x+o.y)))
		var h:Vector3=p.get("Hips",Vector3.ZERO)
		for k in P:
			if k.substr(0,4) in ["Thig","Shin","Foot"]: continue
			an.rotation_track_insert_key(tr[k],t,Quaternion.from_euler(p.get(k,Vector3.ZERO)))
		for s in LEGS:
			var l=LEGS[s]; var j=(l[0]-HIPS).rotated(h.x)+HIPS+Vector2(o.y,o.z); var g:Vector3=p.get("@"+s,Vector3.ZERO); var q=solve(l,j,l[2]+Vector2(g.x,g.y)); var roll=atan2(o.x,.25)
			an.rotation_track_insert_key(tr["Thigh"+s],t,Quaternion.from_euler(Vector3(q[0]-h.x,0,roll-h.z))); an.rotation_track_insert_key(tr["Shin"+s],t,Quaternion.from_euler(Vector3(q[1]-q[0],0,0))); an.rotation_track_insert_key(tr["Foot"+s],t,Quaternion.from_euler(Vector3(g.z-q[1],0,-roll)))
	return an
func step(ph:float,S:float,H:float,stand:=.55)->Vector3:
	ph=fposmod(ph,1.0)
	if ph<stand: return Vector3(lerpf(S,-S,ph/stand),0,0)
	var k=(ph-stand)/(1-stand); return Vector3(-S*cos(k*PI),sin(k*PI)*H,-.45*sin(k*PI)*(1-k)+.3*sin(k*PI)*k)
func V(x=0.0,y=0.0,z=0.0): return Vector3(x,y,z)
func quad(a,b,c,d): return {"@LF":a,"@RF":b,"@LB":c,"@RB":d}
# ---- крушитель: тяжёлый, бьёт головой-молотом
func b_idle(u,_t):
	var w=u*TAU; var p=quad(V(),V(),V(),V()); p.pos=V(0,0,-.012+.006*sin(w)); p.Hips=V(.01*sin(w),0,0); p.Head=V(-.12+.06*sin(w-.7),.16*sin(w*.5),.05*sin(w)); return p
func b_walk(u,_t):
	var w=u*TAU; var p=quad(step(u,.085,.06,.6),step(u+.5,.085,.06,.6),step(u+.6,.085,.06,.6),step(u+.1,.085,.06,.6)); p.pos=V(-.014*sin(w),0,-.016-.012*absf(cos(w))); p.Hips=V(.02*cos(w*2),.035*cos(w),.05*sin(w)); p.Head=V(-.10-.07*absf(cos(w)),-.09*cos(w),-.05*sin(w)); return p
func b_run(u,_t):
	var w=u*TAU; var p=quad(step(u,.15,.08,.4),step(u+.12,.15,.08,.4),step(u+.55,.15,.08,.4),step(u+.67,.15,.08,.4)); p.pos=V(0,0,-.02+.025*sin(w+.4)); p.Hips=V(.10*sin(w-.6),0,0); p.Head=V(-.42-.08*sin(w-.3),0,0); return p
func b_windup(_u,t):
	var k=smoothstep(0,.45,t); var s=smoothstep(.9,1.4,t); var p=b_idle(0,0); p.pos=V(.004*sin(t*70)*k,-.05*k+.03*s,-.075*k); p.Hips=V(.16*k-.10*s,0,.012*sin(t*55)*k); p.Head=V(.45*k-.2*s,0,.03*sin(t*60)*k)
	p["@LF"]=V(.03*k); p["@RF"]=V(.03*k); p["@LB"]=V(-.05*k); p["@RB"]=V(-.05*k); return p
func b_leap(u,_t):
	var w=u*TAU; var p=quad(V(.10,.07+.008*sin(w),-.5),V(.10,.07+.008*sin(w+1),-.5),V(-.12,.06,.6),V(-.12,.06,.6)); p.pos=V(0,0,.01); p.Hips=V(-.28+.02*sin(w),0,.02*sin(w)); p.Head=V(-.75+.04*sin(w*2),0,0); return p
func b_slam(_u,t):
	var r=bump(t,0,.05,.12,.5); var k=bump(t,0,.1,1.9,2.5); var sh=bump(t,.7,.9,1.7,2.0); var p=b_idle(0,0); p.pos=V(.012*sin(t*6)*sh,.06*r,-.10*r-.03*k); p.Hips=V(-.22*r-.05*k,0,.06*sin(t*6)*sh); p.Head=V(-.85*r-.25*k+.5*sh*absf(sin(t*5)),.4*sin(t*7)*sh,.25*sin(t*6+1)*sh)
	p["@LF"]=V(.06*k,0,0); p["@RF"]=V(.04*k,.05*bump(t,1.0,1.15,1.3,1.5),0); p["@LB"]=V(-.05*k); p["@RB"]=V(-.05*k); return p
func b_attack(_u,t):
	var a=bump(t,0,.14,.18,.26); var b=bump(t,.22,.29,.36,.6); var p=b_idle(0,0); p.pos=V(0,-.04*a+.07*b,-.03*a-.02*b); p.Head=V(.5*a-.8*b,0,0); p.Hips=V(.08*a-.12*b,0,0); return p
func b_hit(_u,t):
	var k=bump(t,0,.06,.1,.3); var p=b_idle(0,0); p.Head.x+=.25*k; p.Hips.x+=.06*k; return p
func b_fall(_u,t):
	var a=smoothstep(0,.4,t); var b=smoothstep(.3,.8,t); var p=b_idle(0,0); p.pos=V(.02*b,.05*a,-.06*a-.08*b); p.Hips=V(-.2*a+.12*b,0,.2*b); p.Head=V(-.7*a,.25*b,.25*b); return p
# ---- хирург: тонкий, на цыпочках, руки сложены как у богомола
func g_rest(w): return {"Torso":V(-.10+.03*sin(w),.06*sin(w),0),"Head":V(-.10+.05*sin(w-.6),.25*sin(w*2),.10*sin(w)),"ArmL":V(.55+.05*sin(w),-.15,-.25),"ArmR":V(.55+.05*sin(w+1),.15,.25),"ToolL":V(-.9+.08*sin(w*3)),"ToolR":V(-.9+.08*sin(w*3+1))}
func g_idle(u,_t):
	var w=u*TAU; var p=g_rest(w); p.merge(quad(V(),V(),V(),V())); var c=bump(u,.5,.56,.8,.86); p.pos=V(0,0,-.006+.005*sin(w)); p.ToolR=V(-.9+.9*c+.1*sin(w*14)*c); p.ArmR=V(.55+.25*c,.15-.25*c,.25); p.Head=V(-.10-.2*c,.25*sin(w*2)*(1-c)-.3*c,.1*sin(w)); return p
func g_walk(u,_t):
	var w=u*TAU; var p=g_rest(w*2); p.merge(quad(step(u,.07,.06,.5),step(u+.5,.07,.06,.5),step(u+.75,.07,.06,.5),step(u+.25,.07,.06,.5))); p.pos=V(-.006*sin(w),0,-.004+.006*cos(w*4)); p.Hips=V(.015*cos(w*2),.05*cos(w),.02*sin(w)); p.Torso=V(-.16,-.08*cos(w),-.04*sin(w)); p.Head=V(.06,.12*sin(w),0); return p
func g_attack(_u,t):
	var a=bump(t,0,.12,.16,.22); var b=bump(t,.18,.24,.3,.55); var p=g_rest(0); p.merge(quad(V(),V(),V(),V())); p.Torso=V(-.10+.12*a-.3*b,-.35*a+.3*b,0); p.ArmR=V(.55-.5*a+.7*b,.15,.25+.5*a); p.ToolR=V(-.9-.3*a+1.2*b); p.pos=V(0,.03*b,-.01*b); return p
func g_build(u,_t):
	var w=u*TAU; var p=g_rest(0); p.merge(quad(V(),V(),V(),V())); p.pos=V(0,0,.004+.008*sin(w*2)); p.Hips=V(.05,0,0); p.Torso=V(.18+.05*sin(w*2),.25*sin(w),0); p.Head=V(.30+.06*sin(w*2),.2*sin(w+.5),.12*sin(w))
	p.ArmL=V(1.5+.2*sin(w*2),-.5-.3*sin(w),-.9+.3*cos(w)); p.ArmR=V(1.5+.2*sin(w*2+1.6),.5+.3*sin(w+1.6),.9-.3*cos(w+1.6)); p.ToolL=V(-.3+.4*sin(w*4),.4*sin(w*2),.5*sin(w*3)); p.ToolR=V(-.3+.4*sin(w*4+2),.4*sin(w*2+1),.5*sin(w*3+2)); return p
func g_hit(_u,t):
	var k=bump(t,0,.06,.1,.3); var p=g_rest(0); p.merge(quad(V(),V(),V(),V())); p.Torso.x+=.35*k; p.Head.x-=.4*k; p.ArmL.z-=.4*k; p.ArmR.z+=.4*k; return p
func g_fall(_u,t):
	var a=smoothstep(0,.4,t); var b=smoothstep(.3,.8,t); var p=g_rest(0); p.merge(quad(V(),V(),V(),V())); p.pos=V(.02*b,.02*a,-.05*a-.08*b); p.Hips=V(-.12*a,0,.22*b); p.Torso=V(-.5*b,0,.25*b); p.Head=V(-.6*b,.4*a,0); p.ArmL=V(.55-1.0*b,0,-.25-.5*b); p.ArmR=V(.55-.3*b,0,.25+.9*b); p.ToolL=V(-.9+.9*b); p.ToolR=V(-.9+1.3*b); return p
var DATA={
	"breaker":[{"LF":[Vector2(.12,.265),Vector2(.155,.15),Vector2(.105,.045)],"RF":0,"LB":[Vector2(-.13,.265),Vector2(-.095,.15),Vector2(-.155,.045)],"RB":0},Vector2(0,.24),[["Walk",1.25,30,b_walk,1],["Run",.42,20,b_run,1],["Idle",3.4,18,b_idle,1],["Windup",1.4,56,b_windup,0],["Leap",.6,12,b_leap,1],["Slam",2.7,81,b_slam,0],["Look",2.7,81,b_slam,0],["Attack",.6,18,b_attack,0],["Hit",.3,8,b_hit,0],["TurnOff",.9,18,b_fall,0]]],
	"surgeon":[{"LF":[Vector2(.075,.235),Vector2(.13,.155),Vector2(.09,.042)],"RF":0,"LB":[Vector2(-.075,.235),Vector2(-.13,.155),Vector2(-.09,.042)],"RB":0},Vector2(0,.24),[["Walk",1.0,32,g_walk,1],["Idle",4.0,80,g_idle,1],["Attack",.6,18,g_attack,0],["Build",2.0,64,g_build,1],["Hit",.3,8,g_hit,0],["TurnOff",.9,18,g_fall,0]]]}
func _initialize():
	for who in DATA:
		var path="res://assets/models/monsters/%s.glb"%who
		if not ResourceLoader.exists(path): print("NO ",who); continue
		var m=load(path).instantiate(); root.add_child(m); P={}; LEGS={}; var d=DATA[who]; HIPS=d[1]
		for s in d[0]: LEGS[s]=d[0][s] if d[0][s] is Array else d[0]["L"+s.substr(1)]
		for q in m.find_children("*","MeshInstance3D",true,false): P[String(q.name)]=NodePath(String(m.get_path_to(q)))
		var lib=AnimationLibrary.new()
		for c in d[2]: lib.add_animation(c[0],make(c[1],c[2],c[3],c[4]==1))
		print("SAVE ",who," ",P.keys()," ",ResourceSaver.save(lib,"res://assets/models/monsters/%s_moves.res"%who)); m.free()
	quit()
