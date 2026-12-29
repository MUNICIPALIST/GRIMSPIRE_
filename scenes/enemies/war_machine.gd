class_name WarMachine
extends Monster
## Вражеская техника: танк, вертолёт, зенитка, багги и бомбардировщик.
## Анимаций у моделей нет: колёса, винты и башни крутит скрипт. Это только вид,
## поэтому каждый игрок считает его у себя.

const AIM_RANGE: float = 34.0
const RED_GLOW := Color(1.0, 0.12, 0.05)
const VEHICLE: Shader = preload("res://scenes/vehicles/vehicle.gdshader")
const ARMOR: Shader = preload("res://scenes/enemies/boss_armor.gdshader")
## Навесная броня, делает deploy/vehicles/foe.py (Blender).
const ARMOR_KIT: String = "res://assets/models/monsters/foe_kit.glb"

static var _paints: Dictionary[String, ShaderMaterial] = {}
static var _plate: ShaderMaterial

## Чья навесная броня из набора: Tank, Flak, Raider, Heli, Jet. Пусто — без неё.
@export var kit: String = ""

var _gun: Node3D
var _barrels: Node3D
var _barrel_tip: Node3D
var _last_yaw: float = 0.0


## Красные огни вместо цветных: чужую машину видно сразу.
func _dress(model: Node3D) -> void:
	var red: StandardMaterial3D = null
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in range(1, mesh.mesh.get_surface_count()):
			var lamp := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if lamp == null:
				continue
			if red == null:
				red = lamp.duplicate()
				red.albedo_color = RED_GLOW * 0.4
				red.emission = RED_GLOW
			mesh.set_surface_override_material(i, red)
	pose_model(model)
	_add_armor(model)
	_gun = model.find_child("Yaw")
	if _gun:
		_barrels = _gun.get_node("Pitch")
		_barrel_tip = _barrels.get_node("Muzzle")


## Броня вражеской техники: тот же рисунок листов, что у боссов, поверх запечённых картинок модели.
## Краска одна на все машины одного вида и цвета команды.
func _paint_any(source: Material) -> Material:
	var made := source as ShaderMaterial
	if made == null:
		return super(source)
	var shade: Color = tint if Network.is_bases else Color.WHITE
	var key: String = "%d %s" % [source.get_instance_id(), shade.to_html()]
	if key in _paints:
		return _paints[key]
	var copy: ShaderMaterial = made.duplicate()
	copy.set_shader_parameter("tint", Vector3(shade.r, shade.g, shade.b))
	if made.shader == VEHICLE:
		copy.shader = ARMOR
		copy.set_shader_parameter("is_vehicle", true)
		copy.set_shader_parameter("coat_a", Color(0.27, 0.28, 0.3))
		copy.set_shader_parameter("coat_b", Color(0.1, 0.107, 0.12))
		copy.set_shader_parameter("coat_c", Color(0.4, 0.05, 0.025))
		copy.set_shader_parameter("share_b", 0.4)
		copy.set_shader_parameter("share_c", 0.08)
		copy.set_shader_parameter("splinter", 0.85)
		copy.set_shader_parameter("sheet", Vector2(1.0, 0.62))
		copy.set_shader_parameter("wear", 0.9)
		copy.set_shader_parameter("dirt", 0.8)
	_paints[key] = copy
	return copy


## Таран, экраны, ракетницы: детали набора едут на корпусе, башне и стволе.
## Точки в наборе даны от начала машины, поэтому место сустава вычитается.
func _add_armor(model: Node3D) -> void:
	if kit.is_empty():
		return
	var box: Node = (load(ARMOR_KIT) as PackedScene).instantiate()
	for joint: String in ["Hull", "Yaw", "Pitch"]:
		var source := box.get_node_or_null("%s_%s" % [kit, joint]) as MeshInstance3D
		var holder: Node3D = model.find_child(joint)
		if source == null or holder == null:
			continue
		var place := Vector3.ZERO
		var node: Node3D = holder
		while node != model:
			place += node.position
			node = node.get_parent()
		var part := MeshInstance3D.new()
		part.name = "Armor" + joint
		part.mesh = source.mesh
		part.position = -place
		for i in part.mesh.get_surface_count():
			var look: Material = part.mesh.surface_get_material(i)
			var kind: String = look.resource_name if look else "plate"
			part.set_surface_override_material(i, _get_plate() if kind == "plate" else Carrier._get_looks()[kind])
		holder.add_child(part)
	box.free()


