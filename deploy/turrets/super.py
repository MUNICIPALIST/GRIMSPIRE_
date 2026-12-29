"""Супер-башни: Аннигилятор, Громовержец, Орбитальный маяк. Инструменты — ../air/airkit.py.
Запуск: blender -b -P super.py -- <папка моделей> [снимок.jpg]
Размеры настоящие, в метрах. Узлы те же, что у обычных башен: Yaw (вбок), Pitch (вверх-вниз),
Recoil (откат), Muzzle (откуда луч), Coil1..5 (заряд), L2 и L3 (детали уровней).
Halo* крутит скрипт. Muzzle и ось Pitch не двигать: от них сервер считает выстрел."""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'air')); sys.dont_write_bytecode = True
from airkit import *
S = (-1, 1); C, N_ = math.cos, math.sin; TAU = math.tau
OUT = A[0]; SHOT = A[1] if len(A) > 1 else ''
AXIS = 1.736; DECK = .78   # высота оси Pitch и погона

def node(name, par=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(o); return hang(o, par, at)
def hang(o, par, at=(0, 0, 0)):
    o.parent = par; o.location = G2B @ Vector(at); return o
def ring(p, r, inner, h, at, mat='plate', rot=(0, 0, 0), seg=32): tube(p, r, inner, h, at, mat, rot, seg)
def lathe(p, prof, at=(0, 0, 0), mat='plate', rot=(0, 0, 0), seg=32):
    """Тело вращения вокруг y: prof — (радиус, высота)."""
    b = bmesh.new(); R = [[b.verts.new((r * C(TAU * i / seg), r * N_(TAU * i / seg), y)) for i in range(seg)] if r > 1e-4 else [b.verts.new((0, 0, y))] for r, y in prof]
    for u, v in zip(R, R[1:]):
        for i in range(seg):
            q = [u[i % len(u)], u[(i + 1) % len(u)], v[(i + 1) % len(v)], v[i % len(v)]]; q = list(dict.fromkeys(q))
            if len(q) > 2: b.faces.new(q)
    bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
    for f in b.faces: f.smooth = True
    p._add(b, mat, at, rot)
def around(n, off=0.): return [(TAU * i / n + off, -math.degrees(TAU * i / n + off)) for i in range(n)]
def out(t, r, y): return (C(t) * r, y, N_(t) * r)
def octo(r, y, k=1.): return [(C(TAU * (i + .5) / 8) * r, y, N_(TAU * (i + .5) / 8) * r * k) for i in range(8)]

def base(feet):
    """Общее основание: гранёный постамент на лапах, погон с огнями."""
    p = Part('Base')
    p.loft([octo(1.3, .0), octo(1.3, .14), octo(1.16, .24)], 'dark', .02)
    p.loft([octo(1.12, .2), octo(1.02, .56), octo(.9, .66)], 'plate', .03)
    ring(p, .93, .7, .1, (0, .69, 0), 'dark'); ring(p, .86, .76, .05, (0, .75, 0), 'glow')
    for t, a in around(8, TAU / 16):
        p.box((.05, .22, .5), out(t, 1.02, .42), 'dark', (0, a, 12), .01)
        p.box((.03, .05, .26), out(t, 1.06, .44), 'glow' if feet != 8 else 'trim', (0, a, 12), 0)
    for t, a in around(feet, TAU / feet / 2):
        # лапа: балка, плита и болты
        p.loft([[(C(t) * r - N_(t) * w, y, N_(t) * r + C(t) * w) for w, y in ((-.15, lo), (.15, lo), (.13, hi), (-.13, hi))] for r, lo, hi in ((.85, .1, .58), (1.12, .04, .42), (1.4, .02, .16))], 'plate', .02)
        p.box((.34, .07, .46), out(t, 1.27, .035), 'dark', (0, a, 0), .015)
        for s in S: p.cyl(.035, .06, (C(t) * 1.36 - N_(t) * .17 * s, .08, N_(t) * 1.36 + C(t) * .17 * s), 'trim', seg=8, bevel=0)
    return p.done()
def start():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    m = node('Model'); yaw = node('Yaw', m, (0, DECK, 0)); pit = node('Pitch', yaw, (0, AXIS - DECK, 0)); rec = node('Recoil', pit)
    return m, yaw, pit, rec
def finish(name, views):
    if SHOT: render(SHOT.replace('.jpg', '_' + name + '.jpg'), views, (900, 900), 42)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', export_format='GLB', export_apply=True, export_yup=True, export_tangents=False)
    print('БАШНЯ', name, sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == 'MESH' for p in o.data.polygons), 'треугольников')

