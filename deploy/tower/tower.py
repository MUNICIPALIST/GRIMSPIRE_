"""Командная вышка базы: пять уровней, стеклянная рубка и орудия.
Запуск: blender -b -P deploy/tower/tower.py -- assets/models/center_base/command.glb
Координаты как в Godot. Нос смотрит в -z. L1..L5 стоят на земле, рубка (Shell, Frame,
Glass, Guns, Table, Mast, Crown, Halo) слеплена от своего пола: y = 0 — пол рубки."""
import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'air'))
from airkit import *
g = bpy.data.materials.new('glass'); MATS['glass'] = g; ORDER.append('glass')
OUT = A[-1]; S = (-1, 1); T = math.tau; Q = T / 8

def ring(r, y, n, turn=0): return [(r * math.sin(T * i / n + turn), y, r * math.cos(T * i / n + turn)) for i in range(n)]
def lathe(p, prof, n=8, mat='plate', turn=None, bevel=.04): p.loft([ring(r, y, n, (math.pi / n if turn is None else turn)) for r, y in prof], mat, bevel)
def shell(p, prof, n, mat, turn=None):      # тонкая стенка без крышек
    t = math.pi / n if turn is None else turn; b = bmesh.new(); L = [[b.verts.new(G2B @ Vector(q)) for q in ring(r, y, n, t)] for r, y in prof]
    for i in range(len(L) - 1):
        for j in range(n): b.faces.new((L[i][j], L[i][(j + 1) % n], L[i + 1][(j + 1) % n], L[i + 1][j]))
    p._raw(b, mat)
def beam(p, a, b, w, mat='dark', h=None):
    a, b = Vector(a), Vector(b); d = b - a; e = (G2B @ d).to_track_quat('Z', 'Y').to_matrix().to_4x4(); e.translation = G2B @ ((a + b) / 2)
    m = bmesh.new(); bmesh.ops.create_cube(m, size=1); bmesh.ops.scale(m, vec=(w, h or w, d.length), verts=m.verts[:]); bmesh.ops.transform(m, matrix=e, verts=m.verts[:]); p._raw(m, mat)
def pipe(p, a, b, r, mat='dark', seg=10):
    a, b = Vector(a), Vector(b); d = b - a; e = (G2B @ d).to_track_quat('Z', 'Y').to_matrix().to_4x4(); e.translation = G2B @ ((a + b) / 2)
    m = bmesh.new(); bmesh.ops.create_cone(m, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=d.length)
    for f in m.faces: f.smooth = len(f.verts) == 4
    bmesh.ops.transform(m, matrix=e, verts=m.verts[:]); p._raw(m, mat)
def at(r, y, a, side=0.0): return (r * math.sin(a) + side * math.cos(a), y, r * math.cos(a) - side * math.sin(a))
def fin(p, a, pts, w, mat='plate', bevel=.04, side=0.0):
    p.loft([[at(r, y, a, side + w / 2) for r, y in pts], [at(r, y, a, side - w / 2) for r, y in pts]], mat, bevel)
def panel(p, r, y, a, w, h, d=.1, mat='dark', lean=0.0, side=0.0, bevel=.03):   # щиток на грани: lean — наклон назад
    p.box((w, h, d), at(r, y, a, side), mat, rot=(-lean, math.degrees(a), 0), bevel=bevel)
def face(prof, y):     # радиус грани восьмиугольника на высоте y
    for (r0, y0), (r1, y1) in zip(prof, prof[1:]):
        if y0 <= y <= y1: return (r0 + (r1 - r0) * (y - y0) / max(y1 - y0, 1e-6)) * math.cos(math.pi / 8)
    return prof[-1][0]
def louver(p, r, y, a, w, n, step=.13, lean=0.0, side=0.0):
    panel(p, r - .02, y + step * (n - 1) / 2, a, w + .12, step * n + .1, .08, 'dark', lean, side)
    for k in range(n): p.box((w, .035, .1), at(r + .035, y + step * k, a, side), 'plate', rot=(28, math.degrees(a), 0), bevel=0)

