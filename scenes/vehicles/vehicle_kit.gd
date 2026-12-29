class_name VehicleKit
## Навесные детали техники героев: броневые листы, канистры, скатки, камеры, решётки.
## Модель — hero_kit.glb, лепит deploy/vehicles/hero_kit.py. Только вид: столкновений у них нет,
## на сервере их не создают.

const KIT: PackedScene = preload("res://assets/models/vehicles/hero_kit.glb")
## Дальше мелочей всё равно не видно.
const SIGHT: float = 110.0
## Краска узлов и брезента: цвет, шероховатость, металличность.
const CLOTHS: Dictionary[String, Array] = {
	"plate": [Color(0.485, 0.485, 0.485), 0.62, 0.1],
	"dark": [Color(0.16, 0.165, 0.175), 0.55, 0.6],
	"trim": [Color(0.4, 0.36, 0.25), 0.95, 0.0],
}

static var _paints: Dictionary[String, Material] = {}


## Надевает детали на модель машины. Какие — видно по имени её файла: tank.glb → Tank_Hull, Tank_Yaw.
static func dress(model: Node3D) -> void:
	if Network.mode == Network.Mode.SERVER or model.scene_file_path == "":
		return
	var kind: String = model.scene_file_path.get_file().get_basename().capitalize()
	var box: Node = KIT.instantiate()
	for joint: String in ["Hull", "Yaw", "Pitch"]:
		var source := box.get_node_or_null("%s_%s" % [kind, joint]) as MeshInstance3D
		var holder: Node3D = model.find_child(joint)
		if source == null or holder == null:
			continue
		var part := MeshInstance3D.new()
		part.name = "Kit" + joint
		part.mesh = source.mesh
		# Точки набора даны от начала машины, поэтому место сустава вычитается.
		var node: Node3D = holder
		while node != model:
			part.position -= node.position
			node = node.get_parent()
		for i in part.mesh.get_surface_count():
			part.set_surface_override_material(i, _get_paint(kind.to_lower(), part.mesh.surface_get_material(i).resource_name))
		part.visibility_range_end = SIGHT
		holder.add_child(part)
	box.free()


## Броня красится тем же камуфляжем, что и сама машина, свет берётся её же.
static func _get_paint(kind: String, look: String) -> Material:
	var key: String = kind + look
	if key in _paints:
		return _paints[key]
	var paint: Material = load("res://assets/models/vehicles/%s_%s.tres" % [kind, "glow" if look == "glow" else "metal"])
	if look != "glow":
		var metal: ShaderMaterial = paint.duplicate()
		var cloth: Array = CLOTHS[look]
		metal.set_shader_parameter("albedo_texture", _make_spot(cloth[0]))
		metal.set_shader_parameter("orm_texture", _make_spot(Color(1.0, cloth[1], cloth[2])))
		metal.set_shader_parameter("normal_texture", _make_spot(Color(0.5, 0.5, 1.0)))
		if look != "plate":
			metal.set_shader_parameter("camo", 0.0)
			metal.set_shader_parameter("wear", 0.35)
		paint = metal
	_paints[key] = paint
	return paint


## Картинка в один цвет: у набора нет развёртки, рисунок даёт сам шейдер.
static func _make_spot(color: Color) -> ImageTexture:
	var image: Image = Image.create(4, 4, false, Image.FORMAT_RGB8)
	image.fill(color)
	return ImageTexture.create_from_image(image)
