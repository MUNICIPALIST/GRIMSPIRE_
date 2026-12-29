"""Инструменты лепки вражеской техники. Координаты как в Godot: x вправо, y вверх,
z назад (нос смотрит в -z). Берут air.py (летуны) и foe.py (навесная броня)."""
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


def _loft(self, rings, mat='plate', bevel=.03, caps=True):
    """Тело по сечениям: каждое — список точек Godot, во всех поровну."""
    b = bmesh.new(); L = [[b.verts.new(G2B @ Vector(p)) for p in r] for r in rings]; n = len(rings[0])
    for i in range(len(L) - 1):
        for j in range(n):
            q = [L[i][j], L[i][(j + 1) % n], L[i + 1][(j + 1) % n], L[i + 1][j]]
            b.faces.new(q)
    if caps: b.faces.new(L[0][::-1]); b.faces.new(L[-1])
    bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
    bmesh.ops.dissolve_limit(b, angle_limit=.02, verts=b.verts[:], edges=b.edges[:])
    if bevel: bmesh.ops.bevel(b, geom=[e for e in b.edges if e.is_manifold and e.calc_face_angle(0) > .3], offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
    self._raw(b, mat)

def _raw(self, b, mat):
    for f in b.faces: f.material_index = ORDER.index(mat)
    me = bpy.data.meshes.new('t'); b.to_mesh(me); b.free(); self.bm.from_mesh(me); bpy.data.meshes.remove(me)

def _slab(self, pts, thick, mat='plate', bevel=.02):
    """Броневой лист по точкам на поверхности: толщина уходит вдоль нормали в обе стороны."""
    v = [Vector(p) for p in pts]; n = Vector((0, 0, 0))
    for i in range(len(v)): n += (v[i] - v[0]).cross(v[(i + 1) % len(v)] - v[0])
    n = n.normalized() * thick / 2
    self.loft([[p + n for p in v], [p - n for p in v]], mat, bevel)

Part._raw = _raw; Part.loft = _loft; Part.slab = _slab

def oct(z, y, w, h, c=.35, low=1.0, x=0.0):
    """Гранёное сечение корпуса поперёк z: w и h — полуразмеры, c — срез углов, low — ширина низа."""
    k = c * min(w, h)
    return [(x - w * low + k, y - h, z), (x + w * low - k, y - h, z), (x + w, y - h * .15, z), (x + w - k * .2, y + h - k, z),
            (x + w - k * 1.2, y + h, z), (x - w + k * 1.2, y + h, z), (x - w + k * .2, y + h - k, z), (x - w, y - h * .15, z)]

def tube(p, r, inner, h, pos, mat='plate', rot=(0, 0, 0), seg=20):
    """Кольцо. Ось — как у cyl."""
    b = bmesh.new(); R = []
    for rr, z in ((r, -h / 2), (r, h / 2), (inner, h / 2), (inner, -h / 2)):
        R.append([b.verts.new((rr * math.cos(math.tau * i / seg), rr * math.sin(math.tau * i / seg), z)) for i in range(seg)])
    for i in range(4):
        for j in range(seg): b.faces.new((R[i][j], R[i][(j + 1) % seg], R[(i + 1) % 4][(j + 1) % seg], R[(i + 1) % 4][j]))
    bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
    p._add(b, mat, pos, rot)

def render(path, views, size=(1500, 900), lens=40):
    """Быстрый снимок Blender: views — (откуда, куда)."""
    sc = bpy.context.scene; sc.render.engine = 'BLENDER_WORKBENCH'; sh = sc.display.shading; sh.light = 'STUDIO'; sh.color_type = 'MATERIAL'; sh.show_cavity = True; sh.cavity_type = 'BOTH'; sh.show_shadows = True
    for m in MATS: MATS[m].diffuse_color = dict(plate=(.34, .36, .39, 1), dark=(.09, .09, .1, 1), glow=(1, .12, .04, 1), trim=(.6, .28, .06, 1))[m]
    sc.world = bpy.data.worlds.new('w'); cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = lens
    sc.render.resolution_x, sc.render.resolution_y = size; sc.render.image_settings.file_format = 'JPEG'
    for i, (pos, look) in enumerate(views):
        co.location = G2B @ Vector(pos); d = (G2B @ Vector(look)) - co.location; co.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = path.replace('.jpg', '%d.jpg' % i); bpy.ops.render.render(write_still=True)

def export(path):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_apply=True, export_yup=True, export_tangents=False)