# --- L1: подножие и ствол ---
L1 = Part('L1')
foot = [(3.5, -.3), (3.4, .4), (3.2, .55), (2.95, 2.0), (2.6, 2.3), (2.25, 2.4)]
shaft = [(2.3, 2.3), (2.02, 4.1), (1.86, 7.2), (1.98, 8.3)]
lathe(L1, foot); lathe(L1, shaft)
lathe(L1, [(2.5, 2.36), (2.5, 2.62), (2.3, 2.75)], mat='dark')
for i in range(8):
    a = Q * i; v = a + Q / 2
    fin(L1, v, [(3.0, 0), (3.62, 0), (3.5, .8), (3.12, 2.15), (2.5, 2.5), (2.4, 2.1)], .3)
    fin(L1, v, [(1.8, 2.4), (2.5, 2.6), (2.2, 4.2), (2.02, 7.2), (2.12, 8.25), (1.7, 8.25)], .16, 'dark', .02)
    panel(L1, face(foot, 1.3) + .01, 1.3, a, 1.35, .95, .1, 'plate' if i % 2 else 'dark', 9)
    if i % 2 == 0:
        beam(L1, at(face(shaft, 3.0) + .03, 3.0, a, .28), at(face(shaft, 6.5) + .03, 6.5, a, .28), .05, 'glow')
        beam(L1, at(face(shaft, 3.0) + .03, 3.0, a, -.28), at(face(shaft, 6.5) + .03, 6.5, a, -.28), .05, 'glow')
        louver(L1, face(shaft, 6.0) + .02, 5.1, a, .3, 6, .16, 2)
        panel(L1, face(foot, 1.3) + .07, 1.62, a, 1.0, .05, .05, 'glow', 9, bevel=0)
    else:
        panel(L1, face(shaft, 3.7) + .02, 3.7, a, .8, 1.0, .1, 'plate', 5); panel(L1, face(shaft, 5.4) + .02, 5.6, a, .7, 1.5, .09, 'plate', 3)
        panel(L1, face(shaft, 3.7) + .08, 3.7, a, .4, .07, .05, 'trim', 5, bevel=0); L1.bolts([at(face(shaft, 5.4) + .09, 5.6 + q * .6, a, s * .26) for q in S for s in S], .035, 'dark', (90, math.degrees(a), 0))
        louver(L1, face(foot, 1.3) + .07, 1.0, a, .9, 4, .15, 9)
for y in (4.45, 6.55): lathe(L1, [(2.12 if y < 5 else 2.0, y), (2.12 if y < 5 else 2.0, y + .16)], mat='dark', bevel=.02)
pipe(L1, at(2.15, 2.5, .2), at(1.98, 8.0, .2), .06); pipe(L1, at(2.15, 2.5, .2 + T / 2), at(1.98, 8.0, .2 + T / 2), .06)
L1.done()
# Верх, пока рубки нет: крыша с маяком.
C = Part('Cap'); lathe(C, [(1.95, 8.2), (2.45, 8.45), (2.5, 8.62), (1.5, 8.95), (.6, 9.1)]); shell(C, [(2.52, 8.47), (2.55, 8.6)], 8, 'glow')
C.cyl(.32, .5, (0, 9.3, 0), 'dark'); C.cyl(.2, .34, (0, 9.6, 0), 'glow'); [beam(C, at(1.5, 8.9, Q * i + .3), at(1.55, 10.2 + .2 * (i % 2), Q * i + .3), .045) for i in range(0, 8, 2)]; C.done()
for i, (y, r) in enumerate(((3.5, 2.75), (7.55, 2.42), (6.95, 2.42))):   # кольца датчиков едут вокруг ствола
    R = Part('Ring%d' % (i + 1)); tube(R, r, r - .16, .2, (0, y, 0), 'plate', seg=32); tube(R, r + .015, r - .1, .05, (0, y, 0), 'glow', seg=32)
    for k in range(3): a = T * k / 3 + i; R.box((.55, .34, .24), at(r, y, a), 'dark', rot=(0, math.degrees(a), 0), bevel=.05); R.box((.3, .06, .05), at(r + .13, y + .06, a), 'glow', rot=(0, math.degrees(a), 0), bevel=0)
    R.done()

