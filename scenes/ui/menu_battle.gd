class_name MenuBattle
extends SubViewportContainer
## Живой бой за главным меню: башни и техника стреляют, над полем проходят самолёты,
## вдали стоят великаны. Только вид: настоящих врагов, урона и звуков здесь нет.
## Сцена своя и маленькая, уровень игры для неё не грузится.

const BEAM: PackedScene = preload("res://scenes/weapons/laser_beam.tscn")
const TRACER: Material = preload("res://scenes/defense/tracer.tres")
const MODELS: String = "res://assets/models/"
## Свои слева, враги справа: модель, место, поворот, размер.
const DEFENDERS: Array[Array] = [
	["turrets/gun.glb", Vector3(-9, 0, 4), 1.3, 1.5],
	["turrets/rail.glb", Vector3(-13, 0, -5), 1.2, 1.5],
	["turrets/rocket.glb", Vector3(-17, 0, 9), 1.5, 1.5],
	["vehicles/tank.glb", Vector3(-6, 0, -12), -1.75, 1.0],
	["vehicles/arty.glb", Vector3(-24, 0, -16), -1.6, 1.0],
]
const ATTACKERS: Array[Array] = [
	["vehicles/tank.glb", Vector3(26, 0, -6), 1.5, 1.0],
	["vehicles/tank.glb", Vector3(36, 0, 5), 1.65, 1.0],
	["vehicles/flak.glb", Vector3(40, 0, -16), 1.5, 1.0],
	["monsters/siege.glb", Vector3(44, 0, 12), 1.57, 1.0],
	["monsters/titan.glb", Vector3(46, 0, -26), 1.2, 1.0],
	["monsters/dread.glb", Vector3(62, 0, -2), 1.5, 1.0],
]
## Что стоит на поле: скалы на горизонте, камни, заграждения и портал, из которого идут враги.
const SCENERY: Array[Array] = [
	["snow_base/ridge.glb", Vector3(70, 0, -60), 0.4, 1.6],
	["snow_base/ridge.glb", Vector3(110, 0, -20), 1.9, 1.8],
	["snow_base/ridge.glb", Vector3(20, 0, -70), -0.3, 1.5],
	["snow_base/ridge.glb", Vector3(120, 0, 30), 2.6, 1.6],
	["center_base/portal.glb", Vector3(78, 0, -14), 1.57, 1.6],
	["snow_base/stone_a.glb", Vector3(8, 0, -3), 0.5, 1.4],
	["snow_base/stone_b.glb", Vector3(19, 0, 9), 2.1, 1.2],
	["snow_base/stone_c.glb", Vector3(30, 0, -14), 1.1, 1.7],
	["snow_base/stone_a.glb", Vector3(-2, 0, 12), 3.0, 1.0],
	["snow_base/stone_b.glb", Vector3(44, 0, 20), 0.2, 1.8],
	["snow_base/stone_c.glb", Vector3(4, 0, -22), 4.0, 2.0],
	["snow_base/stone_a.glb", Vector3(56, 0, -34), 1.7, 2.2],
	["center_base/barricade.glb", Vector3(-4, 0, 2), 1.4, 1.2],
	["center_base/barricade.glb", Vector3(-6, 0, -6), 1.7, 1.2],
	["center_base/barricade.glb", Vector3(-3, 0, 9), 1.3, 1.2],
]
## Враги медленно ползут вперёд и возвращаются назад, когда подошли близко.
const ADVANCE: float = 1.1
const FRONT: float = 12.0
const CAMERA_PLACE := Vector3(-14.0, 3.6, 22.0)
const CAMERA_LOOK := Vector3(14.0, 3.5, -4.0)

var _world: Node3D
var _camera: Camera3D
var _defenders: Array[Node3D] = []
var _attackers: Array[Node3D] = []
var _starts: Array[Vector3] = []
var _fliers: Array[Node3D] = []
var _rotors: Array[Node3D] = []
var _shot_wait: float = 0.5
var _blast_wait: float = 1.5
var _jet_wait: float = 4.0
var _time: float = 0.0
var _shake: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stretch = true
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_2X
	add_child(view)
	_world = Node3D.new()
	view.add_child(_world)
	_build_scenery()
	for row: Array in SCENERY:
		_add_model(row)
	for row: Array in DEFENDERS:
		_defenders.append(_add_model(row))
	for row: Array in ATTACKERS:
		_attackers.append(_add_model(row))
		_starts.append(row[1])
	for i in 2:
		var heli: Node3D = _add_model(["vehicles/heli.glb", Vector3(-4.0 + i * 22.0, 9.0 + i * 3.0, -20.0 - i * 9.0), -1.4, 1.0])
		_fliers.append(heli)
		for joint: String in ["RotorJoint", "TailRotorJoint"]:
			var rotor: Node3D = heli.find_child(joint)
			if rotor:
				_rotors.append(rotor)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 1.2).set_delay(0.4)


