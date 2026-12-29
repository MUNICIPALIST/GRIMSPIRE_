class_name WarMachine
extends Monster
## Вражеская техника: танк, вертолёт, зенитка, багги и бомбардировщик.
## Анимаций у моделей нет: колёса, винты и башни крутит скрипт. Это только вид,
## поэтому каждый игрок считает его у себя.

const AIM_RANGE: float = 34.0
const RED_GLOW := Color(1.0, 0.12, 0.05)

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
	_gun = model.find_child("Yaw")
	if _gun:
		_barrels = _gun.get_node("Pitch")
		_barrel_tip = _barrels.get_node("Muzzle")


## Своя окраска вражеской техники: тёмная сталь, чёрные пятна и красные метки вместо хаки героев.
## В «базах» бойцов красит цвет команды, там окраска прежняя.
func _paint_any(source: Material) -> Material:
	var copy: Material = super(source)
	if copy is ShaderMaterial and not Network.is_bases:
		copy.set_shader_parameter("tint", Vector3.ONE)
		copy.set_shader_parameter("camo", 1.0)
		copy.set_shader_parameter("camo_a", Color(0.1, 0.105, 0.12))
		copy.set_shader_parameter("camo_b", Color(0.045, 0.045, 0.055))
		copy.set_shader_parameter("camo_c", Color(0.3, 0.035, 0.025))
		copy.set_shader_parameter("camo_scale", 0.4)
		copy.set_shader_parameter("dirt", 0.3)
		copy.set_shader_parameter("wear", 1.0)
		copy.set_shader_parameter("coat_from", 0.03)
		copy.set_shader_parameter("coat_vivid", 0.62)
		copy.set_shader_parameter("coat_bright", 0.11)
		copy.set_shader_parameter("mark", Color(0.75, 0.08, 0.04))
	return copy


## Энциклопедия сама зовёт pose_model после покраски: второй раз не нужно.
func pose_model(shown: Node3D) -> void:
	if not shown.has_meta("is_posed"):
		shown.set_meta("is_posed", true)
		_add_parts(shown)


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