## Краска навесных листов: как у носителя, но пятна мельче — машина меньше.
static func _get_plate() -> ShaderMaterial:
	if _plate == null:
		_plate = Carrier._get_looks()["plate"].duplicate()
		_plate.set_shader_parameter("paint", Color(0.3, 0.31, 0.33))
		_plate.set_shader_parameter("splinter", 1.1)
		_plate.set_shader_parameter("share_c", 0.05)
		_plate.set_shader_parameter("panel", 0.85)
	return _plate


## Энциклопедия сама зовёт pose_model после покраски: второй раз не нужно.
func pose_model(shown: Node3D) -> void:
	if not shown.has_meta("is_posed"):
		shown.set_meta("is_posed", true)
		_add_parts(shown)


## Берёт деталь из набора и красит её красками носителя. glow — свой светящийся материал.
static func add_kit_part(kit_scene: Node, part_name: String, parent: Node3D, glow_look: Material = null) -> void:
	var source := kit_scene.get_node_or_null(part_name) as MeshInstance3D
	if source == null or source.mesh == null:
		return
	var looks: Dictionary = Carrier._get_looks()
	var part := MeshInstance3D.new()
	part.mesh = source.mesh
	for i in part.mesh.get_surface_count():
		var look: Material = part.mesh.surface_get_material(i)
		var kind: String = look.resource_name if look else "plate"
		part.set_surface_override_material(i, glow_look if glow_look and kind == "glow" else looks.get(kind, looks["plate"]))
	parent.add_child(part)


## Недостающие части: гусеницы, колёса, пламя.
func _add_parts(_shown: Node3D) -> void:
	pass


func _process(delta: float) -> void:
	super(delta)
	if state == State.DEAD or Network.mode == Network.Mode.SERVER:
		return
	var turned: float = angle_difference(_last_yaw, _visual.rotation.y)
	_last_yaw = _visual.rotation.y
	_move_parts(delta, velocity.dot(-_visual.global_basis.z.normalized()), turned)
	if _gun:
		_turn_turret(delta)


## Наследники крутят здесь колёса и винты. speed — вперёд, метров в секунду.
func _move_parts(_delta: float, _speed: float, _turned: float) -> void:
	pass


## Башня следит за ближайшим героем, а без него смотрит вперёд.
func _turn_turret(delta: float) -> void:
	var hero: Player = _find_near_hero()
	var yaw: float = 0.0
	var pitch: float = 0.0
	if hero:
		var way: Vector3 = _gun.global_position.direction_to(hero.get_aim_point())
		yaw = atan2(-way.x, -way.z) - _visual.global_rotation.y
		pitch = clampf(asin(clampf(way.y, -1.0, 1.0)), -0.5, 1.2)
	var weight: float = 1.0 - exp(-4.0 * delta)
	_gun.rotation.y = lerp_angle(_gun.rotation.y, yaw, weight)
	_barrels.rotation.x = lerp_angle(_barrels.rotation.x, pitch, weight)


func _find_near_hero() -> Player:
	var best: Player = null
	var best_distance: float = AIM_RANGE
	for hero: Player in get_tree().get_nodes_in_group("player"):
		var distance: float = hero.global_position.distance_to(global_position)
		if hero.team != team and hero.health.is_alive() and not hero.is_hidden and distance < best_distance:
			best = hero
			best_distance = distance
	return best


## Дуло на экране. На сервере модели нет, там точка примерная.
func _get_tip() -> Vector3:
	return _barrel_tip.global_position if _barrel_tip else _muzzle.global_position


func _is_machine() -> bool:
	return true