# ================= АННИГИЛЯТОР: раскрытые челюсти, между ними пять колец =================
m, yaw, pit, rec = start(); hang(base(4), m)
p = Part('YawMesh')
p.cyl(.78, .16, (0, .07, 0), 'dark', seg=32); p.loft([octo(.74, .13), octo(.7, .3), octo(.5, .38)], 'plate', .02)
for s in S:
    # щёки станка с цапфами
    p.loft([[(s * .56, .2, .5), (s * .56, .2, -.42), (s * .56, .95, -.3), (s * .56, 1.28, -.02), (s * .56, 1.28, .26), (s * .56, .8, .56)], [(s * .74, .2, .5), (s * .74, .2, -.42), (s * .74, .95, -.3), (s * .74, 1.28, -.02), (s * .74, 1.28, .26), (s * .74, .8, .56)]], 'plate', .025)
    p.cyl(.27, .1, (s * .77, .956, 0), 'dark', (0, 0, 90), 24); ring(p, .2, .13, .05, (s * .835, .956, 0), 'glow', (0, 0, 90), 24); p.cyl(.09, .07, (s * .84, .956, 0), 'trim', (0, 0, 90), 14)
    p.slab([(s * .77, .28, .4), (s * .77, .28, -.34), (s * .77, .62, -.28), (s * .77, .62, .46)], .05, 'dark', .01)
    for i in range(4): p.box((.03, .05, .13), (s * .8, .45, -.2 + i * .18), 'trim', bevel=0)
    # накопители сзади
    p.cyl(.19, .78, (s * .4, .52, .72), 'dark', seg=20); ring(p, .215, .17, .09, (s * .4, .3, .72), 'plate', seg=20); ring(p, .215, .17, .09, (s * .4, .74, .72), 'plate', seg=20); ring(p, .2, .17, .12, (s * .4, .52, .72), 'glow', seg=20)
p.box((.7, .5, .18), (0, .45, .62), 'plate', bevel=.03)
hang(p.done(), yaw)
p = Part('Body')
p.loft([oct(-.62, .0, .3, .3), oct(-.4, .02, .46, .42), oct(.42, .02, .46, .42), oct(.86, .02, .34, .34), oct(1.12, .0, .24, .24)])
ring(p, .3, .16, .12, (0, 0, 1.14), 'dark', (90, 0, 0), 24); p.cyl(.17, .06, (0, 0, 1.15), 'glow', (90, 0, 0), 20, bevel=0)
for i in range(5): p.box((1.0, .05, .05), (0, .0, .0 + i * .11), 'dark', bevel=0)
for s in S:
    p.slab([(s * .5, .28, -.3), (s * .5, -.2, -.3), (s * .5, -.2, .34), (s * .5, .28, .46)], .07); p.box((.03, .06, .5), (s * .545, .1, .06), 'glow', bevel=0)
