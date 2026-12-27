"""Воздушные враги: «Оса», «Коршун», «Скат». Координаты как в Godot:
x вправо, y вверх, z назад (нос смотрит в -z). Запуск: blender -b -P air.py -- out.glb [preview.jpg]"""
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
    def poly(self, pts, thick, y=0.0, mat='plate', bevel=.03, rot=(0, 0, 0), pos=(0, 0, 0), lift=None):
        # плита по контуру в плоскости xz; lift(x, z) приподнимает точки (крыло с изломом)
        b = bmesh.new(); top = []; bot = []
        for (x, z) in pts:
            h = lift(x, z) if lift else 0.0
            top.append(b.verts.new((x, -z, y + h + thick / 2))); bot.append(b.verts.new((x, -z, y + h - thick / 2)))
        n = len(pts)
        b.faces.new(top); b.faces.new(bot[::-1])
        for i in range(n): b.faces.new((top[i], bot[i], bot[(i + 1) % n], top[(i + 1) % n]))
        bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
        if bevel: bmesh.ops.bevel(b, geom=b.edges[:], offset=min(bevel, thick * .35), segments=1, affect='EDGES')
        self._add(b, mat, pos, rot)
    def mirror(self, fn):
        for s in (-1, 1): fn(s)
    def done(self):
        me = bpy.data.meshes.new(self.name); self.bm.to_mesh(me); self.bm.free()
        for n in ORDER: me.materials.append(MATS[n])
        o = bpy.data.objects.new(self.name, me); bpy.context.scene.collection.objects.link(o); return o


def wing(p, s, pts, thick, y=0.0, mat='plate', lift=None):
    q = [(s * x, z) for x, z in pts]
    p.poly(q if s > 0 else q[::-1], thick, y, mat, lift=lift)

OUT = []
# ---------------- «Оса»: лёгкий перехватчик, размах 2.6 м ----------------
w = Part('Wasp')
w.box((.46, .4, 2.0), (0, 0, 0), bevel=.1, taper=(.7, 1))
w.box((.3, .26, .9), (0, .02, -1.3), bevel=.08, taper=(.6, .8))                 # нос
w.box((.26, .16, .7), (0, .24, -.35), 'dark', bevel=.06, taper=(.6, .7))        # фонарь-датчик
w.box((.2, .05, .3), (0, .31, -.5), 'glow', bevel=0)
for s in (-1, 1):
    wing(w, s, [(.2, -.5), (1.3, .25), (1.3, .6), (.2, .55)], .07)             # крыло назад
    wing(w, s, [(.5, -.2), (1.0, .15), (1.0, .3), (.5, .25)], .03, .05, 'trim')
    w.box((.07, .4, .5), (s * 1.3, .12, .5), bevel=.02, taper=(1, .5))           # законцовка
    w.cyl(.05, .9, (s * .75, -.08, -.25), 'dark', (90, 0, 0), 8)                # стволы под крылом
    w.cyl(.07, .25, (s * .75, -.08, .1), 'plate', (90, 0, 0), 8)
    w.cyl(.17, .7, (s * .3, .05, .95), 'plate', (90, 0, 0), 12)                 # двигатели
    w.cyl(.13, .06, (s * .3, .05, 1.31), 'glow', (90, 0, 0), 10, bevel=0)
    w.box((.05, .45, .5), (s * .3, .32, 1.0), bevel=.02, rot=(0, 0, s * -22), taper=(1, .5))   # кили
    w.box((.05, .05, .4), (s * .24, .0, -1.0), 'glow', bevel=0)
w.cyl(.04, .5, (0, -.2, -1.2), 'dark', (90, 0, 0), 8)
OUT.append(w.done())
# ---------------- «Коршун»: летающая бомба, размах 2.4 м ----------------
k = Part('Kite')
k.cyl(.42, 1.1, (0, 0, -.5), 'plate', (90, 0, 0), 16, r2=.3)                     # боевая часть
k.cyl(.3, .5, (0, 0, -1.25), 'trim', (90, 0, 0), 16, r2=.12)
k.cyl(.12, .2, (0, 0, -1.55), 'glow', (90, 0, 0), 10, r2=.04)
for i in range(3): k.cyl(.44 - i * .02, .06, (0, 0, -.2 - i * .3), 'trim' if i == 1 else 'dark', (90, 0, 0), 16, bevel=.01)
k.cyl(.33, 1.0, (0, 0, .5), 'dark', (90, 0, 0), 14, r2=.26)
k.cyl(.22, .1, (0, 0, 1.02), 'glow', (90, 0, 0), 12, bevel=0)
for s in (-1, 1):
    wing(k, s, [(.25, -.6), (1.2, .7), (1.2, .95), (.25, .9)], .06)
    wing(k, s, [(.3, .5), (1.2, .78), (1.2, .9), (.3, .8)], .03, .04, 'trim')
    k.box((.05, .5, .45), (s * 1.2, .15, .82), bevel=.02, taper=(1, .5))
    k.box((.06, .06, .5), (s * .46, 0, -.5), 'glow', bevel=0)
    for z in (-.7, -.3): k.bolts([(s * .44, .0, z)], .05, 'dark')
k.box((.05, .55, .5), (0, .45, .7), bevel=.02, taper=(1, .45))
for a in range(6):
    t = a * math.tau / 6; k.box((.05, .16, .3), (math.cos(t) * .38, math.sin(t) * .38, .95), 'dark', rot=(0, 0, math.degrees(t) + 90), bevel=.01)