# --- L2: броневой пояс, на нём гнёзда для башен игрока ---
L2 = Part('L2')
belt = [(4.62, -.3), (4.5, .45), (4.28, .6), (4.02, 1.75), (3.7, 2.15), (2.9, 2.32)]
lathe(L2, belt)
for i in range(8):
    a = Q * i; v = a + Q / 2
    fin(L2, v, [(3.9, 0), (4.8, 0), (4.72, .9), (4.25, 2.15), (3.4, 2.55), (3.2, 2.0)], .38)
    beam(L2, at(4.62, 1.35, v), at(4.36, 1.98, v), .1, 'glow', .06)
    if i % 2 == 0:       # опора гнезда
        fin(L2, a, [(3.4, .2), (4.75, .2), (4.85, 1.0), (4.4, 2.0), (3.4, 2.2)], .9, 'dark'); [fin(L2, a, [(3.4, .1), (4.62, .1), (4.72, .8), (4.5, 1.5), (3.5, 2.3)], .14, side=s * .62) for s in S]
    else:
        panel(L2, face(belt, 1.2) + .01, 1.2, a, 1.7, .9, .12, 'plate', 12); louver(L2, face(belt, 1.2) + .08, .92, a, .95, 5, .13, 12)
        [panel(L2, face(belt, 1.2) + .09, 1.2, a, .1, .6, .05, 'trim', 12, s * .68, 0) for s in S]
    pipe(L2, at(3.3, 2.2, v - .16), at(2.1, 3.9, v - .16), .075); pipe(L2, at(3.3, 2.2, v + .16), at(2.1, 3.9, v + .16), .055)
shell(L2, [(4.53, .47), (4.33, .6)], 8, 'glow'); L2.done()

# --- L3: четыре пилона с пулемётами (верх 5.4, радиус 4.85) ---
L3 = Part('L3')
for i in range(4):
    a = Q * (2 * i + 1)
    def sec(r, y, w, d): return [at(r - d / 2, y, a, -w / 2), at(r - d / 2, y, a, w / 2), at(r + d / 2, y, a, w / 2 * .72), at(r + d / 2, y, a, -w / 2 * .72)]
    L3.loft([sec(4.75, -.3, 1.9, 1.9), sec(4.7, .7, 1.8, 1.8), sec(4.62, 2.6, 1.25, 1.3), sec(4.72, 4.5, 1.15, 1.2), sec(4.85, 5.0, 1.6, 1.6), sec(4.85, 5.25, 1.7, 1.7)], 'plate', .05)
    L3.cyl(.92, .16, at(4.85, 5.33, a), 'dark', seg=20); L3.cyl(.98, .05, at(4.85, 5.2, a), 'glow', seg=20, bevel=0)
    panel(L3, 5.66, 1.1, a, .8, 1.5, .1, 'dark', 3); panel(L3, 5.7, 1.0, a, .6, 1.2, .1, 'plate', 3); panel(L3, 5.7, 1.92, a, .6, .06, .06, 'glow', 3, bevel=0)
    beam(L3, at(5.3, 2.7, a), at(5.34, 4.4, a), .1, 'glow', .05)
    for s in S:
        beam(L3, at(4.3, 2.4, a, s * .72), at(4.5, 4.9, a, s * .68), .12); beam(L3, at(4.2, 4.6, a, s * .4), at(1.7, 4.95, a, s * .4), .16, 'plate', .3); pipe(L3, at(4.3, 4.2, a, s * .22), at(1.8, 4.0, a, s * .22), .07)
    beam(L3, at(4.5, 5.1, a), at(1.8, 5.12, a), 1.0, 'dark', .08); [beam(L3, at(4.3, y, a), at(1.8, 4.85, a), .13) for y in (2.9,)]
L3.done()