p.slab([(-.3, .47, -.34), (.3, .47, -.34), (.24, .47, .7), (-.24, .47, .7)], .07); p.slab([(-.06, .52, -.3), (.06, .52, -.3), (.06, .52, .62), (-.06, .52, .62)], .03, 'trim', 0)
hang(p.done(), pit)
p = Part('Jaws')
for s in S:
    # челюсти: клинья сверху и снизу, внутри по рельсу
    y = lambda v: s * v
    p.loft([[(-.24, y(.26), -.5), (.24, y(.26), -.5), (.28, y(.38), -.5), (.18, y(.56), -.5), (-.18, y(.56), -.5), (-.28, y(.38), -.5)],
            [(-.2, y(.3), -1.5), (.2, y(.3), -1.5), (.25, y(.4), -1.5), (.15, y(.55), -1.5), (-.15, y(.55), -1.5), (-.25, y(.4), -1.5)],
            [(-.14, y(.28), -2.7), (.14, y(.28), -2.7), (.17, y(.36), -2.7), (.1, y(.44), -2.7), (-.1, y(.44), -2.7), (-.17, y(.36), -2.7)],
            [(-.05, y(.13), -3.36), (.05, y(.13), -3.36), (.06, y(.16), -3.36), (.04, y(.2), -3.36), (-.04, y(.2), -3.36), (-.06, y(.16), -3.36)]], 'plate', .02)
    p.box((.12, .05, 2.1), (0, y(.255), -1.6), 'dark', bevel=.01); p.box((.05, .03, 2.0), (0, y(.225), -1.62), 'glow', bevel=0)
    for z in (-.95, -1.6, -2.2): p.box((.44 + z * .06, .14, .12), (0, y(.5 + (z + .95) * .06), z), 'dark', bevel=.02)
    p.box((.2, .03, .42), (0, y(.58), -1.26), 'trim', bevel=0)
    for q in S: p.slab([(q * .3, y(.12), -.45), (q * .3, y(.44), -.45), (q * .27, y(.42), -1.05), (q * .27, y(.2), -.85)], .05, 'dark', .01)
p.cyl(.15, .5, (0, 0, -.55), 'dark', (90, 0, 0), 20); lathe(p, [(0, -.3), (.075, -.1), (.075, .1), (0, .3)], (0, 0, -2.95), 'glow', (90, 0, 0), 8)
hang(p.done(), rec)
for i in range(5):
    c = Part('Coil%d' % (i + 1)); z = -.92 - i * .42; r = .235 - i * .012
    ring(c, r, r - .05, .05, (0, 0, z), 'glow', (90, 0, 0), 28); ring(c, r + .02, r - .03, .07, (0, 0, z + .065), 'dark', (90, 0, 0), 28)
    for s in S: c.box((.06, .1, .12), (s * r, 0, z + .03), 'dark', bevel=.01)
    hang(c.done(), rec)
p = Part('L2')
for s in S:
    p.slab([(s * .62, .5, -.42), (s * .66, -.3, -.42), (s * .56, -.22, -1.45), (s * .5, .36, -1.45)], .07); p.slab([(s * .665, .34, -.5), (s * .69, .16, -.5), (s * .605, .1, -1.3), (s * .58, .24, -1.3)], .03, 'trim', 0)
    p.box((.2, .1, .1), (s * .5, .1, -.5), 'dark', bevel=.01); p.box((.26, .08, .08), (s * .42, .05, -1.25), 'dark', bevel=.01)
hang(p.done(), pit)
p = Part('L3')
for s in S:
    # радиаторы по бокам: середина свободна, чтобы не закрывать обзор тому, кто за башней
    for i in range(4): p.slab([(s * (.24 + i * .09), .44 - i * .05, .1), (s * (.3 + i * .12), .74 - i * .08, .2), (s * (.3 + i * .12), .74 - i * .08, .72), (s * (.24 + i * .09), .44 - i * .05, .84)], .035, 'dark', 0)
    p.box((.4, .05, .1), (s * .47, .52, .44), 'glow', (0, 0, s * -24), 0)
    for z in (.34, .54): p.box((.44, .09, .06), (s * .47, .52, z), 'plate', (0, 0, s * -24), .01)
hang(p.done(), pit)
node('Eject', pit, (.3, -.05, -.1)); node('Muzzle', pit, (0, 0, -3.43))
finish('doom', [((5.2, 3.2, -4.6), (0, 1.35, -.7)), ((-4.5, 3.0, 4.4), (0, 1.3, 0))])

