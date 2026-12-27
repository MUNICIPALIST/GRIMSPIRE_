class_name Carrier
extends WarMachine
## Носитель: огромный четырёхногий шагоход-ангар. Сам идёт к базе и бьёт с неба,
## а из бортовых ангаров раз за разом выпускает дронов и вертолёты.
## Модель собрана из простых плит прямо здесь, ноги шагают сами, как у Арахны:
## ступня стоит, пока корпус не уйдёт вперёд, потом переступает.

const METAL: Material = preload("res://assets/models/monsters/titan_metal.tres")
const LAUNCH_SOUND: AudioStream = preload("res://assets/audio/rocket_salvo.wav")
## Высота корпуса над землёй и длины ног, в метрах.
const BODY: float = 6.3
const THIGH: float = 3.0
const SHIN: float = 3.7
const HIP := Vector3(1.9, 5.5, 3.1)
const FOOT := Vector3(2.7, 0.0, 3.3)
const STEP_TIME: float = 0.6
const STEP_LENGTH: float = 1.5
const STEP_HEIGHT: float = 1.2
## Вылеты: пауза, сколько машин за раз, сколько своих в небе и сколько всего за жизнь.
const LAUNCH_GAP: float = 9.0
const LAUNCH_COUNT: int = 3
const BROOD_LIMIT: int = 9
const LAUNCH_TOTAL: int = 30

var _legs: Array[Dictionary] = []
var _hull: Node3D
var _launch_wait: float = 5.0
var _launched: int = 0
var _flights: int = 0
var _brood: Array[Robot] = []


func _add_parts(shown: Node3D) -> void:
	_build(shown)
	for leg: Dictionary in _legs:
		_bend(leg, leg.home)


func _physics_process(delta: float) -> void:
	super(delta)
	if not Network.is_host() or state == State.DEAD or state == State.IDLE:
		return
	_launch_wait -= delta * Difficulty.get_value("rate")
	if _launch_wait <= 0.0:
		_launch_wait = LAUNCH_GAP
		_launch()


## Выпускает звено. Счёт волны оно не меняет: это подмога сверх волны.
func _launch() -> void:
	var waves: DefenseWaves = get_tree().get_first_node_in_group("wave_manager") as DefenseWaves
	# Удалённый враг — уже не Robot: с точным типом фильтр падал с ошибкой.
	var alive: Array[Robot] = []
	for item: Variant in _brood:
		if is_instance_valid(item) and item.health.is_alive():
			alive.append(item)
	_brood = alive
	var room: int = mini(BROOD_LIMIT - _brood.size(), LAUNCH_TOTAL - _launched)
	if waves == null or room <= 0 or get_tree().get_nodes_in_group("enemies").size() >= DefenseWaves.LIVE_LIMIT - 10:
		return
	# Каждый третий вылет — боевой вертолёт, остальные — дроны.
	_flights += 1
	var is_heavy: bool = _flights % 3 == 0
	for i in 1 if is_heavy else mini(LAUNCH_COUNT, room):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var robot: Robot = waves.send_extra("gunship" if is_heavy else "drone", global_position + _visual.global_basis.x.normalized() * side * (3.0 + i))
		robot.team = team
		_brood.append(robot)
		_launched += 1
	_show_launch.rpc()


@rpc("authority", "call_local", "reliable")
func _show_launch() -> void:
	if Network.mode == Network.Mode.SERVER or _hull == null:
		return
	for side: float in [-1.0, 1.0]:
		Blast.burst(get_parent(), _hull.global_transform * Vector3(side * 2.4, -0.3, 0.0), 0.5)
	var sound := AudioStreamPlayer3D.new()
	sound.stream = LAUNCH_SOUND
	sound.bus = &"SFX"
	sound.unit_size = 22.0
	sound.max_distance = 160.0
	sound.pitch_scale = 0.7
	add_child(sound)
	sound.position.y = BODY
	sound.play()
	sound.finished.connect(sound.queue_free)


# --- Вид ---