# --- L4: ствол вырастает, лазеры и ракеты на кронштейнах (верх 10, радиус 4.9) ---
L4 = Part('L4')
up = [(1.98, 8.2), (2.2, 8.5), (2.2, 8.75), (1.92, 9.1), (1.82, 11.4), (2.1, 12.4)]
lathe(L4, up); shell(L4, [(2.23, 8.55), (2.23, 8.7)], 8, 'glow')
for i in range(4):
    a = Q * 2 * i; d = a + Q
    fin(L4, a, [(1.6, 8.5), (3.0, 9.0), (4.6, 9.35), (5.6, 9.5), (5.6, 9.8), (1.6, 9.8)], .7); [fin(L4, a, [(1.6, 7.7), (2.1, 7.9), (4.7, 9.2), (4.4, 9.5), (1.6, 9.2)], .12, 'dark', .02, s * .42) for s in S]
    L4.cyl(1.0, .2, at(4.9, 9.9, a), 'dark', seg=20); L4.cyl(1.05, .05, at(4.9, 9.76, a), 'glow', seg=20, bevel=0); panel(L4, 5.62, 9.65, a, .5, .14, .06, 'trim', bevel=0)
    beam(L4, at(face(up, 9.4) + .03, 9.4, d), at(face(up, 11.2) + .03, 11.2, d), .34, 'dark', .1); beam(L4, at(face(up, 9.4) + .09, 9.5, d), at(face(up, 11.2) + .09, 11.1, d), .06, 'glow', .05)
    [panel(L4, face(up, 10.4) + .03, 10.4, d, .2, 1.5, .08, 'plate', side=s * .42) for s in S]; louver(L4, face(up, 11) + .03, 10.3, a, .7, 7, .15)
for i in range(8): fin(L4, Q * i + Q / 2, [(1.6, 8.9), (2.05, 9.1), (1.98, 11.4), (2.35, 12.5), (1.6, 12.5)], .14, 'dark', .02)
L4.done()

# --- L5: бастионы по углам и летящие контрфорсы ---
L5 = Part('L5')
wall = [(6.5, -.3), (6.4, .5), (6.2, .65), (6.05, 1.1), (5.6, 1.25), (4.0, 1.3)]
lathe(L5, wall); shell(L5, [(6.43, .52), (6.24, .65)], 8, 'glow')
for i in range(8):
    a = Q * i; v = a + Q / 2
    if i % 2:            # бастион с гнездом (r 6.65, y 2.2)
        def sec(r0, r1, y, w0, w1): return [at(r0, y, a, -w0), at(r0, y, a, w0), at(r1, y, a, w1), at(r1, y, a, -w1)]
        L5.loft([sec(4.6, 7.15, -.3, 1.9, 1.35), sec(4.6, 7.05, .6, 1.85, 1.28), sec(4.7, 6.9, .8, 1.7, 1.12), sec(4.8, 6.7, 1.95, 1.45, .9), sec(5.0, 6.4, 2.12, 1.3, .8)], 'plate', .06)
        panel(L5, 6.86, 1.3, a, 1.3, .7, .1, 'dark', 9); panel(L5, 6.93, 1.5, a, .9, .07, .05, 'glow', 9, bevel=0); [panel(L5, 6.93, 1.2, a, .28, .28, .06, 'trim', 9, s * .36) for s in S]
    else:
        panel(L5, face(wall, .9) + .02, .9, a, 2.0, .34, .1, 'dark', 15); [panel(L5, face(wall, .9) + .07, .92, a, .34, .08, .05, 'glow', 15, s * .6, 0) for s in (-1, 0, 1)]
    fin(L5, v, [(5.4, .3), (6.5, .3), (6.35, 1.7), (5.7, 3.3), (3.1, 6.4), (2.0, 6.75), (2.0, 5.9), (2.9, 5.5), (4.9, 2.9), (5.0, 1.0)], .3)
    fin(L5, v, [(5.6, 1.7), (6.02, 1.7), (5.52, 3.0), (3.7, 5.2), (3.45, 5.1), (5.1, 2.9)], .42, 'dark', .02); beam(L5, at(5.77, 3.28, v), at(3.3, 6.22, v), .1, 'glow', .06)
L5.done()

# ================= Рубка: y = 0 — пол =================
N = 16; H = 3.2; R0, R1 = 4.66, 5.7            # стекло наклонено наружу
Sh = Part('Shell')
lathe(Sh, [(1.9, -2.05), (2.25, -1.85), (3.2, -1.3), (4.5, -.62), (4.86, -.36), (4.86, -.1), (4.74, 0)], N, turn=0)
shell(Sh, [(4.885, -.33), (4.885, -.24)], N, 'glow', 0); lathe(Sh, [(2.0, -2.2), (2.45, -2.1), (2.45, -1.95), (2.2, -1.85)], N, 'dark', 0, .02)
for i in range(8):
    a = Q * i + Q / 2; fin(Sh, a, [(2.0, -2.0), (2.5, -2.05), (4.6, -.75), (4.98, -.4), (4.98, -.08), (4.6, -.08), (2.4, -1.5)], .2)
    fin(Sh, Q * i, [(2.2, -1.75), (3.2, -1.36), (4.45, -.72), (4.2, -.6), (2.2, -1.5)], .5, 'dark', .02)
