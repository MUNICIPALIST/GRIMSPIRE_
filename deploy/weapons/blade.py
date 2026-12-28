# Энергоклинок «Дуга»: рукоять, вилка у основания и плоское световое лезвие.
# Запуск: blender -b -P deploy/weapons/blade.py -- <куда положить blade.glb>
# Оси Blender: клинок идёт вдоль +Y (в Godot это «вперёд», минус Z), рукоять у нуля.
import bpy, bmesh, sys, math
from mathutils import Vector, Matrix

out = sys.argv[sys.argv.index('--') + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)

metal = bpy.data.materials.new('g_atlas')
glow = bpy.data.materials.new('t_glow')


def new_object(name, bm, material, parent):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    return obj


def tube(bm, y0, y1, r0, r1, sides=16, caps=True):
    """Труба вдоль Y: от y0 до y1, радиусы на концах."""
    turn = Matrix.Rotation(math.radians(-90), 4, 'X')
    made = bmesh.ops.create_cone(bm, cap_ends=caps, segments=sides, radius1=r0, radius2=r1, depth=abs(y1 - y0))
    bmesh.ops.transform(bm, matrix=Matrix.Translation((0, (y0 + y1) / 2, 0)) @ turn, verts=made['verts'])


def box(bm, center, size, turn=None):
    made = bmesh.ops.create_cube(bm, size=1.0)
    matrix = Matrix.Translation(center) @ (turn or Matrix.Identity(4)) @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.transform(bm, matrix=matrix, verts=made['verts'])


model = bpy.data.objects.new('Model', None)
module = bpy.data.objects.new('Module', None)
for node in (model, module):
    bpy.context.scene.collection.objects.link(node)
module.parent = model

# --- Рукоять ---
bm = bmesh.new()
tube(bm, -0.07, -0.045, 0.024, 0.03)           # навершие
tube(bm, -0.045, 0.0, 0.03, 0.023)
tube(bm, 0.0, 0.2, 0.021, 0.021, 12)           # хват
for i in range(7):                             # рёбра хвата
    y = 0.012 + i * 0.028
    tube(bm, y, y + 0.012, 0.0245, 0.0245, 12)
tube(bm, 0.2, 0.225, 0.024, 0.034)             # воротник излучателя
tube(bm, 0.225, 0.262, 0.034, 0.034)
tube(bm, 0.262, 0.275, 0.034, 0.026)
for side in (-1, 1):                           # вилка: два зубца по бокам лезвия
    box(bm, (side * 0.041, 0.3, 0), (0.014, 0.09, 0.022))
    box(bm, (side * 0.036, 0.355, 0), (0.012, 0.04, 0.016), Matrix.Rotation(side * 0.35, 4, 'Z'))
    box(bm, (side * 0.03, 0.24, 0), (0.03, 0.03, 0.05))    # пластины охлаждения
for k in range(4):                             # рёбра воротника
    a = k * math.pi / 2 + math.pi / 4
    box(bm, (math.cos(a) * 0.036, 0.243, math.sin(a) * 0.036), (0.008, 0.03, 0.008))
new_object('Body', bm, metal, module)

# --- Переключатель: в игре он дёргается, как затвор ---
bm = bmesh.new()
box(bm, (0.0, 0.16, 0.026), (0.014, 0.034, 0.012))
new_object('Bolt', bm, metal, module)

# --- Элемент питания в навершии ---
bm = bmesh.new()
tube(bm, -0.035, 0.035, 0.019, 0.019, 12)
tube(bm, -0.045, -0.035, 0.014, 0.019, 12)
cell = new_object('Mag', bm, metal, module)
cell.location = (0, -0.105, 0)

# --- Светящиеся полосы на рукояти ---
bm = bmesh.new()
tube(bm, 0.229, 0.236, 0.0352, 0.0352, 16, False)
tube(bm, 0.25, 0.257, 0.0352, 0.0352, 16, False)
tube(bm, -0.052, -0.047, 0.0305, 0.0305, 16, False)
new_object('Lines', bm, glow, module)

# --- Лезвие: плоский ромб в сечении, к концу сходится в остриё ---
bm = bmesh.new()
rows = [(0.268, 0.016, 0.006), (0.3, 0.027, 0.008), (1.18, 0.024, 0.007), (1.3, 0.017, 0.005), (1.38, 0.0, 0.0)]
rings = []
for y, half_width, half_thick in rows:
    if half_width == 0.0:
        rings.append([bm.verts.new((0, y, 0))])
    else:
        rings.append([bm.verts.new(p) for p in ((half_width, y, 0), (0, y, half_thick), (-half_width, y, 0), (0, y, -half_thick))])
for a, b in zip(rings, rings[1:]):
    for i in range(4):
        if len(b) == 1:
            bm.faces.new((a[i], a[(i + 1) % 4], b[0]))
        else:
            bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
bm.faces.new(reversed(rings[0]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
new_object('Blade', bm, glow, module)

tip = bpy.data.objects.new('Tip', None)
bpy.context.scene.collection.objects.link(tip)
tip.parent = module
tip.location = (0, 1.38, 0)

for obj in bpy.data.objects:
    if obj.type == 'MESH' and obj.name != 'Blade':
        for poly in obj.data.polygons:
            poly.use_smooth = True
        obj.modifiers.new('Edge', 'EDGE_SPLIT').split_angle = math.radians(40)

bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_apply=True, export_yup=True)
print('MARK сохранено', out)