func _move_parts(delta: float, speed: float, _turned: float) -> void:
	if _hull == null:
		return
	var frame: Transform3D = _model.global_transform
	var lead: Vector3 = Vector3(velocity.x, 0.0, velocity.z) * STEP_TIME * 1.1
	var lift: float = 0.0
	for leg: Dictionary in _legs:
		var home: Vector3 = frame * leg.home
		if leg.foot == Vector3.INF or leg.foot.distance_to(home) > STEP_LENGTH * 3.0:
			leg.foot = home
			leg.step = 1.0
		if leg.step >= 1.0 and leg.foot.distance_to(home) > STEP_LENGTH and _can_step(leg.group):
			leg.from = leg.foot
			leg.step = 0.0
		if leg.step < 1.0:
			leg.step = minf(leg.step + delta / STEP_TIME, 1.0)
			var to: Vector3 = home + lead * (1.0 - leg.step)
			leg.foot = leg.from.lerp(to, smoothstep(0.0, 1.0, leg.step)) + Vector3.UP * sin(leg.step * PI) * STEP_HEIGHT
			lift += sin(leg.step * PI)
			if leg.step >= 1.0:
				_put_foot(leg.foot)
		_bend(leg, frame.affine_inverse() * leg.foot)
	# Корпус чуть приседает на каждом шаге и покачивается на ходу.
	_hull.position.y = lerpf(_hull.position.y, BODY - lift * 0.12, minf(delta * 6.0, 1.0))
	_hull.rotation.z = lerpf(_hull.rotation.z, sin(Time.get_ticks_msec() * 0.0016) * 0.012 * clampf(absf(speed), 0.0, 1.0), minf(delta * 4.0, 1.0))


## Шагают накрест: пока одна пара в воздухе, другая стоит.
func _can_step(group: int) -> bool:
	return not _legs.any(func(leg: Dictionary) -> bool: return leg.group != group and leg.step < 0.8)


func _put_foot(point: Vector3) -> void:
	CameraShake.add(get_viewport().get_camera_3d(), point, 0.3)
	GroundMarks.add_step(self, point, randf() * TAU, 3.0)
	if not _walk_sound.playing:
		_walk_sound.play()


## Сгибает ногу так, чтобы ступня встала в точку (в размерах модели), а колено ушло вперёд.
func _bend(leg: Dictionary, foot: Vector3) -> void:
	var hip: Vector3 = leg.hip
	var way: Vector3 = foot + Vector3.UP * 0.5 - hip
	var length: float = clampf(way.length(), 1.0, THIGH + SHIN - 0.02)
	var forward: Vector3 = way.normalized()
	var bend: float = acos(clampf((THIGH * THIGH + length * length - SHIN * SHIN) / (2.0 * THIGH * length), -1.0, 1.0))
	var thigh_way: Vector3 = forward.rotated(Vector3.RIGHT, bend)
	var knee: Vector3 = hip + thigh_way * THIGH
	var shin_way: Vector3 = (hip + forward * length - knee).normalized()
	leg.thigh.transform = Transform3D(_aim(thigh_way), hip)
	leg.shin.transform = Transform3D(_aim(shin_way), knee)
	leg.pad.position = hip + forward * length - Vector3.UP * 0.5


## Поворот, при котором ось X детали смотрит вдоль ноги.
func _aim(way: Vector3) -> Basis:
	var side: Vector3 = Vector3.RIGHT.slide(way).normalized()
	return Basis(way, side.cross(way), side)


