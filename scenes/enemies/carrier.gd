class_name Carrier
extends WarMachine
## Носитель: огромный четырёхногий шагоход-ангар. Сам идёт к базе и бьёт с неба,
## а из бортовых ангаров раз за разом выпускает дронов и вертолёты.
## Модель `carrier.glb` делает скрипт deploy/carrier/carrier.py (Blender), броню рисует
## carrier_metal.gdshader. Ноги шагают сами, как у Арахны:
## ступня стоит, пока корпус не уйдёт вперёд, потом переступает.

const MODEL: PackedScene = preload("res://assets/models/monsters/carrier.glb")
const SHADER: Shader = preload("res://scenes/enemies/carrier_metal.gdshader")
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

static var _looks: Dictionary = {}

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
	var kit: Node = MODEL.instantiate()
	_hull = Node3D.new()
	_hull.name = "Hull"
	_hull.position.y = BODY
	root.add_child(_hull)
	_take(kit, "Hull", _hull, false)
	# Ноги: бедро, голень и ступня. Левые — зеркальные.
	for i in 4:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var end: float = -1.0 if i < 2 else 1.0
		var thigh := Node3D.new()
		var shin := Node3D.new()
		var pad := Node3D.new()
		for part: Node3D in [thigh, shin, pad]:
			root.add_child(part)
		_take(kit, "Thigh", thigh, side < 0.0)
		_take(kit, "Shin", shin, side < 0.0)
		_take(kit, "Pad", pad, false)
		_legs.append({
			"thigh": thigh, "shin": shin, "pad": pad,
			"hip": Vector3(side * HIP.x, HIP.y, end * HIP.z),
			"home": Vector3(side * FOOT.x, 0.0, end * FOOT.z),
			"group": 0 if (i == 0 or i == 3) else 1,
			"foot": Vector3.INF, "from": Vector3.ZERO, "step": 1.0,
		})
	kit.free()


## Берёт деталь из модели и красит её. На выделенном сервере модели нет: остаётся пустой узел.
func _take(kit: Node, part_name: String, parent: Node3D, is_mirrored: bool) -> void:
	var source: MeshInstance3D = kit.get_node_or_null(part_name) as MeshInstance3D
	if source == null or source.mesh == null or Network.mode == Network.Mode.SERVER:
		return
	var part := MeshInstance3D.new()
	part.mesh = source.mesh
	if is_mirrored:
		part.scale.z = -1.0
	for i in part.mesh.get_surface_count():
		var look: Material = part.mesh.surface_get_material(i)
		part.set_surface_override_material(i, _get_looks().get(look.resource_name if look else "", _get_looks()["plate"]))
	parent.add_child(part)


## Четыре краски модели: броня, тёмные узлы, латунь и свет. Одни на всех носителей.
static func _get_looks() -> Dictionary:
	if not _looks.is_empty():
		return _looks
	for row: Array in [["plate", Color(0.21, 0.22, 0.24), 1.3], ["dark", Color(0.06, 0.062, 0.07), 0.6], ["trim", Color(0.5, 0.3, 0.1), 5.0]]:
		var metal := ShaderMaterial.new()
		metal.shader = SHADER
		metal.set_shader_parameter("paint", row[1])
		metal.set_shader_parameter("panel", row[2])
		_looks[row[0]] = metal
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.1, 0.01, 0.0)
	glow.emission_enabled = true
	glow.emission = RED_GLOW
	glow.emission_energy_multiplier = 5.0
	glow.set_meta(Toaster.KEEP, true)
	_looks["glow"] = glow
	return _looks
