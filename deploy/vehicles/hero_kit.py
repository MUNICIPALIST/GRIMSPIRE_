"""Навесные детали техники героев: броневые накладки, канистры, скатки, тросы, решётки.
Запуск: blender -b -P hero_kit.py -- out.glb папка_моделей
Точки даны в координатах всей машины. Накладки сами ложатся на корпус: точки ищет луч
по настоящей модели (hug, top, side). Имя детали — «Машина_Сустав», как в foe.py.
Материалы: plate — броня под камуфляж машины, dark — узлы, glow — её свет, trim — брезент."""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'air')); sys.dont_write_bytecode = True
from airkit import *
from mathutils.bvhtree import BVHTree
S = (-1, 1); OUT = []; TREE = None
B2G = G2B.transposed()

def take(name, skip=()):
    """Поверхность машины для лучей. skip — образцы колёс и звеньев, они лежат в стороне."""
    global TREE
    old = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath='%s/%s.glb' % (A[1], name)); bpy.context.view_layer.update()
    V, F = [], []
    for o in set(bpy.data.objects) - old:
        if o.type == 'MESH' and not o.name.startswith(skip):
            n = len(V); V += [B2G @ (o.matrix_world @ v.co) for v in o.data.vertices]; F += [[n + i for i in p.vertices] for p in o.data.polygons]
    for o in set(bpy.data.objects) - old: bpy.data.objects.remove(o)
    TREE = BVHTree.FromPolygons(V, F)
def cast(at, way):
    p, n, _, _ = TREE.ray_cast(Vector(at), Vector(way).normalized()); 
    return (p, n if n.dot(Vector(way)) < 0 else -n) if p else (None, None)
def top(x, z, frm=9): p, _ = cast((x, frm, z), (0, -1, 0)); return p.y if p else None
def side(s, y, z, frm=9): p, _ = cast((s * frm, y, z), (-s, 0, 0)); return abs(p.x) if p else None