lathe(Sh, [(4.4, .0), (4.36, .025)], N, 'dark', 0, 0); shell(Sh, [(4.42, .03), (4.5, .03)], 32, 'glow', 0); lathe(Sh, [(2.2, .02), (2.14, .05)], 8, 'plate', None, .01); shell(Sh, [(2.22, .055), (2.27, .055)], 8, 'glow')
for i in range(16): beam(Sh, at(2.3, .035, T * i / 16), at(4.34, .035, T * i / 16), .03, 'plate', .02)
b = bmesh.new(); prof = [(4.78, 0), (4.8, .3), (4.6, .3), (4.58, 0)]                       # порожек у стекла
L = [[b.verts.new(G2B @ Vector(q)) for q in ring(r, y, N)] for r, y in prof]
for i in range(4):
    for j in range(N): b.faces.new((L[i][j], L[i][(j + 1) % N], L[(i + 1) % 4][(j + 1) % N], L[(i + 1) % 4][j]))
bmesh.ops.recalc_face_normals(b, faces=b.faces[:]); Sh._raw(b, 'plate')
for i in (1, 3, 5, 7):                                                               # приборы у стоек
    a = Q * i; Sh.box((.95, .55, .32), at(4.3, .28, a), 'dark', rot=(0, math.degrees(a), 0), bevel=.05); Sh.box((1.0, .06, .42), at(4.22, .6, a), 'plate', rot=(24, math.degrees(a), 0), bevel=.02); Sh.box((.8, .02, .28), at(4.205, .638, a), 'glow', rot=(24, math.degrees(a), 0), bevel=0)
lathe(Sh, [(5.86, H), (6.02, H + .08), (6.0, H + .2), (4.7, H + .52), (1.7, H + .72)], N, turn=0); shell(Sh, [(6.035, H + .1), (6.03, H + .17)], N, 'glow', 0)
shell(Sh, [(3.5, H - .012), (3.36, H - .012)], 32, 'glow', 0); lathe(Sh, [(1.5, H - .16), (1.7, H + .02)], 8, 'dark', None, .02); shell(Sh, [(1.2, H - .165), (1.1, H - .165)], 32, 'glow')
for i in range(8): a = Q * i; beam(Sh, at(1.5, H - .03, a), at(5.75, H - .03, a), .16, 'dark', .1); fin(Sh, a, [(1.4, H + .6), (5.9, H + .1), (6.12, H + .1), (6.1, H + .24), (4.7, H + .62), (1.4, H + .84)], .14, 'dark', .02)
for i in range(4):                                                                       # ракетные блоки на крыше
    a = Q * (2 * i + 1); Sh.box((1.3, .5, 1.0), at(3.4, H + .86, a), 'plate', rot=(-14, math.degrees(a), 0), bevel=.06); Sh.box((1.14, .38, .06), at(3.92, H + 1.0, a), 'dark', rot=(-14, math.degrees(a), 0), bevel=0)
    for u in (-.36, 0, .36): Sh.cyl(.13, .08, at(3.95, H + 1.0, a, u), 'glow', (76, math.degrees(a), 0), 10, bevel=0)
    panel(Sh, 3.4, H + .72, a, 1.5, .3, .5, 'dark')
