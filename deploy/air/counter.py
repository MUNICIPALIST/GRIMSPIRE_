"""Враги-ответы: «Крот», «Перехватчик», «Иссушитель», «Немезида». Инструменты — airkit.py рядом.
Запуск: blender -b -P counter.py -- out.glb [preview.jpg]"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from airkit import *
S = (-1, 1); OUT = []
def at(o, x, y, z): o.location = G2B @ Vector((x, y, z)); OUT.append(o); return o
def xmir(pts, s): return [(s * p[0], p[1], p[2]) for p in pts]

# ---------------- «Крот»: проходческая машина, длина 5.6 м ----------------
m = Part('Mole')
m.loft([oct(-1.9, 1.12, .78, .7, .5), oct(-1.5, 1.12, 1.0, .86, .5), oct(.3, 1.16, 1.06, .9, .45), oct(1.5, 1.08, .95, .78, .45), oct(2.35, .95, .6, .5, .4)])
for z in (-1.2, -.5, .2, .9):                                                      # чешуя: листы внахлёст, как у броненосца
    k = 1.0 - max(z - .3, 0) * .12
    m.loft([oct(z, 1.2, 1.14 * k, .95 * k, .5), oct(z + .52, 1.16, 1.05 * k, .87 * k, .5)], 'plate', .03)
    m.loft([oct(z + .5, 1.15, 1.02 * k, .84 * k, .5), oct(z + .72, 1.15, 1.02 * k, .84 * k, .5)], 'dark', 0)
    m.box((.22, .16, .42), (0, 2.12 * k + .06 * (1 - k), z + .22), 'trim', (8, 0, 0), .03, (.6, .7))
tube(m, 1.0, .78, .34, (0, 1.12, -2.0), 'dark', (90, 0, 0), 24)                     # обойма бура
tube(m, 1.06, .95, .14, (0, 1.12, -1.86), 'trim', (90, 0, 0), 24)
for i in range(8):
    a = i * math.tau / 8 + .2; m.box((.16, .3, .5), (math.cos(a) * 1.0, 1.12 + math.sin(a) * 1.0, -2.0), 'plate', (0, 0, math.degrees(a) - 90), .03)
for s in S:
    # гусеницы и роющие лапы
    m.box((.5, .74, 3.3), (s * 1.28, .42, .25), 'dark', bevel=.16)
    for z in (-1.05, -.4, .25, .9, 1.55): m.cyl(.27, .56, (s * 1.29, .38, z), 'plate', (0, 0, 90), 14)
    m.slab(xmir([(1.6, .84, -1.5), (1.6, .84, 1.9), (1.02, 1.12, 1.7), (1.02, 1.12, -1.4)], s), .07)
    m.slab(xmir([(1.62, .84, -1.5), (1.62, .84, 1.9), (1.66, .5, 1.6), (1.66, .5, -1.2)], s), .05)
    for z in range(9): m.box((.56, .05, .1), (s * 1.29, .8, -1.2 + z * .36), 'dark', bevel=0)
    m.cyl(.24, .5, (s * 1.35, 1.2, -1.45), 'dark', (0, 0, 90), 14)
    m.box((.3, .34, 1.5), (s * 1.62, 1.0, -2.05), 'plate', (-14, s * 6, 0), .06, (.8, .85))
    m.cyl(.055, 1.1, (s * 1.62, 1.24, -1.75), 'dark', (104, s * 6, 0), 10, bevel=0)
    for k in range(4): m.loft([[(s * (1.42 + k * .14) + q[0] * .055, .82 + q[1] * .07, -2.7) for q in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [(s * (1.4 + k * .16) + q[0] * .008, .42 + q[1] * .008, -3.3) for q in ((-1, -1), (1, -1), (1, 1), (-1, 1))]], 'trim', 0)
    m.box((.5, .12, .05), (s * .52, 1.72, -1.72), 'glow', (-30, s * -14, s * 10), 0)  # глаза-щели
    m.slab(xmir([(.2, 1.9, -1.62), (.86, 1.74, -1.62), (.8, 1.96, -1.2), (.2, 2.08, -1.2)], s), .07)
    m.cyl(.15, .9, (s * .5, 1.75, 1.75), 'dark', (-35, 0, 0), 12); m.cyl(.1, .06, (s * .5, 2.12, 1.49), 'glow', (-35, 0, 0), 12, bevel=0)
    for z in (1.0, 1.25, 1.5): m.box((.05, .3, .14), (s * 1.0, 1.35, z), 'glow', (0, 0, 0), 0)
m.box((1.0, .5, .12), (0, .95, 2.36), 'dark'); [m.box((.9, .05, .06), (0, .78 + k * .11, 2.43), 'trim', bevel=0) for k in range(4)]
at(m.done(), 0, 0, 0)
# бур: крутится вокруг z
d = Part('Drill')
R = [(.1, .86), (-.35, .8), (-.95, .52), (-1.5, .24), (-1.85, .03)]
d.loft([[(math.cos(a * math.tau / 20) * r, math.sin(a * math.tau / 20) * r, z) for a in range(20)] for z, r in R], 'dark', 0)
for lead in range(3):                                                             # три спиральных ножа
    n = 34
    for i in range(n):
        f0, f1 = i / n, (i + 1.08) / n; q = []
        for f in (f0, f1):
            z = .02 - f * 1.82; r = .84 * max(1 - f, 0) ** .85 + .02; a = lead * math.tau / 3 + f * 8.4
            for rr, dz in ((r * .9, -.05), (r * 1.2 + .03, 0), (r * .9, .05)): q.append((math.cos(a) * rr, math.sin(a) * rr, z + dz))
        d.loft([q[:3], q[3:]], 'plate' if i % 6 else 'trim', 0)
at(d.done(), 0, 1.12, -2.1)

# ---------------- «Перехватчик»: крылья вперёд, размах 5 м ----------------
w = Part('Interceptor')
w.loft([oct(-3.3, -.05, .04, .03), oct(-2.5, 0, .2, .13), oct(-1.5, .06, .34, .24), oct(-.4, .1, .48, .3), oct(1.0, .1, .5, .28), oct(2.0, .06, .36, .2)])
w.loft([oct(-1.9, .24, .06, .04), oct(-1.4, .36, .16, .1), oct(-.7, .4, .18, .11), oct(-.2, .38, .08, .05)], 'glow', 0)
w.loft([oct(-.3, .42, .13, .08), oct(.8, .5, .11, .12), oct(1.8, .4, .05, .05)], 'plate')
for s in S:
    w.slab(xmir([(.4, .1, -.1), (2.5, .02, -1.55), (2.62, .02, -.95), (.44, .1, 1.45)], s), .09, 'plate', .025)
    w.slab(xmir([(.7, .165, .0), (2.3, .1, -1.1), (2.34, .1, -.95), (.72, .165, .3)], s), .03, 'trim', 0)
    w.slab(xmir([(.75, .15, .75), (2.2, .06, -.52), (2.2, .06, -.36), (.75, .15, 1.0)], s), .06, 'dark', 0)
    w.slab(xmir([(2.52, .02, -1.75), (2.6, .02, -.75), (2.76, .5, -.45), (2.68, .46, -.95)], s), .05)
    w.slab(xmir([(2.52, .0, -1.4), (2.6, .0, -.85), (2.5, -.36, -.6), (2.5, -.3, -.95)], s), .04)
    w.slab(xmir([(.2, .02, -2.45), (1.02, .1, -1.9), (1.02, .1, -1.65), (.28, .06, -1.75)], s), .05)     # переднее оперение
    w.slab(xmir([(.36, .3, 1.0), (.4, .3, 2.05), (.86, 1.24, 2.45), (.8, 1.16, 1.95)], s), .06)          # кили
    w.slab(xmir([(.46, .5, 1.4), (.5, .5, 1.9), (.7, .95, 2.15), (.68, .92, 1.85)], s), .08, 'trim', 0)
    w.loft([oct(-.95, -.06, .17, .2, x=s * .56), oct(.6, .0, .24, .25, x=s * .52), oct(2.1, .04, .22, .22, x=s * .42)], 'plate')
    w.box((.24, .3, .06), (s * .56, -.06, -.97), 'dark', (0, 0, 0), 0)
    tube(w, .25, .17, .5, (s * .42, .05, 2.25), 'dark', (90, 0, 0), 16); w.cyl(.17, .04, (s * .42, .05, 2.1), 'glow', (90, 0, 0), 16, bevel=0)
    for x in (1.15, 1.75):                                                         # ракеты под крылом
        z = -.35 - (x - 1.15) * .7
        w.cyl(.085, 1.35, (s * x, -.2, z), 'plate', (90, 0, 0), 12); w.cyl(0.085, .3, (s * x, -.2, z - .82), 'trim', (-90, 0, 0), 12, r2=.01, bevel=0)
        w.box((.05, .12, .5), (s * x, -.06, z), 'dark', bevel=0); w.box((.34, .02, .2), (s * x, -.2, z + .55), 'dark', bevel=0); w.box((.02, .34, .2), (s * x, -.2, z + .55), 'dark', bevel=0)
    w.box((.16, .04, .06), (s * 2.62, .06, -1.7), 'glow', bevel=0)
w.cyl(.05, 1.0, (.16, -.17, -2.5), 'dark', (90, 0, 0), 10, bevel=0); w.cyl(.05, 1.0, (-.16, -.17, -2.5), 'dark', (90, 0, 0), 10, bevel=0)
at(w.done(), 0, 0, 0)

# ---------------- «Иссушитель»: парящий накопитель с чашей ----------------
p = Part('Siphon')
def ring(y, r, n=10, tw=0): return [(math.cos(i * math.tau / n + tw) * r, y, math.sin(i * math.tau / n + tw) * r) for i in range(n)]
p.loft([ring(.55, .7), ring(.75, 1.35), ring(1.05, 1.6), ring(1.35, 1.35), ring(1.6, .8)])
p.loft([ring(.4, .45), ring(.56, .72)], 'dark', 0); p.loft([ring(.36, .3), ring(.41, .44)], 'glow', 0)
tube(p, 1.66, 1.5, .1, (0, 1.05, 0), 'glow', (0, 0, 0), 30)
for i in range(5):                                                                # пять накопителей по кругу
    a = i * math.tau / 5 + math.pi / 2; c, s = math.cos(a), math.sin(a); g = math.degrees(-a)
    p.box((.62, .5, .74), (c * 1.55, 1.05, s * 1.55), 'plate', (0, g, 0), .08, (.8, .8))
    p.cyl(.23, .95, (c * 1.72, 1.35, s * 1.72), 'dark', (0, 0, 0), 14); p.cyl(.17, 1.05, (c * 1.72, 1.35, s * 1.72), 'glow', (0, 0, 0), 12, bevel=0)
    for y in (.98, 1.22, 1.46, 1.7): tube(p, .27, .17, .07, (c * 1.72, y, s * 1.72), 'plate', (0, 0, 0), 14)
    p.loft([[(c * r + q[0] * .1 * -s, y + q[1] * .1, s * r + q[0] * .1 * c) for q in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for r, y in ((1.3, .8), (1.95, .62), (2.2, .15), (2.12, -.25))], 'plate', .02)
    p.box((.1, .5, .26), (c * 2.12, -.3, s * 2.12), 'trim', (0, g, 0), .02, (.6, .5))
p.cyl(.5, .5, (0, 1.8, 0), 'dark'); p.cyl(.36, .3, (0, 2.1, 0), 'plate')
p.box((.7, .3, .24), (0, 1.36, -1.34), 'plate', (25, 0, 0), .06); p.box((.5, .1, .05), (0, 1.42, -1.47), 'glow', (25, 0, 0), 0)
at(p.done(), 0, 0, 0)
h = Part('Dish')                                                                  # чаша: смотрит в -z
P = [(.34, .3), (.12, .7), (-.18, 1.0), (-.5, 1.2)]
h.loft([[(math.cos(a * math.tau / 24) * r, math.sin(a * math.tau / 24) * r, z) for a in range(24)] for z, r in P + [(z - .06, r - .05) for z, r in P[::-1]]], 'plate', 0)
tube(h, 1.24, 1.14, .1, (0, 0, -.52), 'trim', (90, 0, 0), 24)
for i in range(3):
    a = i * math.tau / 3 + math.pi / 2; x, y = math.cos(a), math.sin(a)
    h.loft([[(x * r + q[0] * .035, y * r + q[1] * .035, z) for q in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for r, z in ((1.1, -.5), (.12, -1.15))], 'dark', 0)
h.cyl(.16, .4, (0, 0, -1.18), 'glow', (90, 0, 0), 14, r2=.05); h.cyl(.3, .4, (0, 0, .42), 'dark', (90, 0, 0), 16); h.box((.5, .5, .5), (0, -.1, .62), 'plate')
at(h.done(), 0, 2.75, 0)

# ---------------- «Немезида»: ядро в трёх бронекольцах ----------------
c = Part('Core')
b = bmesh.new(); bmesh.ops.create_icosphere(b, subdivisions=2, radius=.72)
for f in b.faces: f.material_index = ORDER.index('glow')
me = bpy.data.meshes.new('t'); b.to_mesh(me); b.free(); c.bm.from_mesh(me)
b = bmesh.new(); bmesh.ops.create_icosphere(b, subdivisions=1, radius=.86); fs = [[v.co.copy() for v in f.verts] for f in b.faces]; b.free()
for i, t in enumerate(fs):                                                        # скорлупа из треугольных листов со щелями
    if i % 5 == 2: continue
    mid = sum(t, Vector()) / 3; q = [mid + (v - mid) * .8 for v in t]
    c.slab([tuple(v) for v in q], .1, 'plate' if i % 4 else 'dark', .02)
at(c.done(), 0, 0, 0)
def shell(name, r, wide, n, skip, tooth):
    o = Part(name)
    tube(o, r - .1, r - .2, wide * .45, (0, 0, 0), 'dark', (0, 0, 0), 40)
    tube(o, r - .195, r - .21, wide * .2, (0, 0, 0), 'glow', (0, 0, 0), 40)
    for i in range(n):
        if i in skip: continue
        a0, a1 = (i + .06) * math.tau / n, (i + .94) * math.tau / n; k = 4
        sec = []
        for j in range(k + 1):
            a = a0 + (a1 - a0) * j / k; x, z = math.cos(a), math.sin(a)
            sec.append([(x * (r + e), y, z * (r + e)) for e, y in ((-.12, -wide * .5), (.03, -wide * .42), (.12, 0), (.03, wide * .42), (-.12, wide * .5))])
        o.loft(sec, 'plate', .015)
        a = (a0 + a1) / 2; g = math.degrees(-a)
        o.box((.05, wide * .3, .32), (math.cos(a) * (r + .13), 0, math.sin(a) * (r + .13)), 'trim' if i % 2 else 'glow', (0, g, 0), 0)
        if tooth: o.loft([[(math.cos(a) * rr + q[0] * w0 * -math.sin(a), q[1] * w0, math.sin(a) * rr + q[0] * w0 * math.cos(a)) for q in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for rr, w0 in ((r + .08, .12), (r + .5, .015))], 'dark', 0)
    return o
at(shell('RingA', 1.3, .5, 8, (3,), False).done(), 0, 0, 0)
at(shell('RingB', 1.78, .56, 10, (4, 9), False).done(), 0, 0, 0)
at(shell('RingC', 2.3, .62, 12, (5, 11), True).done(), 0, 0, 0)
print('треугольников', {o.name: sum(len(q.vertices) - 2 for q in o.data.polygons) for o in OUT})
export(A[0])
if len(A) > 1:
    ob = bpy.data.objects
    def mv(names, x, z, y=0):
        for n in names: ob[n].location += G2B @ Vector((x, y, z))
    mv(('Interceptor',), 9, 0, 1.5); mv(('Siphon', 'Dish'), 18, 0); mv(('Core', 'RingA', 'RingB', 'RingC'), 27, 0, 2.6)
    ob['RingB'].rotation_euler = (1.1, .3, 0); ob['RingC'].rotation_euler = (.4, -.9, 0)
    V = []
    for x, y in ((0, 1), (9, 1.4), (18, 1.6), (27, 2.6)): V += [((x + 4.5, y + 2.6, -6.2), (x, y, -.2)), ((x - 5, y + 2, 5.4), (x, y, 0))]
    render(A[1], V, (900, 640), 38)
