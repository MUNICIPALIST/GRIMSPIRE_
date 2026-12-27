"""Носитель: корпус-ангар, голова, бедро, голень и ступня. Координаты как в Godot:
x вправо, y вверх, z назад (нос смотрит в -z). Запуск: blender -b -P carrier.py -- out.glb [preview.jpg]"""
import bpy, bmesh, math, sys, random
from mathutils import Matrix, Vector, Euler
random.seed(7)
A = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
MATS = {}
for n, c in (('plate', (.16, .17, .19)), ('dark', (.03, .03, .035)), ('glow', (1, .12, .04)), ('trim', (.45, .2, .05))):
    m = bpy.data.materials.new(n); m.diffuse_color = (*c, 1); m.use_nodes = True
    b = next(x for x in m.node_tree.nodes if x.type == 'BSDF_PRINCIPLED'); b.inputs['Base Color'].default_value = (*c, 1)
    b.inputs['Metallic'].default_value = .8; b.inputs['Roughness'].default_value = .5
    if n == 'glow': b.inputs['Emission Color'].default_value = (*c, 1); b.inputs['Emission Strength'].default_value = 5
    MATS[n] = m
ORDER = list(MATS)
G2B = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # точка Godot -> точка Blender

class Part:
    def __init__(self, name): self.name = name; self.bm = bmesh.new(); 
    def _add(self, bm2, mat, pos, rot):
        R = Euler((math.radians(rot[0]), math.radians(rot[1]), math.radians(rot[2])), 'YXZ').to_matrix()
        M = (Matrix.Translation(G2B @ Vector(pos)) @ (G2B @ R @ G2B.transposed()).to_4x4())
        bmesh.ops.transform(bm2, matrix=M, verts=bm2.verts)
        for f in bm2.faces: f.material_index = ORDER.index(mat)
        me = bpy.data.meshes.new('t'); bm2.to_mesh(me); bm2.free(); self.bm.from_mesh(me); bpy.data.meshes.remove(me)
    def box(self, size, pos, mat='plate', rot=(0, 0, 0), bevel=.04, taper=None):
        b = bmesh.new(); bmesh.ops.create_cube(b, size=1)
        for v in b.verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[2], v.co.z * size[1]))
            if taper:  # сужение к верху (x, z)
                k = (v.co.z / size[1] + .5)
                v.co.x *= 1 - (1 - taper[0]) * k; v.co.y *= 1 - (1 - taper[1]) * k
        if bevel: bmesh.ops.bevel(b, geom=b.edges[:], offset=min(bevel, min(size) * .3), segments=1, affect='EDGES')
        self._add(b, mat, pos, rot)
    def cyl(self, r, h, pos, mat='plate', rot=(0, 0, 0), seg=20, r2=None, bevel=.03):
        b = bmesh.new(); bmesh.ops.create_cone(b, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
        if bevel:
            e = [x for x in b.edges if abs(x.verts[0].co.z - x.verts[1].co.z) < 1e-5]
            bmesh.ops.bevel(b, geom=e, offset=min(bevel, r * .3, h * .3), segments=1, affect='EDGES')
        for f in b.faces: f.smooth = abs(f.normal.z) < .5
        # ось цилиндра — y Godot
        bmesh.ops.transform(b, matrix=Matrix.Identity(4), verts=b.verts)
        self._add(b, mat, pos, rot)
    def bolts(self, pts, r=.05, mat='dark', axis=(0, 0, 90)):
        for p in pts: self.cyl(r, .06, p, mat, axis, 8, bevel=0)
    def done(self):
        me = bpy.data.meshes.new(self.name); self.bm.to_mesh(me); self.bm.free()
        for n in ORDER: me.materials.append(MATS[n])
        o = bpy.data.objects.new(self.name, me); bpy.context.scene.collection.objects.link(o); return o

# ---------------- корпус ----------------
h = Part('Hull')
h.box((4.2, 2.5, 8.6), (0, .3, 0), bevel=.18)
h.box((4.5, .45, 8.9), (0, -1.15, 0), bevel=.12)                      # нижний пояс
h.box((3.0, .5, 7.6), (0, -1.55, 0), 'dark', bevel=.1)                # киль
h.box((3.5, .7, 7.6), (0, 1.85, .15), bevel=.14, taper=(.86, .95))    # палуба 1
h.box((2.3, .55, 5.2), (0, 2.45, .6), bevel=.1, taper=(.8, .92))      # палуба 2
h.box((1.3, .5, 2.2), (0, 2.95, 1.6), bevel=.08, taper=(.8, .8))      # рубка
h.box((1.1, .16, .06), (0, 3.0, .5), 'glow', bevel=0)                 # окна рубки
for s in (-1, 1):
    # ангары: тёмная ниша, рама, створки, свет над воротами
    for i in range(3):
        z = -2.6 + i * 2.6
        h.box((.2, 1.55, 2.0), (s * 2.06, .1, z), 'dark', bevel=0)
        for k in range(5): h.box((.08, .2, 1.9), (s * 2.14, -.5 + k * .3, z), 'dark', rot=(0, 0, s * -18), bevel=.01)
        h.box((.16, .14, 2.2), (s * 2.16, .98, z), 'plate', bevel=.03)
        h.box((.08, .07, 1.6), (s * 2.24, .98, z), 'glow', bevel=0)
        h.box((.16, .12, 2.2), (s * 2.16, -.72, z), 'trim', bevel=.03)
        h.box((.3, .1, 1.7), (s * 2.3, -.8, z), 'plate', rot=(0, 0, s * -12), bevel=.02)   # порог-аппарель
    for i in range(4):
        z = -3.9 + i * 2.6
        h.box((.34, 2.9, .4), (s * 2.14, .3, z), bevel=.06)                                   # рёбра
        h.bolts([(s * 2.32, -.9 + k * .45, z) for k in range(6)])
    # бортовые бронелисты над поясом и под крышей
    h.box((.12, .7, 8.2), (s * 2.2, 1.35, 0), rot=(0, 0, s * 14), bevel=.03)
    h.box((.1, .5, 8.4), (s * 2.3, -1.05, 0), rot=(0, 0, s * -20), bevel=.03)
    # трубы и кабели по палубе
    h.cyl(.11, 6.8, (s * 1.45, 2.28, .2), 'dark', (90, 0, 0), 10)
    h.cyl(.07, 6.8, (s * 1.2, 2.25, .2), 'trim', (90, 0, 0), 8)
    for k in range(5): h.box((.42, .1, .16), (s * 1.35, 2.22, -2.6 + k * 1.4), 'plate', bevel=.02)
    # решётки охлаждения
    for k in range(6): h.box((.9, .05, .1), (s * .95, 2.24, -3.0 + k * .16), 'dark', rot=(25, 0, 0), bevel=0)
    # зенитные башенки на палубе
    h.cyl(.42, .3, (s * 1.05, 2.42, -2.0), 'plate', seg=14)
    h.box((.6, .4, .8), (s * 1.05, 2.72, -2.0), bevel=.08)
    for q in (-.16, .16): h.cyl(.055, 1.3, (s * 1.05 + q, 2.78, -2.9), 'dark', (80, 0, 0), 8)
    # кожухи бёдер
    for z in (-3.1, 3.1):
        h.cyl(1.2, .95, (s * 2.25, -.8, z), 'plate', (0, 0, 90), 22, bevel=.1)
        h.cyl(.8, 1.1, (s * 2.3, -.8, z), 'dark', (0, 0, 90), 18)
        h.cyl(.35, 1.25, (s * 2.32, -.8, z), 'trim', (0, 0, 90), 12)
        h.bolts([(s * 2.74, -.8 + math.sin(a) * 1.0, z + math.cos(a) * 1.0) for a in [k * math.tau / 10 for k in range(10)]], .06)
        h.box((.5, 1.0, 2.6), (s * 2.3, .25, z), bevel=.1, taper=(1, .7))                    # броня над бедром
    # двигатели
    h.cyl(.78, 1.5, (s * 1.1, .5, 4.6), 'plate', (90, 0, 0), 20, bevel=.08)
    h.cyl(.66, .5, (s * 1.1, .5, 5.4), 'dark', (90, 0, 0), 20, r2=.82)
    h.cyl(.5, .06, (s * 1.1, .5, 5.5), 'glow', (90, 0, 0), 16, bevel=0)
    for k in range(8):
        a = k * math.tau / 8
        h.box((.08, .3, .9), (s * 1.1 + math.cos(a) * .82, .5 + math.sin(a) * .82, 4.7), 'dark', rot=(0, 0, math.degrees(a) + 90), bevel=.01)
    # нижние поршни и баки
    h.cyl(.34, 2.4, (s * .9, -1.75, -1.2), 'plate', (90, 0, 0), 14)
    h.cyl(.34, 2.4, (s * .9, -1.75, 1.8), 'plate', (90, 0, 0), 14)
    for z in (-2.2, -.2, .8, 2.8): h.cyl(.37, .12, (s * .9, -1.75, z), 'trim', (90, 0, 0), 14, bevel=.01)
    h.box((.12, .12, .5), (s * 1.9, -1.45, -4.1), 'glow', bevel=0); h.box((.12, .12, .5), (s * 1.9, -1.45, 4.1), 'glow', bevel=0)
# мачта, локатор, антенны
h.cyl(.09, 2.2, (.3, 4.2, 2.1), 'dark', seg=8); h.box((1.5, .5, .08), (.3, 5.1, 2.1), 'plate', rot=(15, 30, 0), bevel=.02)
h.cyl(.03, 2.8, (-.4, 4.4, 2.3), 'dark', seg=6); h.cyl(.03, 2.0, (-.25, 4.0, 1.2), 'dark', seg=6)
h.box((.08, .08, .08), (-.4, 5.8, 2.3), 'glow', bevel=0)
# полоса с отметками по крыше и люки
for k in range(4): h.box((.8, .04, .8), (0, 2.74, -1.4 + k * 1.05), 'dark', bevel=.02); 
for k in range(4): h.cyl(.3, .05, (0, 2.77, -1.4 + k * 1.05), 'trim', seg=12, bevel=0)
# корма: плита с жалюзи
h.box((2.6, 1.5, .2), (0, -.3, 4.35), 'dark', bevel=.03)
for k in range(7): h.box((2.4, .1, .16), (0, -.9 + k * .2, 4.45), 'plate', rot=(-30, 0, 0), bevel=.01)
# шея: кольца-сегменты
for k in range(4): h.cyl(1.05 - k * .06, .5, (0, -.25 - k * .03, -4.5 - k * .52), 'dark' if k % 2 else 'plate', (90, 0, 0), 18, bevel=.06)
for s in (-1, 1): h.cyl(.12, 2.4, (s * .95, .35, -5.3), 'trim', (84, 0, 0), 8)   # гидравлика шеи
# ---------------- голова ----------------
hd = (0, -.3, -7.6)
def H(p): return (p[0] + hd[0], p[1] + hd[1], p[2] + hd[2])
h.box((2.7, 1.8, 3.2), H((0, 0, 0)), bevel=.2, taper=(.82, .9))
h.box((2.3, .8, 1.8), H((0, -.35, -2.1)), bevel=.14, taper=(.8, .7))          # морда
h.box((2.9, .5, 2.2), H((0, -.95, -.4)), 'dark', bevel=.1)                    # челюсть
h.box((2.2, .5, 1.6), H((0, .95, .3)), bevel=.1, taper=(.7, .8))              # лоб
h.box((2.1, .26, .1), H((0, .35, -1.64)), 'glow', bevel=0)                    # смотровая щель
h.box((2.3, .12, .2), H((0, .56, -1.6)), 'plate', bevel=.03)                  # козырёк
h.box((.5, .1, .06), H((0, -.1, -3.02)), 'glow', bevel=0)
for s in (-1, 1):
    h.box((.3, 1.3, 2.4), H((s * 1.45, -.05, .1)), bevel=.08, rot=(0, s * -6, 0))            # щёки
    h.box((.12, .5, .9), H((s * 1.62, .1, -.3)), 'trim', bevel=.02)
    h.cyl(.26, 1.0, H((s * 1.0, -.9, -1.7)), 'plate', (90, 0, 0), 12)                         # кожух пушки
    h.cyl(.15, 2.6, H((s * 1.0, -.9, -2.9)), 'dark', (90, 0, 0), 12)                          # ствол
    h.cyl(.22, .45, H((s * 1.0, -.9, -4.1)), 'dark', (90, 0, 0), 12)                          # дульный тормоз
    for k in range(3): h.box((.5, .12, .1), H((s * 1.0, -.9, -3.95 - k * .12)), 'plate', bevel=0)
    h.cyl(.2, .5, H((s * .7, 1.3, .6)), 'dark', seg=10); h.cyl(.12, .12, H((s * .7, 1.6, .6)), 'glow', seg=10, bevel=0)   # датчики
    h.bolts([H((s * 1.62, -.5 + k * .3, 1.0)) for k in range(4)])
    for k in range(4): h.box((.06, .5, .12), H((s * (0.35 + k * .2), -.45, -3.0)), 'dark', bevel=0)   # решётка морды
hull = h.done()

# ---------------- бедро: ось x вдоль ноги, начало в суставе ----------------
T = 3.0
t = Part('Thigh')
t.box((T + .3, 1.15, .9), (T * .5, 0, 0), bevel=.12)
t.box((T * .7, 1.45, .28), (T * .5, 0, .5), 'plate', bevel=.06)          # внешняя броня
t.box((T * .5, .9, .1), (T * .5, 0, .66), 'trim', bevel=.02)
t.box((T * .7, 1.3, .22), (T * .5, 0, -.5), 'dark', bevel=.05)
t.cyl(.2, T * .85, (T * .5, .75, 0), 'dark', (0, 0, 90), 12)             # цилиндр гидравлики
t.cyl(.12, T * .95, (T * .5, .75, 0), 'trim', (0, 0, 90), 10)
for x in (.35, T - .35): t.box((.3, .5, .5), (x, .6, 0), bevel=.05)
t.cyl(.7, 1.05, (0, 0, 0), 'dark', (90, 0, 0), 18); t.cyl(.82, 1.15, (T, 0, 0), 'dark', (90, 0, 0), 18)
for k in range(5): t.box((.1, 1.2, .96), (.7 + k * .42, 0, 0), 'dark', bevel=.01)    # пазы
t.bolts([(.6 + k * .6, -.45, .66) for k in range(4)] + [(.6 + k * .6, .45, .66) for k in range(4)], .05, axis=(90, 0, 0))
t.cyl(.06, T * .8, (T * .5, -.7, .25), 'dark', (0, 0, 90), 6); t.cyl(.05, T * .8, (T * .5, -.72, -.2), 'trim', (0, 0, 90), 6)
thigh = t.done()
# ---------------- голень ----------------
S = 3.7
s_ = Part('Shin')
s_.box((S * .55, .95, .8), (S * .3, 0, 0), bevel=.1)
s_.box((S * .5, .7, .62), (S * .72, 0, 0), bevel=.08)
s_.box((S * .5, 1.15, .26), (S * .3, -.1, .44), bevel=.05); s_.box((S * .5, 1.15, .26), (S * .3, -.1, -.44), bevel=.05)
s_.box((1.3, .5, 1.0), (.2, -.75, 0), bevel=.1, rot=(0, 0, 20))                      # наколенник
s_.box((.9, .16, .7), (.25, -1.0, 0), 'trim', bevel=.03, rot=(0, 0, 20))
s_.cyl(.78, 1.1, (0, 0, 0), 'plate', (90, 0, 0), 18, bevel=.08); s_.cyl(.4, 1.25, (0, 0, 0), 'trim', (90, 0, 0), 12)
s_.cyl(.16, S * .6, (S * .55, .55, 0), 'dark', (0, 0, 90), 10); s_.cyl(.09, S * .75, (S * .6, .55, 0), 'trim', (0, 0, 90), 8)
s_.box((.06, .08, S * .0 + 1.2), (S * .35, -.3, .58), 'glow', rot=(0, 90, 0), bevel=0)
s_.box((.06, .08, 1.2), (S * .35, -.3, -.58), 'glow', rot=(0, 90, 0), bevel=0)
s_.cyl(.5, .9, (S - .1, 0, 0), 'dark', (90, 0, 0), 14)
for k in range(4): s_.box((.08, .74, .66), (S * .56 + k * .3, 0, 0), 'dark', bevel=.01)
shin = s_.done()
# ---------------- ступня: стоит на земле, начало в центре подошвы ----------------
p = Part('Pad')
p.cyl(1.25, .4, (0, .2, 0), 'plate', seg=10, bevel=.08)
p.cyl(.95, .4, (0, .55, 0), 'dark', seg=10, r2=.7)
p.cyl(.55, .5, (0, .95, 0), 'plate', seg=12); p.cyl(.62, .12, (0, .8, 0), 'trim', seg=12, bevel=.01)
for k in range(4):
    a = math.radians(45 + k * 90); c, sn = math.cos(a), math.sin(a)
    p.box((.7, .42, 1.3), (c * 1.35, .22, sn * 1.35), bevel=.08, rot=(0, 90 - math.degrees(a), 0), taper=(.7, .8))
    p.box((.5, .3, .6), (c * 2.05, .16, sn * 2.05), 'dark', bevel=.06, rot=(0, 90 - math.degrees(a), 0), taper=(.5, .6))
    p.cyl(.1, .9, (c * 1.0, .62, sn * 1.0), 'trim', (0, 90 - math.degrees(a), 60) if False else (60 * sn, 0, -60 * c), 8)
    p.box((.3, .06, .5), (c * 1.35, .45, sn * 1.35), 'trim', rot=(0, 90 - math.degrees(a), 0), bevel=.01)
pad = p.done()
print('треугольников', sum(len(o.data.polygons) for o in (hull, thigh, shin, pad)))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=A[0], export_format='GLB', export_apply=True, export_yup=True, export_tangents=False)
if len(A) > 1:
    sc = bpy.context.scene
    # для снимка расставляем ноги примерно как в игре
    def dup(o, loc, rot):
        d = o.copy(); sc.collection.objects.link(d); d.location = G2B @ Vector(loc); d.rotation_euler = rot; return d
    hull.location = G2B @ Vector((0, 6.3, 0))
    for sx in (-1, 1):
        for sz in (-1, 1):
            hip = Vector((sx * 1.9, 5.5, sz * 3.1))
            # бедро вниз-вперёд, голень вниз
            dup(thigh, hip, Euler((0, math.radians(55), math.radians(90)), 'XYZ'))
            knee = hip + Vector((0, -math.sin(math.radians(55)) * T, -math.cos(math.radians(55)) * T * (1 if True else 1)))
            dup(shin, (hip.x, hip.y - 2.46, hip.z - 1.72), Euler((0, math.radians(100), math.radians(90)), 'XYZ'))
            dup(pad, (sx * 1.9, 0, sz * 3.1 - 1.1), Euler((0, 0, 0)))
    thigh.hide_render = shin.hide_render = pad.hide_render = True
    sc.render.engine = 'BLENDER_WORKBENCH'; sh = sc.display.shading; sh.light = 'STUDIO'; sh.color_type = 'MATERIAL'; sh.show_cavity = True; sh.cavity_type = 'BOTH'; sh.show_shadows = True
    w = bpy.data.worlds.new('w'); sc.world = w
    cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = 40
    sc.render.resolution_x = 1500; sc.render.resolution_y = 900; sc.render.image_settings.file_format = 'JPEG'
    for i, (pos, look) in enumerate((((19, 7, -17), (0, 4.5, -1)), ((-16, 10, 16), (0, 4.5, 0)), ((7, 5, -19), (0, 5.5, -6)))):
        co.location = G2B @ Vector(pos); d = (G2B @ Vector(look)) - co.location; co.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = A[1].replace('.jpg', '%d.jpg' % i); bpy.ops.render.render(write_still=True)