Sh.done()
Fr = Part('Frame')
for i in range(8): beam(Fr, at(R0 + .02, .28, Q * i), at(R1 + .02, H + .03, Q * i), .07, 'dark', .11)
Fr.done()
Gl = Part('Glass'); shell(Gl, [(R0, .28), (R0 + (R1 - R0) * .5, (H + .3) / 2), (R1, H + .02)], 48, 'glass', 0); Gl.done()
Gu = Part('Guns'); tube(Gu, 3.75, 3.15, .3, (0, -1.22, 0), 'dark', seg=32); tube(Gu, 3.78, 3.5, .06, (0, -1.22, 0), 'glow', seg=32)
for s in S:
    a = T / 2 + s * .36; f = lambda r, y, u=0: at(r, y, a, u)
    Gu.box((.95, .62, 1.5), f(4.15, -1.12), 'plate', rot=(0, math.degrees(a), 0), bevel=.1, taper=(.8, .85)); Gu.box((.5, .3, .9), f(4.0, -1.5), 'dark', rot=(0, math.degrees(a), 0), bevel=.05); Gu.box((.55, .07, .05), f(4.92, -.95), 'glow', rot=(0, math.degrees(a), 0), bevel=0)
    for u in S: pipe(Gu, f(4.7, -1.05, u * .2), f(5.9, -1.03, u * .2), .075); pipe(Gu, f(4.85, -1.05, u * .2), f(5.2, -1.045, u * .2), .115, 'plate'); pipe(Gu, f(5.62, -1.035, u * .2), f(5.98, -1.03, u * .2), .115, 'plate', 8)
Gu.done()
Ta = Part('Table'); lathe(Ta, [(.62, .04), (.5, .16), (.42, .5), (.7, .74), (.86, .8), (.86, .9), (.8, .92)], 8, 'plate', None, .025); lathe(Ta, [(.76, .915), (.74, .93)], 8, 'dark', None, 0); shell(Ta, [(.875, .82), (.875, .87)], 8, 'glow')
for i in range(8): fin(Ta, Q * i + Q / 2, [(.4, .1), (.66, .06), (.52, .4), (.8, .72), (.6, .72), (.38, .5)], .07, 'dark', .01)
Ta.done()
Ma = Part('Mast'); lathe(Ma, [(1.3, H + .6), (1.1, H + 1.0), (.5, H + 1.12)], 8, 'dark'); beam(Ma, (0, H + 1, 0), (0, H + 1.9, 0), .2, 'plate'); beam(Ma, (0, H + 1.2, 0), (0, H + 2.1, 0), .07); Ma.box((1.7, .4, .12), (0, H + 1.45, -.2), 'plate', bevel=.03); Ma.box((1.4, .05, .05), (0, H + 1.5, -.28), 'glow', bevel=0); Ma.box((.13, .13, .13), (0, H + 2.1, 0), 'glow', bevel=0)
Ma.done()
# Главное орудие на крыше: шар в трёх когтях, середина шара на высоте 6.
Cr = Part('Crown'); lathe(Cr, [(1.75, H + .55), (1.6, H + 1.0), (1.15, H + 1.35), (.9, H + 1.75), (.55, H + 1.9)], 12); shell(Cr, [(1.63, H + .98), (1.55, H + 1.05)], 12, 'glow'); Cr.cyl(.34, .4, (0, 5.2, 0), 'dark')
b = bmesh.new(); bmesh.ops.create_icosphere(b, subdivisions=3, radius=.68); bmesh.ops.translate(b, vec=G2B @ Vector((0, 6, 0)), verts=b.verts[:])
for f in b.faces: f.smooth = True
Cr._raw(b, 'glow')
for i in range(3):
    a = T * i / 3; fin(Cr, a, [(.9, H + 1.2), (1.6, H + 1.0), (1.95, 5.1), (1.85, 6.4), (1.1, 7.6), (.95, 7.55), (1.45, 6.3), (1.45, 5.3), (.8, 4.9)], .3); beam(Cr, at(1.99, 5.15, a), at(1.9, 6.35, a), .08, 'glow'); fin(Cr, a, [(1.3, 5.0), (1.75, 5.1), (1.7, 6.2), (1.5, 6.2), (1.5, 5.4)], .42, 'dark', .02)
Cr.done()
Ha = Part('Halo'); tube(Ha, 1.22, 1.08, .16, (0, 6, 0), 'plate', seg=32); tube(Ha, 1.24, 1.1, .04, (0, 6, 0), 'glow', seg=32); [Ha.box((.3, .3, .24), at(1.16, 6, T * k / 4), 'dark', rot=(0, 90 * k, 0), bevel=.04) for k in range(4)]; Ha.done()
export(OUT)
print('TRIS', {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'})