OUT.append(k.done())
# ---------------- «Скат»: тяжёлое летающее крыло, размах 9 м ----------------
m = Part('Manta')
lift = lambda x, z: -abs(x) * .09
m.poly([(-1.3, -2.6), (1.3, -2.6), (1.9, .4), (1.4, 2.4), (-1.4, 2.4), (-1.9, .4)], .9, .0, bevel=.2)     # центроплан
m.poly([(-.8, -2.0), (.8, -2.0), (1.1, .2), (.8, 1.8), (-.8, 1.8), (-1.1, .2)], .5, .6, bevel=.14)
m.box((.9, .3, 1.2), (0, .95, -.6), 'dark', bevel=.08, taper=(.7, .7)); m.box((.7, .08, .06), (0, .98, -1.2), 'glow', bevel=0)
m.box((1.3, .5, 1.4), (0, -.1, -3.0), bevel=.15, taper=(.6, .5)); m.box((.9, .12, .08), (0, .05, -3.68), 'glow', bevel=0)
for s in (-1, 1):
    wing(m, s, [(1.7, -1.6), (4.5, .9), (4.5, 1.9), (3.0, 2.2), (1.4, 2.3)], .28, .0, lift=lift)
    wing(m, s, [(2.0, -.9), (4.2, 1.0), (4.2, 1.3), (2.0, -.4)], .06, .2, 'trim', lift=lift)
    m.box((.14, .9, 1.3), (s * 4.5, -.15, 1.4), bevel=.04, taper=(1, .6))                                  # законцовки вниз
    m.box((.1, .1, 1.0), (s * 4.58, -.4, 1.4), 'glow', bevel=0)
    m.cyl(1.0, .34, (s * 2.75, -.22, 1.1), 'plate', seg=22, bevel=.06)                                     # кольца вентиляторов
    m.cyl(.86, .4, (s * 2.75, -.22, 1.1), 'dark', seg=22, bevel=.02)
    m.cyl(.2, .44, (s * 2.75, -.22, 1.1), 'trim', seg=10)
    for a in range(3): m.box((1.7, .03, .1), (s * 2.75, -.1, 1.1), 'plate', rot=(0, a * 60, 0), bevel=0)   # решётка
    m.cyl(.42, 1.6, (s * .75, .15, 2.4), 'plate', (90, 0, 0), 16); m.cyl(.34, .08, (s * .75, .15, 3.22), 'glow', (90, 0, 0), 14, bevel=0)
    m.box((.1, 1.0, 1.1), (s * 1.2, .9, 1.9), bevel=.04, rot=(0, 0, s * -18), taper=(1, .5))               # кили
    m.cyl(.16, .7, (s * 1.3, -.6, -1.6), 'plate', (90, 0, 0), 10); m.cyl(.07, 1.8, (s * 1.3, -.6, -2.6), 'dark', (90, 0, 0), 8)   # пушки
    m.box((.5, .3, 2.2), (s * .9, -.55, .2), 'dark', bevel=.08)                                            # бомбовые кассеты
    for z in (-.6, 0, .6): m.cyl(.16, .5, (s * .9, -.75, .2 + z), 'trim', (90, 0, 0), 8)
    for i in range(5): m.bolts([(s * (1.5 + i * .1), .47, -1.4 + i * .8)], .06, 'dark', axis=(0, 0, 0))
    for i in range(4): m.box((.5, .04, .08), (s * .55, .87, .4 + i * .2), 'dark', rot=(20, 0, 0), bevel=0)
m.cyl(.5, .3, (0, -.55, -.9), 'plate', seg=14); m.cyl(.3, .4, (0, -.85, -.9), 'dark', seg=12); m.cyl(.12, 1.6, (0, -.9, -1.7), 'dark', (90, 0, 0), 10)
m.cyl(.04, 1.4, (.5, 1.5, 1.2), 'dark', seg=6); m.box((.08, .08, .08), (.5, 2.2, 1.2), 'glow', bevel=0)
OUT.append(m.done())
# винты «Ската»: отдельные детали, крутит скрипт
for s, n in ((-1, 'FanL'), (1, 'FanR')):
    f = Part(n)
    for a in range(5): f.box((.78, .03, .2), (math.cos(a * math.tau / 5) * .45, 0, math.sin(a * math.tau / 5) * .45), 'plate', rot=(18, -math.degrees(a * math.tau / 5), 0), bevel=0)
    o = f.done(); o.location = G2B @ Vector((s * 2.75, -.28, 1.1)); OUT.append(o)
print('треугольников', {o.name: len(o.data.polygons) for o in OUT})
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=A[0], export_format='GLB', export_apply=True, export_yup=True, export_tangents=False)
if len(A) > 1:
    sc = bpy.context.scene
    bpy.data.objects['Wasp'].location = G2B @ Vector((-5, 0, -3)); bpy.data.objects['Kite'].location = G2B @ Vector((-5, 0, 2))
    sc.render.engine = 'BLENDER_WORKBENCH'; sh = sc.display.shading; sh.light = 'STUDIO'; sh.color_type = 'MATERIAL'; sh.show_cavity = True; sh.cavity_type = 'BOTH'; sh.show_shadows = True
    sc.world = bpy.data.worlds.new('w')
    cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = 40
    sc.render.resolution_x = 1500; sc.render.resolution_y = 900; sc.render.image_settings.file_format = 'JPEG'
    for i, (pos, look) in enumerate((((7, 6, -11), (-1, 0, 0)), ((-9, 3, -8), (-3, 0, 0)), ((6, -4, -9), (0, 0, 0)))):
        co.location = G2B @ Vector(pos); d = (G2B @ Vector(look)) - co.location; co.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = A[1].replace('.jpg', '%d.jpg' % i); bpy.ops.render.render(write_still=True)