# ================= ГРОМОВЕРЖЕЦ: мачта с изоляторами, три когтя держат шар =================
m, yaw, pit, rec = start(); hang(base(3), m)
p = Part('YawMesh')
p.cyl(.8, .16, (0, .07, 0), 'dark', seg=32); lathe(p, [(.74, .14), (.66, .3), (.42, .5), (.36, .66), (.36, .9)], (0, 0, 0), 'plate')
for t, a in around(3):
    p.cyl(.15, .62, out(t, .58, .44), 'dark', seg=18); ring(p, .18, .13, .07, out(t, .58, .3), 'trim', seg=18); ring(p, .18, .13, .07, out(t, .58, .56), 'trim', seg=18); lathe(p, [(.13, 0), (.13, .06), (.06, .16), (0, .18)], out(t, .58, .74), 'glow', seg=16)
hang(p.done(), yaw)
p = Part('Body')
p.cyl(.2, 1.5, (0, .5, 0), 'dark', seg=20)
for i in range(6):
    y = -.12 + i * .2; r = .46 - i * .035; lathe(p, [(.18, y - .06), (r - .06, y - .045), (r, y), (r - .06, y + .035), (.18, y + .07)], (0, 0, 0), 'plate' if i % 2 else 'dark')
    ring(p, r + .012, r - .03, .02, (0, y, 0), 'trim')
lathe(p, [(.24, 1.08), (.33, 1.16), (.33, 1.22), (.2, 1.28)], (0, 0, 0), 'plate')
for t, a in around(3, TAU / 6):
    # коготь: нога от погона, колено, остриё над шаром
    path = [(.62, -.62, .13, .2), (.86, .1, .12, .17), (.92, .75, .1, .15), (.8, 1.45, .085, .12), (.5, 2.0, .05, .07), (.3, 2.2, .015, .02)]; R = []
    for k, (r, y, w, d) in enumerate(path):
        a0 = path[max(k - 1, 0)]; a1 = path[min(k + 1, 5)]; T = Vector((a1[0] - a0[0], a1[1] - a0[1])).normalized(); q = (T.y, -T.x)
        R.append([(C(t) * (r + q[0] * v) - N_(t) * u, y + q[1] * v, N_(t) * (r + q[0] * v) + C(t) * u) for u, v in ((-w, -d * .5), (w, -d * .5), (w * .8, d * .3), (w * .4, d * .7), (-w * .4, d * .7), (-w * .8, d * .3))])
    p.loft(R, 'plate', .015)
    p.slab([(C(t) * 1.0 - N_(t) * q, y, N_(t) * 1.0 + C(t) * q) for q, y in ((-.05, .15), (.05, .15), (.05, .85), (-.05, .85))], .06, 'trim', 0)
    p.box((.36, .06, .08), out(t, .7, .5), 'dark', (0, a, 0), .01); p.box((.1, .16, .2), out(t, .9, .42), 'dark', (0, a, 0), .02)
    for y in (1.0, 1.2): p.box((.03, .09, .12), out(t, .84 - (y - 1) * .15, y), 'glow', (0, a, 0), 0)
hang(p.done(), pit)
p = Part('Orb'); b = bmesh.new(); bmesh.ops.create_icosphere(b, subdivisions=3, radius=.27)
for f in b.faces: f.smooth = True
p._add(b, 'glow', (0, 1.61, 0), (0, 0, 0)); hang(p.done(), rec)
for i, (r, tilt) in enumerate(((.47, 24), (.6, -32))):
    o = Part('Halo%d' % (i + 1)); ring(o, r, r - .045, .06, (0, 0, 0), 'dark', (tilt, 0, 0), 40); ring(o, r + .012, r - .01, .025, (0, 0, 0), 'glow', (tilt, 0, 0), 40)
    for t, a in around(4): 
        q = Euler((math.radians(tilt), 0, 0)).to_matrix() @ Vector(out(t, r - .02, 0)); o.box((.12, .1, .12), q, 'plate', (tilt, 0, 0), .02)
    hang(o.done(), pit, (0, 1.61, 0))
