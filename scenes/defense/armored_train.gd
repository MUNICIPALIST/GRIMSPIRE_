class_name ArmoredTrain
extends Node3D
## Бронепоезд: поезд на эстакаде, который команда покупает и улучшает в магазине (B, раздел «База»).
## Ездит по кругу и сам бьёт врагов рядом с рельсами. Где поезд и в кого он попал, решает сервер,
## игроки видят башни на вагонах и лучи. Сам поезд рисует SkyLife.

const GROUP: StringName = &"armored_train"
## Сколько пушек на каждой ступени и какие вагоны их несут.
const GUNS: Array[int] = [0, 3, 6, 9]
const GUN_CARS: Array[int] = [2, 5, 8, 3, 6, 9, 1, 4, 7]
const GUN_DAMAGE: Array[int] = [0, 5, 7, 10]
const GUN_RANGE: float = 75.0
const GUN_INTERVAL: float = 0.5
## Главный калибр на локомотиве, с третьей ступени.
const CANNON_RANK: int = 3
const CANNON_DAMAGE: int = 150
const CANNON_RADIUS: float = 7.0
const CANNON_RANGE: float = 130.0
const CANNON_INTERVAL: float = 7.0
const CANNON_SOUND: AudioStream = preload("res://assets/audio/tank_cannon.wav")
## Как часто сервер напоминает игрокам, где поезд.
const SYNC_TIME: float = 3.0
const BEAM_COLOR := Color(0.45, 0.85, 1.0)

var rank: int = 0
## Путь носа поезда вдоль рельса, метров. У игроков подтягивается к серверному.
var way: float = 0.0

var _gun_time: float = 0.0
var _next_gun: int = 0
var _cannon_time: float = CANNON_INTERVAL
var _sync_time: float = 0.0
var _turrets: Array[Node3D] = []
var _beam_look: StandardMaterial3D
var _sound: AudioStreamPlayer3D


static func find(tree: SceneTree) -> ArmoredTrain:
	return tree.get_first_node_in_group(GROUP) as ArmoredTrain


func _ready() -> void:
	name = "ArmoredTrain"
	add_to_group(GROUP)


## Новая ступень: зовёт CoreGuard у всех.
func set_rank(value: int) -> void:
	rank = clampi(value, 0, GUNS.size() - 1)
	if Network.mode != Network.Mode.SERVER:
		_show_turrets()


## У игроков поезд едет каждый кадр: по шагам физики он дёргался бы на быстром экране.
func _process(delta: float) -> void:
	if Network.mode != Network.Mode.SERVER:
		way = fposmod(way + SkyLife.TRAIN_SPEED * delta, TAU * SkyLife.RAIL_RADIUS)


func _physics_process(delta: float) -> void:
	if Network.mode == Network.Mode.SERVER:
		way = fposmod(way + SkyLife.TRAIN_SPEED * delta, TAU * SkyLife.RAIL_RADIUS)
	if not Network.is_host():
		return
	_sync_time -= delta
	if _sync_time <= 0.0:
		_sync_time = SYNC_TIME
		_set_way.rpc(way)
	if rank <= 0:
		return
	_gun_time -= delta
	if _gun_time <= 0.0:
		# Пушки стреляют по очереди: за GUN_INTERVAL успевают все.
		_gun_time = GUN_INTERVAL / GUNS[rank]
		_next_gun = (_next_gun + 1) % GUNS[rank]
		var from: Vector3 = get_car_place(GUN_CARS[_next_gun]) + Vector3.UP * 4.0
		var victim: Robot = _find_victim(from, GUN_RANGE, false)
		if victim:
			var point: Vector3 = victim.global_position + Vector3.UP * victim.aim_height
			victim.take_damage(GUN_DAMAGE[rank])
			_show_shot.rpc(_next_gun, point)
	if rank < CANNON_RANK:
		return
	_cannon_time -= delta
	if _cannon_time <= 0.0:
		var from: Vector3 = get_car_place(0) + Vector3.UP * 4.5
		var victim: Robot = _find_victim(from, CANNON_RANGE, true)
		if victim == null:
			_cannon_time = 0.5
			return
		_cannon_time = CANNON_INTERVAL
		var point: Vector3 = victim.global_position
		for robot: Robot in get_tree().get_nodes_in_group("enemies"):
			if robot.health.is_alive() and robot.team != Team.BLUE and robot.global_position.distance_to(point) < CANNON_RADIUS + robot.body_half_width:
				robot.take_damage(CANNON_DAMAGE if robot == victim else CANNON_DAMAGE / 2)
		_show_cannon.rpc(point)


## Где вагон с этим номером (0 — локомотив). То же считает SkyLife.
func get_car_place(index: int) -> Vector3:
	var angle: float = (way - index * SkyLife.CAR_LENGTH) / SkyLife.RAIL_RADIUS
	return Vector3(cos(angle), 0.0, sin(angle)) * SkyLife.RAIL_RADIUS + Vector3.UP * SkyLife.RAIL_HEIGHT


## Ближайший враг, а для главного калибра — самый крепкий.
func _find_victim(from: Vector3, reach: float, is_strongest: bool) -> Robot:
	var best: Robot = null
	var best_score: float = -INF
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if not robot.health.is_alive() or robot.team == Team.BLUE or robot.is_cloaked:
			continue
		var far: float = robot.global_position.distance_to(from)
		if far > reach:
			continue
		var score: float = float(robot.health.current) if is_strongest else -far
		if score > best_score:
			best_score = score
			best = robot
	return best


