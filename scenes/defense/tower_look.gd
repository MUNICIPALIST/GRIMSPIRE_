class_name TowerLook
extends RefCounted
## Краски командной вышки. Текстур у неё нет: листы, заклёпки и износ рисует тот же
## шейдер, что и броню носителя. Цвет команды — в свете и в метках на броне.

const MODEL: PackedScene = preload("res://assets/models/center_base/command.glb")
const METAL: Shader = preload("res://scenes/enemies/carrier_metal.gdshader")
const GLASS: Shader = preload("res://scenes/defense/tower_glass.gdshader")
## Из чего состоит рубка. Всё остальное в модели — крепость под ней.
const CABIN: Array[String] = ["Shell", "Frame", "Glass", "Guns", "Table", "Mast", "Crown", "Halo"]

static var _looks: Dictionary[int, Dictionary] = {}


static func get_glow(team: int) -> Color:
	if team == Team.BLUE:
		return Color(0.25, 0.75, 1.0)
	return Color(1.0, 0.1, 0.03) if team == Team.RED else Team.COLORS[team]


## Одни краски на всю команду.
static func get_looks(team: int) -> Dictionary:
	if _looks.has(team):
		return _looks[team]
	var own: Color = get_glow(team)
	var looks: Dictionary = {}
	# Краска и ширина листа. Броня в два тона с метками цвета команды.
	for row: Array in [["plate", Color(0.2, 0.215, 0.24), 1.5], ["dark", Color(0.055, 0.058, 0.066), 0.7], ["trim", own.darkened(0.35), 50.0]]:
		var metal := ShaderMaterial.new()
		metal.shader = METAL
		metal.set_shader_parameter("paint", row[1])
		metal.set_shader_parameter("panel", row[2])
		metal.set_shader_parameter("dirt", 0.35)
		metal.set_shader_parameter("wear", 0.45)
		if row[0] == "plate":
			metal.set_shader_parameter("paint_b", Color(0.1, 0.109, 0.128))
			metal.set_shader_parameter("paint_c", own.darkened(0.6))
			metal.set_shader_parameter("share_b", 0.4)
			metal.set_shader_parameter("share_c", 0.05)
			metal.set_shader_parameter("splinter", 0.3)
		looks[row[0]] = metal
	var glow := StandardMaterial3D.new()
	glow.albedo_color = own.darkened(0.7)
	glow.emission_enabled = true
	glow.emission = own
	glow.emission_energy_multiplier = 2.6
	glow.set_meta(Toaster.KEEP, true)
	looks["glow"] = glow
	_looks[team] = looks
	return looks


static func dress(part: MeshInstance3D, team: int) -> void:
	for i in part.mesh.get_surface_count():
		var source: Material = part.mesh.surface_get_material(i)
		var look: Material = get_looks(team).get(source.resource_name if source else "", null)
		if look:
			part.set_surface_override_material(i, look)


## Вся вышка такого уровня: для магазина и окна базы.
static func create(level: int, team: int = Team.BLUE) -> Node3D:
	var model: Node3D = MODEL.instantiate()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		dress(part, team)
		if part.name in CABIN:
			part.visible = has_part(part.name, level) and part.name != "Glass"
			part.position.y = BaseBridge.FLOOR[level - 1]
		else:
			part.visible = has_part(part.name, level)
	return model


## Стоит ли эта деталь на таком уровне базы.
static func has_part(part: String, level: int) -> bool:
	match part:
		"Cap":
			return level == 1
		"Mast":
			return level in [2, 3, 4]
		"Crown", "Halo":
			return level >= 5
	if part in CABIN:
		return level >= 2
	return not part.begins_with("L") or level >= int(part.substr(1))