p = Part('L2')
for t, a in around(3):
    p.cyl(.05, .75, out(t, .74, .02), 'dark', seg=12)
    for i in range(4): lathe(p, [(.05, -.03), (.14, 0), (.05, .03)], out(t, .74, -.1 + i * .12), 'plate', seg=16)
    lathe(p, [(0, -.1), (.1, 0), (0, .1)], out(t, .74, .46), 'glow', seg=12)
hang(p.done(), pit)
p = Part('L3'); ring(p, 1.02, .93, .09, (0, 1.12, 0), 'dark', seg=48); ring(p, 1.035, 1.0, .03, (0, 1.12, 0), 'glow', seg=48)
for t, a in around(9, TAU / 12): p.box((.16, .16, .12), out(t, .98, 1.12), 'plate', (0, a, 0), .02); p.box((.03, .3, .03), out(t, 1.04, 1.3), 'dark', (0, a, -8), 0)
hang(p.done(), pit)
node('Eject', pit, (.3, -.05, -.1)); node('Muzzle', pit, (0, 1.61, 0))
finish('storm', [((4.4, 3.2, -4.6), (0, 1.75, 0)), ((-4.2, 5.4, 3.6), (0, 1.7, 0))])

# ================= ОРБИТАЛЬНЫЙ МАЯК: тарелка в вилке, прожектор в фокусе =================
m, yaw, pit, rec = start(); hang(base(6), m)
p = Part('YawMesh')
p.cyl(.8, .16, (0, .07, 0), 'dark', seg=32); p.loft([octo(.76, .13), octo(.72, .32), octo(.5, .44)], 'plate', .02)
for s in S:
    p.loft([[(s * a0, y, z0), (s * a1, y, z0), (s * a1, y, z1), (s * a0, y, z1)] for a0, a1, y, z0, z1 in ((.34, .62, .3, -.34, .34), (.54, .74, .62, -.28, .28), (.62, .8, .96, -.2, .2), (.64, .78, 1.12, -.12, .12))], 'plate', .02)
    p.cyl(.2, .08, (s * .82, .956, 0), 'dark', (0, 0, 90), 22); p.cyl(.1, .05, (s * .87, .956, 0), 'glow', (0, 0, 90), 16, bevel=0)
    p.slab([(s * .7, .45, -.2), (s * .7, .45, .2), (s * .81, .82, .14), (s * .81, .82, -.14)], .04, 'trim', 0)
    # шкафы связи
    p.box((.34, .5, .36), (s * .4, .52, .62), 'dark', bevel=.03)
    for i in range(3): p.box((.22, .03, .02), (s * .4, .42 + i * .11, .81), 'glow', bevel=0)
hang(p.done(), yaw)
p = Part('Body')
# чаша смотрит в -z: снаружи броня, внутри тёмные лепестки
prof = [(.2, .12), (.55, .03), (.85, -.12), (1.08, -.32), (1.2, -.5)]
lathe(p, [(.2, .22)] + [(r + .02, -z + .0) if 0 else (r + .03, z + .08) for r, z in prof[1:]] + [(1.24, -.5)], (0, 0, 0), 'plate', (90, 0, 0), 24)
lathe(p, [(0, .1)] + prof, (0, 0, 0), 'dark', (90, 0, 0), 24)
ring(p, 1.27, 1.17, .08, (0, 0, -.5), 'trim', (90, 0, 0), 24); ring(p, .78, .72, .03, (0, 0, -.1), 'glow', (90, 0, 0), 40)
for t, a in around(12):
    d = Vector((C(t), N_(t), 0)); q = Vector((-N_(t), C(t), 0)); Z = Vector((0, 0, 1))
    # рёбра снаружи и накладки внутри
    p.slab([d * .3 + Z * .3, d * .62 + Z * .3, d * 1.18 - Z * .3, d * 1.18 - Z * .42, d * .6 + Z * .06], .05, 'dark', 0)
    if len(prof): p.slab([d * .5 + q * .09 + Z * .02, d * .5 - q * .09 + Z * .02, d * 1.02 - q * .2 - Z * .285, d * 1.02 + q * .2 - Z * .285], .025, 'plate', 0)