func _build_scenery() -> void:
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color(0.42, 0.43, 0.46)
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color(0.5, 0.52, 0.56)
	sky.ambient_light_energy = 1.0
	sky.fog_enabled = true
	sky.fog_light_color = Color(0.42, 0.43, 0.46)
	sky.fog_density = 0.0055
	sky.glow_enabled = true
	sky.glow_intensity = 0.7
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var holder := WorldEnvironment.new()
	holder.environment = sky
	_world.add_child(holder)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.5, 2.3, 0.0)
	sun.light_energy = 2.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	_world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.5, 0.5, 0.52)
	soil.roughness = 0.95
	var grain := NoiseTexture2D.new()
	grain.seamless = true
	grain.noise = FastNoiseLite.new()
	soil.albedo_texture = grain
	soil.uv1_scale = Vector3(40, 40, 1)
	plane.material = soil
	ground.mesh = plane
	_world.add_child(ground)
	_camera = Camera3D.new()
	_camera.fov = 52.0
	_camera.far = 400.0
	_world.add_child(_camera)
	_camera.look_at_from_position(CAMERA_PLACE, CAMERA_LOOK)
	_camera.current = true


func _add_model(row: Array) -> Node3D:
	var model: Node3D = (load(MODELS + row[0]) as PackedScene).instantiate()
	_world.add_child(model)
	model.position = row[1]
	model.rotation.y = row[2]
	model.scale = Vector3.ONE * row[3]
	return model


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_move(delta)
	_shot_wait -= delta
	if _shot_wait <= 0.0:
		_shot_wait = randf_range(0.05, 0.22)
		_shoot()
	_blast_wait -= delta
	if _blast_wait <= 0.0:
		_blast_wait = randf_range(0.7, 2.1)
		_explode(Vector3(randf_range(2.0, 46.0), 0.6, randf_range(-22.0, 14.0)), randf_range(1.0, 2.4))
	_jet_wait -= delta
	if _jet_wait <= 0.0:
		_jet_wait = randf_range(9.0, 15.0)
		_send_jet()
	_shake = maxf(_shake - delta * 1.6, 0.0)
	var drift := Vector3(sin(_time * 0.11) * 2.2, sin(_time * 0.17) * 0.5, cos(_time * 0.09) * 1.4)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _shake * 0.12
	_camera.look_at_from_position(CAMERA_PLACE + drift + jolt, CAMERA_LOOK + jolt * 3.0)


func _move(delta: float) -> void:
	for i in _attackers.size():
		var each: Node3D = _attackers[i]
		# Великаны вдали почти стоят, техника идёт быстрее.
		var pace: float = ADVANCE * (0.25 if _starts[i].x > 50.0 else 1.0)
		each.position.x -= pace * delta
		if each.position.x < FRONT:
			_explode(each.position + Vector3.UP, 2.6)
			each.position = _starts[i] + Vector3(randf_range(10.0, 24.0), 0.0, randf_range(-4.0, 4.0))
	for i in _fliers.size():
		var heli: Node3D = _fliers[i]
		heli.position.y += sin(_time * 0.9 + i * 2.0) * 0.35 * delta
		heli.position.x += cos(_time * 0.23 + i) * 1.6 * delta
		heli.rotation.z = sin(_time * 0.5 + i) * 0.06
	for rotor: Node3D in _rotors:
		rotor.rotate_object_local(Vector3.UP if rotor.name == &"RotorJoint" else Vector3.RIGHT, 38.0 * delta)


## Очередь: кто-то из своих бьёт по врагу или враг отвечает.
func _shoot() -> void:
	var is_ours: bool = randf() < 0.7
	var shooters: Array[Node3D] = (_defenders + _fliers) if is_ours else _attackers.slice(0, 4)
	var targets: Array[Node3D] = _attackers if is_ours else _defenders
	var from: Vector3 = shooters.pick_random().global_position + Vector3.UP * 2.2
	var to: Vector3 = targets.pick_random().global_position + Vector3(randf_range(-2, 2), randf_range(0.4, 3.0), randf_range(-2, 2))
	var beam: LaserBeam = BEAM.instantiate()
	_world.add_child(beam)
	beam.set_look(TRACER, 1.6)
	beam.show_between(from, to)
	if randf() < 0.5:
		Impact.burst(get_tree(), to, from.direction_to(to) * -1.0, 2.0)


func _explode(point: Vector3, size: float) -> void:
	Blast.burst(self, point, size, Blast.Look.FIRE if randf() < 0.75 else Blast.Look.PLASMA)
	_shake = maxf(_shake, clampf(size * 14.0 / _camera.global_position.distance_to(point), 0.0, 1.0))


## Штурмовик проходит над полем и оставляет за собой цепочку взрывов.
func _send_jet() -> void:
	var jet: Node3D = _add_model(["vehicles/jet.glb", Vector3(-70, 16, randf_range(-26.0, -6.0)), -PI * 0.5, 1.0])
	var line: float = jet.position.z
	var flight: Tween = jet.create_tween()
	flight.tween_property(jet, "position:x", 190.0, 4.2)
	flight.tween_callback(jet.queue_free)
	var bombs: Tween = create_tween()
	bombs.tween_interval(1.5)
	for i in 5:
		bombs.tween_callback(_explode.bind(Vector3(12.0 + i * 8.0, 0.6, line + randf_range(-2.0, 2.0)), 2.2))
		bombs.tween_interval(0.16)