def hug(p, a, b, c, d, way, thick=.035, mat='plate', n=6, m=4, round_=.0):
    """Накладка по корпусу: углы a b c d — точки перед корпусом, way — куда светить.
    Сетка n на m ложится на поверхность и получает толщину. Мимо корпуса — детали нет."""
    a, b, c, d = map(Vector, (a, b, c, d)); way = Vector(way).normalized(); O, I = [], []
    for i in range(n + 1):
        for j in range(m + 1):
            u, v = i / n, j / m
            q = (a.lerp(b, u)).lerp(d.lerp(c, u), v); h, nn = cast(q - way * 4, way)
            if h is None: print('МИМО', p.name, tuple(round(k, 2) for k in q)); return
            O.append(h + nn * thick); I.append(h - nn * .03)
    bm = bmesh.new(); W = m + 1; e = lambda L: [bm.verts.new(G2B @ k) for k in L]; O, I = e(O), e(I)
    for i in range(n):
        for j in range(m):
            q = [i * W + j, (i + 1) * W + j, (i + 1) * W + j + 1, i * W + j + 1]; f = bm.faces.new([O[k] for k in q]); f.smooth = True
    rim = [i * W for i in range(n + 1)] + [n * W + j for j in range(1, W)] + [i * W + m for i in range(n - 1, -1, -1)] + [j for j in range(m - 1, 0, -1)]
    for k in range(len(rim)): x, y = rim[k], rim[(k + 1) % len(rim)]; bm.faces.new((O[x], O[y], I[y], I[x]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # без дна нормали могли вывернуться: сверяем с лучом
    f = next(f for f in bm.faces if f.smooth)
    if (B2G @ f.normal).dot(way) > 0: bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    p._raw(bm, mat)
def flank(p, s, z0, z1, y0, y1, thick=.035, mat='plate', cut=0., **k):
    """Накладка на борт от z0 до z1, от y0 до y1. cut — скос переднего края."""
    hug(p, (s * 5, y1, z0 + cut), (s * 5, y1, z1), (s * 5, y0, z1 - cut), (s * 5, y0, z0), (-s, 0, 0), thick, mat, **k)
def lid(p, x0, x1, z0, z1, thick=.035, mat='plate', pinch=0., **k):
    """Накладка сверху. pinch — насколько передний край уже."""
    w = (x1 - x0) * pinch / 2; hug(p, (x0 + w, 5, z0), (x1 - w, 5, z0), (x1, 5, z1), (x0, 5, z1), (0, -1, 0), thick, mat, **k)

def rod(p, pts, r=.03, mat='dark', seg=8):
    """Труба или трос по точкам."""
    pts = [Vector(q) for q in pts]; R = []; up = Vector((0, 1, 0))
    for i, q in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); x = t.cross(up if abs(t.y) < .9 else Vector((1, 0, 0))).normalized(); y = x.cross(t)
        R.append([q + (x * math.cos(math.tau * k / seg) + y * math.sin(math.tau * k / seg)) * r for k in range(seg)])
    n = len(p.bm.faces); p.loft(R, mat, 0); p.bm.faces.ensure_lookup_table()
    for f in p.bm.faces[n:]: f.smooth = len(f.verts) == 4
def arc(a, b, sag, n=8):
    a, b = Vector(a), Vector(b); return [a.lerp(b, i / n) - Vector((0, math.sin(math.pi * i / n) * sag, 0)) for i in range(n + 1)]
def roll(p, x, y, z, long, r, axis='x'):
    """Скатка брезента с ремнями."""
    rot = (0, 0, 90) if axis == 'x' else (90, 0, 0); p.cyl(r, long, (x, y, z), 'trim', rot, 14, bevel=.04)
    for q in (-.3, .3):
        at = (x + long * q, y, z) if axis == 'x' else (x, y, z + long * q); tube(p, r + .014, r - .02, .05, at, 'dark', rot, 14)
def can(p, x, y, z, turn=0):
    """Канистра: корпус с выдавкой, ручки, горловина."""
    p.box((.34, .46, .17), (x, y + .23, z), 'plate', (0, turn, 0), .035); a = math.radians(turn); d = Vector((math.cos(a), 0, -math.sin(a)))
    p.box((.24, .3, .19), (x, y + .21, z), 'dark', (0, turn, 0), .02)
    for q in (-.07, .0, .07): p.box((.02, .05, .12), tuple(Vector((x, y + .5, z)) + d * q), 'dark', (0, turn, 0), 0)
    p.cyl(.035, .08, tuple(Vector((x, y + .49, z)) - d * .13), 'dark', seg=8, bevel=0)
def crate(p, x, y, z, w, h, l):
    """Ящик с крышкой и защёлками, стоит на y."""
    p.box((w, h * .72, l), (x, y + h * .36, z), 'plate', bevel=.02); p.box((w + .04, h * .26, l + .04), (x, y + h * .86, z), 'plate', bevel=.03)
    for q in S:
        for e in (-.3, .3): p.box((.03, h * .3, .07), (x + q * (w / 2 + .015), y + h * .72, z + l * e), 'dark', bevel=0)
def basket(p, x0, x1, z0, z1, y, h, r=.018, open_='') :
    """Решётчатая корзина."""
    for yy in (y, y + h * .5, y + h):
        for a, b in (((x0, z0), (x1, z0)), ((x1, z0), (x1, z1)), ((x1, z1), (x0, z1)), ((x0, z1), (x0, z0))): 
            d = Vector((b[0] - a[0], 0, b[1] - a[1])); p.box((r * 2, r * 2, d.length + r * 2), ((a[0] + b[0]) / 2, yy, (a[1] + b[1]) / 2), 'dark', (0, math.degrees(math.atan2(d.x, d.z)), 0), 0)
    for i in range(int((x1 - x0) / .22) + 1):
        x = x0 + (x1 - x0) * i / int((x1 - x0) / .22); p.box((r * 1.6, h, r * 1.6), (x, y + h / 2, z1), 'dark', bevel=0); p.box((r * 1.6, r * 1.6, z1 - z0), (x, y, (z0 + z1) / 2), 'dark', bevel=0)
    for i in range(1, 3):
        for x in (x0, x1): p.box((r * 1.6, h, r * 1.6), (x, y + h / 2, z0 + (z1 - z0) * i / 3), 'dark', bevel=0)
def eye(p, x, y, z, r=.07, turn=0):
    """Камера наблюдения со светящимся глазом, смотрит вперёд."""
    p.box((r * 2.6, r * 2.4, r * 3), (x, y, z), 'dark', (0, turn, 0), .02); a = math.radians(turn); p.cyl(r * .8, .03, (x - math.sin(a) * r * 1.52, y, z - math.cos(a) * r * 1.52), 'glow', (90, 0, turn), 12, bevel=0)
def brick(p, s, y, z, w=.34, h=.26, t=.1, tilt=0):
    """Кирпич защиты на борту с двумя болтами."""
    x = side(s, y, z)
    if x is None: return
    p.box((t, h, w), (s * (x + t * .4), y, z), 'plate', (0, 0, s * tilt), .025); [p.box((.02, .04, .04), (s * (x + t * .92), y + q * h * .3, z), 'dark', (0, 0, s * tilt), 0) for q in S]

# ---------------- корпус танка и гаубицы: он у них один ----------------
def tracked(name, tail):
    t = Part(name + '_Hull')
    for s in S:
        for i in range(6): brick(t, s, 1.03, -2.42 + i * .93, .62, .3, .09)                                 # защита поверх экранов
        for i in range(5): t.box((.04, .3, .9), (s * 1.8, .6, -2.05 + i * .95), 'dark', (0, 0, s * 4), .01)       # резиновая бахрома
        # крыло: канистры, ящик, шанцевый инструмент, трос
        # канистра лежит: выше 1.55 нельзя, там при повороте башни проходит ствол
        y = top(s * 1.62, -1.2); t.box((.46, .17, .34), (s * 1.6, y + .09, -1.2), 'plate', bevel=.035); t.box((.3, .19, .24), (s * 1.58, y + .09, -1.2), 'dark', bevel=.02); [t.box((.05, .12, .02), (s * 1.85, y + .09, -1.2 + q * .07), 'dark', bevel=0) for q in (-1, 0, 1)]
        y = top(s * 1.72, -2.0); t.cyl(.022, 1.15, (s * 1.72, y + .05, -2.0), 'trim', (90, 0, 0), 8, bevel=0); t.box((.2, .03, .28), (s * 1.72, y + .05, -2.68), 'dark', bevel=.01)
        for z in (-2.3, -1.7): t.box((.1, .07, .05), (s * 1.72, y + .04, z), 'dark', bevel=0)
        a = [(s * 1.42, top(s * 1.42, z) + .035, z) for z in (-1.4, -.6, .2, 1.0, 1.7)]; rod(t, a, .03)
        # поручни и скобы
        t.box((.42, .1, .05), (s * 1.6, 1.13, 2.95), 'dark', bevel=.01); t.box((.3, .06, .03), (s * 1.6, 1.13, 2.985), 'glow', bevel=0)
        t.box((.5, .5, .04), (s * 1.6, .86, 2.94), 'dark', (-4, 0, 0), .01)                                   # брызговик
    for i in range(6):                                                                                       # запасные звенья гусеницы на лбу
        x = -.62 + i * .25; h, n = cast((x, 1.55, -2.72), (0, -1, 0)); t.box((.21, .09, .34), tuple(h + n * .05), 'dark', (math.degrees(math.atan2(-n.z, n.y)) * -1, 0, 0), .02); t.box((.06, .07, .12), tuple(h + n * .11), 'dark', (math.degrees(math.atan2(-n.z, n.y)) * -1, 0, 0), .01)
    h0, n0 = cast((0, 1.55, -2.45), (0, -1, 0)); t.box((1.6, .05, .06), tuple(h0 + n0 * .06), 'plate', bevel=.01)
    if tail:                                                                                                # бревно и бочки на корме
        t.cyl(.14, 2.9, (0, 1.28, 3.3), 'trim', (0, 0, 90), 12, bevel=.02); [tube(t, .16, .12, .06, (x, 1.28, 3.3), 'dark', (0, 0, 90), 12) for x in (-1, 0, 1)]; [t.box((.06, .1, .4), (x, 1.22, 3.12), 'dark', bevel=0) for x in (-1, 1)]
    OUT.append(t.done())
take('tank', ('Link', 'Wheel')); tracked('Tank', True)
t = Part('Tank_Yaw')
for s in S:
    for i in range(3):                                                                                       # клинья на скулах
        z = -1.2 + i * .4
        for y in (1.72, 1.98): brick(t, s, y, z, .36, .22, .1, -18)
    flank(t, s, .2, .98, 1.62, 1.95, .05, n=3, m=2); eye(t, s * .72, top(s * .72, -.7) + .07, -.7, .06, s * -14)
    rod(t, [(s * .98, 2.02, .1), (s * 1.12, 2.1, .16), (s * 1.12, 2.1, .7), (s * .98, 2.02, .76)], .02)
basket(t, -.98, .98, 1.78, 2.42, 1.62, .44); roll(t, -.3, 1.8, 2.0, 1.2, .15); roll(t, -.3, 1.8, 2.27, 1.1, .12); crate(t, .68, 1.65, 2.1, .44, .32, .5); roll(t, .1, 2.08, 2.12, .9, .11)
y = top(-.42, .35); tube(t, .33, .27, .1, (-.42, y + .04, .35), 'dark', seg=20)                                    # люк с перископами
for i in range(7): a = math.tau * i / 7; t.box((.12, .09, .07), (-.42 + math.sin(a) * .33, y + .1, .35 - math.cos(a) * .33), 'dark', (0, -math.degrees(a), 0), .01); t.box((.08, .045, .015), (-.42 + math.sin(a) * .37, y + .11, .35 - math.cos(a) * .37), 'glow', (0, -math.degrees(a), 0), 0)
OUT.append(t.done())
t = Part('Tank_Pitch')
for z in (-2.3, -2.75, -3.2): tube(t, .175, .1, .05, (0, 1.8, z), 'dark', (90, 0, 0), 16)
t.loft([oct(-1.62, 2.0, .15, .07), oct(-2.3, 1.99, .1, .055)], 'plate', .015); t.box((.15, .13, .5), (.34, 1.86, -1.75), 'plate', bevel=.03); t.cyl(.035, .7, (.34, 1.86, -2.15), 'dark', (90, 0, 0), 10, bevel=0); tube(t, .05, .03, .12, (.34, 1.86, -2.48), 'dark', (90, 0, 0), 10)
OUT.append(t.done())

take('arty', ('Link', 'Wheel')); tracked('Arty', False)
t = Part('Arty_Yaw')
for s in S:
    for i in range(2): flank(t, s, -.25 + i * .72, .4 + i * .72, 1.75, 2.35, .05, n=3, m=4)
    eye(t, s * .85, top(s * .85, -.35) + .07, -.35, .07, s * -10)
y = 2.71; basket(t, -.8, .8, 1.35, 2.4, y + .03, .2); roll(t, -.25, y + .16, 1.62, 1.0, .13); roll(t, .2, y + .16, 2.0, 1.1, .14); 
OUT.append(t.done())
t = Part('Arty_Pitch')
for z in (-1.9, -2.5, -3.3, -4.1): tube(t, .21, .1, .07, (0, 2.08, z), 'dark', (90, 0, 0), 16)
for s in S: rod(t, [(s * .26, 1.98, -.7), (s * .26, 1.98, -2.3)], .055, 'plate', 10); t.box((.12, .16, .1), (s * .2, 2.0, -2.3), 'dark', bevel=.01)
t.loft([oct(-.8, 2.36, .2, .08), oct(-1.9, 2.32, .13, .06)], 'plate', .02)
OUT.append(t.done())

# ---------------- багги ----------------
take('rover'); r = Part('Rover_Hull')
for s in S:
    r.box((.2, .05, 1.35), (s * 1.02, .58, 0), 'dark', bevel=.015); [r.box((.2, .012, .05), (s * 1.02, .61, -.5 + i * .2), 'plate', bevel=0) for i in range(6)]; [rod(r, [(s * .7, .72, z), (s * 1.0, .57, z)], .025) for z in (-.45, .45)]   # подножка
    # пружины подвески: видны между колесом и крылом
    for z in (-1.22, 1.22):
        a, b = Vector((s * .8, .52, z + .2)), Vector((s * .58, 1.12, z + .2)); rod(r, [a, b], .028)
        d = b - a; u = d.normalized(); v = u.cross(Vector((0, 0, 1))).normalized(); w = u.cross(v); rod(r, [a + d * (.15 + .7 * i / 40) + (v * math.cos(i * .95) + w * math.sin(i * .95)) * .065 for i in range(41)], .013, 'trim', 5)
    rod(r, [(s * .5, .62, -2.12), (s * .5, 1.0, -2.24), (s * .42, 1.12, -2.2)], .035); eye(r, s * .28, 1.2, -2.16, .06)
rod(r, [(-.42, 1.12, -2.2), (.42, 1.12, -2.2)], .035); rod(r, [(-.5, .84, -2.2), (.5, .84, -2.2)], .03)              # дуга и лебёдка
r.cyl(.09, .34, (0, .72, -2.16), 'dark', (0, 0, 90), 14); [r.box((.05, .22, .2), (s * .2, .72, -2.12), 'plate', bevel=.01) for s in S]; r.cyl(.07, .26, (0, .72, -2.16), 'trim', (0, 0, 90), 12, bevel=0)
h, n = cast((0, 4, -.2), (0, -1, 0)); y = h.y + .03; r.box((1.0, .1, .1), (0, y, -.24), 'dark', bevel=.02); [r.box((.17, .065, .02), (-.36 + i * .24, y, -.295), 'glow', bevel=0) for i in range(4)]     # планка фар
z = 2.02; tube(r, .35, .18, .2, (0, 1.06, 2.06), 'dark', (90, 0, 0), 20); tube(r, .2, .05, .1, (0, 1.06, 2.09), 'plate', (90, 0, 0), 12); [r.box((.08, .1, .23), (math.sin(math.tau * i / 14) * .35, 1.06 + math.cos(math.tau * i / 14) * .35, 2.06), 'dark', (0, 0, -360 * i / 14), 0) for i in range(14)]; r.box((.12, .12, .2), (0, 1.06, 1.94), 'dark', bevel=0)   # запаска
OUT.append(r.done())
r = Part('Rover_Yaw')
for s in S: r.slab([(s * .2, 1.72, -.02), (s * .2, 2.12, .06), (s * .5, 2.04, .2), (s * .56, 1.72, .14)], .045); r.slab([(s * .57, 1.72, .16), (s * .51, 2.02, .22), (s * .5, 1.98, .62), (s * .57, 1.72, .7)], .04)
OUT.append(r.done())

# ---------------- вертолёт: накладки по корпусу, рёбра остекления, датчики ----------------
take('heli', ('Rotor', 'TailRotor')); h = Part('Heli_Hull')
for s in S:
    flank(h, s, -3.55, -2.55, 1.05, 1.5, .03, cut=.12); flank(h, s, -2.48, -1.5, 1.05, 1.72, .03, cut=.12); flank(h, s, -1.43, -.62, 1.0, 1.78, .03)
    flank(h, s, .75, 1.55, 1.42, 1.95, .03); flank(h, s, 1.62, 2.4, 1.66, 2.05, .03); flank(h, s, 2.48, 3.4, 1.86, 2.14, .03, 'dark', n=5, m=3); flank(h, s, 3.5, 4.5, 1.95, 2.2, .03)
    flank(h, s, -3.4, -2.7, 1.16, 1.24, .045, 'dark', n=5, m=1)
    # коробки ловушек, поручни, стойки антенн
    x = side(s, 1.95, 2.95); h.box((.16, .24, .5), (s * (x + .05), 1.95, 2.95), 'dark', bevel=.02); [h.box((.02, .05, .05), (s * (x + .135), 1.9 + (i % 2) * .1, 2.77 + (i // 2) * .11), 'trim', bevel=0) for i in range(8)]
    rod(h, [(s * (side(s, 1.5, -1.0) - .01), 1.5, -1.2), (s * (side(s, 1.5, -1.0) + .08), 1.5, -1.12), (s * (side(s, 1.5, -.9) + .08), 1.5, -.75), (s * (side(s, 1.5, -.9) - .01), 1.5, -.68)], .018)
    # перья и концевые пилоны крыльев
    e = 2.36; h.box((.09, .12, 1.7), (s * (e + .06), 1.36, .05), 'dark', bevel=.02); h.cyl(.075, 1.5, (s * (e + .16), 1.42, -.1), 'plate', (90, 0, 0), 12); h.cyl(.075, .2, (s * (e + .16), 1.42, -.94), 'glow', (-90, 0, 0), 12, r2=.02, bevel=0); [h.slab([(s * (e + .16), 1.42 + q * .06, .3), (s * (e + .16), 1.42 + q * .2, .5), (s * (e + .16), 1.42 + q * .2, .64), (s * (e + .16), 1.42 + q * .06, .64)], .02, 'dark', 0) for q in S]
    h.box((.24, .02, .5), (s * .95, .13, -.6), 'dark', bevel=.0)
for z in (-2.95, -2.35, -1.75, -1.2):                                                                          # рёбра остекления: идут по самому стеклу
    q = [cast((math.sin(a) * 5, 2.0 + math.cos(a) * 5 - .35, z), (-math.sin(a), -math.cos(a), 0)) for a in [math.radians(v) for v in range(-66, 67, 12)]]; q = [p + n * .012 for p, n in q if p]; 
    if len(q) > 4: rod(h, q, .022, 'dark', 6)
y = top(0, -3.9); h.cyl(.03, .1, (0, y + .02, -3.9), 'dark', seg=8); h.slab([(0, y - .02, -3.7), (0, y + .3, -3.35), (0, y + .3, -3.28), (0, y - .02, -3.45)], .03, 'dark', 0)     # нож для проводов
x = side(1, 1.2, -4.0); h.cyl(.1, .14, (x + .02, 1.2, -4.0), 'dark', (0, 0, 90), 14); h.cyl(.13, .2, (x + .16, 1.2, -4.0), 'plate', (0, 0, 90), 16); h.cyl(.06, .05, (x + .16, 1.2, -4.13), 'glow', (90, 0, 0), 12, bevel=0)   # датчик на скуле: под носом ходит пушка
for z in (2.2, 3.3): y = top(0, z); h.slab([(0, y - .03, z), (0, y + .2, z + .16), (0, y + .2, z + .28), (0, y - .03, z + .36)], .025, 'dark', 0)
OUT.append(h.done())

# ---------------- штурмовик ----------------
take('jet', ('Gear',)); j = Part('Jet_Hull')
for s in S:
    flank(j, s, -4.9, -4.0, 1.35, 1.66, .025, cut=.12); flank(j, s, -3.9, -3.0, 1.35, 1.92, .025, cut=.12)
    j.box((.05, .07, .5), (s * (side(s, 1.62, -4.45) + .03), 1.62, -4.45), 'glow', bevel=0)
    # накладные баки на плечах, обтекатели и законцовки крыльев
    lid(j, min(s * .34, s * .95), max(s * .34, s * .95), -1.2, .2, .05, pinch=0, n=3, m=6); lid(j, min(s * .4, s * 1.1), max(s * .4, s * 1.1), .3, 1.4, .035, 'dark', n=3, m=5); lid(j, min(s * .4, s * 1.1), max(s * .4, s * 1.1), 1.5, 2.7, .05, n=3, m=5)
    for x, z0, z1 in ((2.0, -.1, 1.7), (3.0, .55, 1.95), (4.0, 1.15, 2.15)):
        y = top(s * x, (z0 + z1) / 2)
        if y: j.loft([oct(z0, y - .06, .03, .03, x=s * x), oct(z0 + .4, y - .02, .06, .08, x=s * x), oct(z1, y - .02, .06, .08, x=s * x), oct(z1 + .45, y - .04, .02, .03, x=s * x)], 'plate', .01)
    lid(j, min(s * 2.2, s * 2.9), max(s * 2.2, s * 2.9), .5, 1.3, .025, n=3, m=3); lid(j, min(s * 3.15, s * 3.85), max(s * 3.15, s * 3.85), .95, 1.55, .025, n=3, m=3)
    j.cyl(.055, 1.9, (s * 5.24, 1.86, 1.1), 'plate', (90, 0, 0), 10); j.cyl(.055, .22, (s * 5.24, 1.86, .04), 'dark', (-90, 0, 0), 10, r2=.01, bevel=0); [j.slab([(s * 5.24 + math.cos(a) * .05, 1.86 + math.sin(a) * .05, 1.7), (s * 5.24 + math.cos(a) * .2, 1.86 + math.sin(a) * .2, 1.92), (s * 5.24 + math.cos(a) * .2, 1.86 + math.sin(a) * .2, 2.04), (s * 5.24 + math.cos(a) * .05, 1.86 + math.sin(a) * .05, 2.04)], .015, 'dark', 0) for a in (.78, 2.36, 3.93, 5.5)]
for z in (-3.3, -2.75, -2.2):
    q = [cast((math.sin(a) * 5, 2.1 + math.cos(a) * 5 - .3, z), (-math.sin(a), -math.cos(a), 0)) for a in [math.radians(v) for v in range(-60, 61, 12)]]; q = [p + n * .012 for p, n in q if p]
    if len(q) > 4: rod(j, q, .024, 'dark', 6)
for i, z in enumerate((-.9, .4, 1.7)): y = top(0, z); j.slab([(0, y - .03, z), (0, y + .2, z + .18), (0, y + .2, z + .3), (0, y - .03, z + .42)], .025, 'dark', 0)
OUT.append(j.done())

# ---------------- ховербайк ----------------
take('bike'); k = Part('Bike_Hull')
for s in S:
    flank(k, s, -1.15, -.55, .84, 1.0, .025, cut=.04, n=4, m=3)
    k.box((.16, .2, .46), (s * .3, 1.0, 1.1), 'trim', bevel=.05); [k.box((.17, .21, .035), (s * .3, 1.0, z), 'dark', bevel=0) for z in (.98, 1.22)]                                                                    # сумки
    x = .52; k.box((.2, .03, .16), (s * .36, .62, .12), 'dark', bevel=.0); k.box((.02, .05, .3), (s * .33, .98, -.86), 'glow', bevel=0)
    rod(k, arc((s * .2, 1.12, -.5), (s * .3, .74, -1.0), .06), .014); rod(k, arc((s * .22, .9, .5), (s * .3, .72, 1.15), .08), .014)
OUT.append(k.done())
print('треугольников', {o.name: sum(len(q.vertices) - 2 for q in o.data.polygons) for o in OUT}); export(A[0])