p.cyl(.36, .34, (0, 0, .3), 'plate', (90, 0, 0), 24); p.cyl(.28, .3, (0, 0, .58), 'dark', (90, 0, 0), 24); ring(p, .31, .26, .06, (0, 0, .62), 'glow', (90, 0, 0), 24)
for s in S: p.cyl(.13, .5, (s * .5, 0, .14), 'dark', (0, 0, 90), 18)
hang(p.done(), pit)
p = Part('Feed')
for t, a in around(3, TAU / 4):
    d = Vector((C(t), N_(t), 0)); q = Vector((-N_(t), C(t), 0)) * .03; p.loft([[d * 1.12 - Vector((0, 0, .46)) + q, d * 1.12 - Vector((0, 0, .46)) - q, d * 1.04 - Vector((0, 0, .5)) - q, d * 1.04 - Vector((0, 0, .5)) + q], [d * .2 - Vector((0, 0, 1.5)) + q, d * .2 - Vector((0, 0, 1.5)) - q, d * .12 - Vector((0, 0, 1.5)) - q, d * .12 - Vector((0, 0, 1.5)) + q]], 'plate', 0)
p.cyl(.2, .3, (0, 0, -1.55), 'plate', (90, 0, 0), 20); ring(p, .23, .17, .07, (0, 0, -1.6), 'trim', (90, 0, 0), 20); p.cyl(.12, .3, (0, 0, -1.8), 'dark', (90, 0, 0), 16, r2=.07); lathe(p, [(0, -.22), (.1, -.05), (.1, .05), (0, .16)], (0, 0, -2.05), 'glow', (90, 0, 0), 8)
p.cyl(.05, 1.4, (0, 0, -.75), 'glow', (90, 0, 0), 12, bevel=0)
hang(p.done(), rec)
o = Part('HaloZ'); ring(o, .5, .44, .06, (0, 0, 0), 'dark', (90, 0, 0), 36); ring(o, .515, .49, .025, (0, 0, 0), 'glow', (90, 0, 0), 36)
for t, a in around(3): d = Vector((C(t), N_(t), 0)); o.box((.16, .12, .16), d * .48, 'plate', (0, 0, math.degrees(t)), .02)
hang(o.done(), pit, (0, 0, -1.2))
p = Part('L2')
for t, a in around(6, TAU / 12):
    # откидные лепестки по краю тарелки
    d = Vector((C(t), N_(t), 0)); q = Vector((-N_(t), C(t), 0)); Z = Vector((0, 0, 1)); p.slab([d * 1.22 + q * .3 - Z * .5, d * 1.22 - q * .3 - Z * .5, d * 1.5 - q * .2 - Z * .85, d * 1.5 + q * .2 - Z * .85], .05); p.slab([d * 1.3 + q * .05 - Z * .62, d * 1.3 - q * .05 - Z * .62, d * 1.46 - q * .04 - Z * .82, d * 1.46 + q * .04 - Z * .82], .03 + .04, 'glow', 0)
hang(p.done(), pit)
p = Part('L3')
for s in S:
    p.cyl(.16, .34, (s * .34, .3, .52), 'plate', (90, 0, 0), 18); p.cyl(.11, .1, (s * .34, .3, .72), 'glow', (90, 0, 0), 16, bevel=0); p.cyl(.16, .34, (s * .34, -.3, .52), 'plate', (90, 0, 0), 18); p.cyl(.11, .1, (s * .34, -.3, .72), 'glow', (90, 0, 0), 16, bevel=0)
ring(p, .62, .56, .08, (0, 0, .4), 'trim', (90, 0, 0), 32)
hang(p.done(), pit)
node('Eject', pit, (.3, -.05, -.1)); node('Muzzle', pit, (0, 0, -2.27)); 
if SHOT: pit.rotation_euler = (1.25, 0, 0)
bpy.context.view_layer.update()
finish('orbital', [((4.6, 3.6, -5.2), (0, 1.9, 0)), ((-4.4, 2.6, 4.4), (0, 1.9, 0))])