@rpc("authority", "call_remote", "unreliable")
func _set_way(value: float) -> void:
	# Небольшую разницу не трогаем: рывок поезда заметнее, чем полметра ошибки.
	var length: float = TAU * SkyLife.RAIL_RADIUS
	var gap: float = fposmod(value - way + length * 0.5, length) - length * 0.5
	if absf(gap) > 1.5:
		way = value


# --- Вид ---

@rpc("authority", "call_local", "unreliable")
func _show_shot(gun: int, point: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER or gun >= _turrets.size():
		return
	var turret: Node3D = _turrets[gun]
	if not turret.is_inside_tree():
		return
	var from: Vector3 = turret.global_position + Vector3.UP * 0.5
	# Враг прямо под вагоном: поворачивать башню некуда.
	if Vector2(point.x - from.x, point.z - from.z).length() > 0.5:
		turret.look_at(Vector3(point.x, turret.global_position.y, point.z), Vector3.UP)
	_add_beam(from, point, 0.12, 0.12)
	Impact.burst(get_tree(), point, (from - point).normalized(), 1.0)


@rpc("authority", "call_local", "reliable")
func _show_cannon(point: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	var from: Vector3 = get_car_place(0) + Vector3.UP * 4.5
	_add_beam(from, point, 0.5, 0.45)
	Blast.burst(self, from, 1.2)
	Blast.burst(self, point + Vector3.UP * 0.5, 3.0, Blast.Look.PLASMA)
	GroundMarks.add_crater(self, point, CANNON_RADIUS * 0.45)
	CameraShake.add(get_viewport().get_camera_3d(), point, 1.2)
	if _sound == null:
		_sound = AudioStreamPlayer3D.new()
		_sound.stream = CANNON_SOUND
		_sound.bus = &"SFX"
		_sound.unit_size = 40.0
		_sound.max_distance = 320.0
		_sound.pitch_scale = 0.75
		add_child(_sound)
	_sound.global_position = from
	_sound.play()


func _add_beam(from: Vector3, to: Vector3, width: float, time: float) -> void:
	if _beam_look == null:
		_beam_look = StandardMaterial3D.new()
		_beam_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beam_look.albedo_color = BEAM_COLOR
		_beam_look.emission_enabled = true
		_beam_look.emission = BEAM_COLOR
		_beam_look.emission_energy_multiplier = 5.0
		_beam_look.set_meta(Toaster.KEEP, true)
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, width, 1.0)
	box.material = _beam_look
	beam.mesh = box
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(beam)
	var length: float = from.distance_to(to)
	if length < 0.5:
		beam.queue_free()
		return
	beam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT).scaled(Vector3(1, 1, length)), (from + to) * 0.5)
	var tween: Tween = beam.create_tween()
	tween.tween_property(beam, "scale:x", 0.05, time)
	tween.parallel().tween_property(beam, "scale:y", 0.05, time)
	tween.tween_callback(beam.queue_free)


## Башни стоят на крышах вагонов и едут вместе с ними.
func _show_turrets() -> void:
	var sky: SkyLife = get_parent().get_parent().get_node_or_null("SkyLife") as SkyLife
	if sky == null:
		return
	var cars: Array[Node3D] = sky.get_cars()
	while _turrets.size() > GUNS[rank]:
		_turrets.pop_back().queue_free()
	while _turrets.size() < GUNS[rank]:
		var car: Node3D = cars[GUN_CARS[_turrets.size()]] if GUN_CARS[_turrets.size()] < cars.size() else null
		if car == null:
			return
		var top: float = (car as MeshInstance3D).get_aabb().end.y if car is MeshInstance3D else 4.0
		var turret: Node3D = _make_turret()
		car.add_child(turret)
		turret.position = Vector3(0.0, top, 0.0)
		_turrets.append(turret)


func _make_turret() -> Node3D:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.17, 0.19)
	metal.metallic = 0.7
	metal.roughness = 0.45
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = BEAM_COLOR
	glow.emission_energy_multiplier = 3.0
	var turret := Node3D.new()
	var base := MeshInstance3D.new()
	var drum := CylinderMesh.new()
	drum.top_radius = 0.75
	drum.bottom_radius = 0.95
	drum.height = 0.6
	drum.material = metal
	base.mesh = drum
	base.position.y = 0.3
	turret.add_child(base)
	var head := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = Vector3(1.1, 0.6, 1.5)
	block.material = metal
	head.mesh = block
	head.position = Vector3(0.0, 0.85, 0.1)
	turret.add_child(head)
	for side: float in [-0.28, 0.28]:
		var barrel := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.09
		tube.bottom_radius = 0.11
		tube.height = 2.0
		tube.material = metal
		barrel.mesh = tube
		barrel.rotation.x = PI * 0.5
		barrel.position = Vector3(side, 0.85, -1.5)
		turret.add_child(barrel)
		var tip := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = 0.13
		ring.bottom_radius = 0.13
		ring.height = 0.16
		ring.material = glow
		tip.mesh = ring
		tip.rotation.x = PI * 0.5
		tip.position = Vector3(side, 0.85, -2.45)
		turret.add_child(tip)
	return turret