func _build(root: Node3D) -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.1, 0.01, 0.0)
	glow.emission_enabled = true
	glow.emission = RED_GLOW
	glow.emission_energy_multiplier = 5.0
	glow.set_meta(Toaster.KEEP, true)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.03, 0.035)
	dark.roughness = 0.9
	_hull = Node3D.new()
	_hull.name = "Hull"
	_hull.position.y = BODY
	root.add_child(_hull)
	# Корпус: длинный бронированный ангар со скошенной крышей.
	_box(_hull, Vector3(4.2, 2.6, 8.6), Vector3(0, 0.3, 0), METAL)
	_box(_hull, Vector3(3.3, 0.9, 7.4), Vector3(0, 2.0, 0.2), METAL)
	_box(_hull, Vector3(2.2, 0.6, 5.0), Vector3(0, 2.7, 0.6), METAL)
	_box(_hull, Vector3(4.6, 0.5, 9.0), Vector3(0, -1.1, 0), METAL)
	# Рёбра жёсткости и люки ангаров по бортам: из них вылетают машины.
	for side: float in [-1.0, 1.0]:
		for i in 3:
			_box(_hull, Vector3(0.14, 1.5, 2.0), Vector3(side * 2.12, 0.1, -2.6 + i * 2.6), dark)
			_box(_hull, Vector3(0.1, 0.12, 2.0), Vector3(side * 2.2, 0.95, -2.6 + i * 2.6), glow)
		for i in 4:
			_box(_hull, Vector3(0.3, 2.9, 0.35), Vector3(side * 2.15, 0.3, -3.9 + i * 2.6), METAL)
		# Кожухи бёдер.
		var hub: MeshInstance3D = _tube(_hull, 1.15, 1.0, Vector3(side * 2.2, HIP.y - BODY, -HIP.z), METAL)
		hub.rotation.z = PI / 2.0
		hub = _tube(_hull, 1.15, 1.0, Vector3(side * 2.2, HIP.y - BODY, HIP.z), METAL)
		hub.rotation.z = PI / 2.0
	# Шея и голова с кабиной.
	_box(_hull, Vector3(1.5, 1.4, 2.4), Vector3(0, -0.2, -5.4), dark)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, -0.3, -7.6)
	_hull.add_child(head)
	_box(head, Vector3(2.7, 1.9, 3.2), Vector3.ZERO, METAL)
	_box(head, Vector3(2.2, 0.7, 1.4), Vector3(0, -0.4, -2.0), METAL)
	_box(head, Vector3(2.0, 0.28, 0.12), Vector3(0, 0.35, -1.63), glow)
	for side: float in [-1.0, 1.0]:
		var gun: MeshInstance3D = _tube(head, 0.2, 2.4, Vector3(side * 1.0, -0.85, -2.6), dark)
		gun.rotation.x = PI / 2.0
		_box(head, Vector3(0.35, 1.0, 1.6), Vector3(side * 1.5, 0.0, 0.2), METAL)
	# Двигатели сзади.
	for side: float in [-1.0, 1.0]:
		var jet: MeshInstance3D = _tube(_hull, 0.7, 1.2, Vector3(side * 1.1, 0.5, 4.7), dark)
		jet.rotation.x = PI / 2.0
		_box(_hull, Vector3(0.9, 0.9, 0.1), Vector3(side * 1.1, 0.5, 5.32), glow)
	# Ноги: бедро, голень и широкая ступня.
	for i in 4:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var end: float = -1.0 if i < 2 else 1.0
		var thigh := Node3D.new()
		var shin := Node3D.new()
		var pad := Node3D.new()
		for part: Node3D in [thigh, shin, pad]:
			root.add_child(part)
		_box(thigh, Vector3(THIGH + 0.5, 1.2, 0.95), Vector3(THIGH * 0.5, 0, 0), METAL)
		_box(thigh, Vector3(THIGH * 0.6, 1.4, 0.3), Vector3(THIGH * 0.5, 0, side * 0.55), dark)
		_box(shin, Vector3(SHIN + 0.2, 0.85, 0.75), Vector3(SHIN * 0.5, 0, 0), METAL)
		var knee: MeshInstance3D = _tube(shin, 0.75, 1.05, Vector3.ZERO, dark)
		knee.rotation.x = PI / 2.0
		_tube(pad, 1.45, 0.5, Vector3(0, 0.25, 0), METAL)
		_tube(pad, 0.9, 0.5, Vector3(0, 0.7, 0), dark)
		_legs.append({
			"thigh": thigh, "shin": shin, "pad": pad,
			"hip": Vector3(side * HIP.x, HIP.y, end * HIP.z),
			"home": Vector3(side * FOOT.x, 0.0, end * FOOT.z),
			"group": 0 if (i == 0 or i == 3) else 1,
			"foot": Vector3.INF, "from": Vector3.ZERO, "step": 1.0,
		})


func _box(parent: Node3D, size: Vector3, place: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	return _add_mesh(parent, mesh, place)


func _tube(parent: Node3D, radius: float, height: float, place: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 18
	mesh.material = material
	return _add_mesh(parent, mesh, place)


func _add_mesh(parent: Node3D, mesh: Mesh, place: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = place
	parent.add_child(part)
	return part
