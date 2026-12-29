class_name AllyDrone
extends AllyUnit
## Летающая турель: кружит над целью и поливает её из двух стволов.
## Охотнее бьёт по летающим: башням до них труднее.

const REACH: float = 36.0
const INTERVAL: float = 0.28
const DAMAGE: float = 2.0
const TURN: float = 5.0
## Орудие висит под брюхом: отсюда целится.
const GUN_PLACE := Vector3(0.0, -0.55, -0.3)
const KIT: PackedScene = preload("res://assets/models/vehicles/ally_kit.glb")
const SOUND: AudioStream = preload("res://assets/audio/turret_gun.wav")

var _wait: float = 0.0
var _look_wait: float = 0.0
var _target: Robot
var _gun: Node3D
var _fans: Array[Node3D] = []
var _side: int = 0
var _kick: float = 0.0


func _init() -> void:
	super()
	kind = Kind.DRONE
	base_health = 45
	radius = 1.4
	hover = 8.5
	top_speed = 19.0
	var ball := SphereShape3D.new()
	ball.radius = 1.3
	_shape.shape = ball


## Детали набора с такими именами, уже покрашенные.
static func take_parts(root: Node3D, prefix: String) -> Dictionary[String, MeshInstance3D]:
	var parts: Dictionary[String, MeshInstance3D] = {}
	var kit: Node = KIT.instantiate()
	for part: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with(prefix):
			var copy := MeshInstance3D.new()
			copy.name = part.name
			copy.mesh = part.mesh
			copy.transform = part.transform
			root.add_child(copy)
			TowerLook.dress(copy, Team.BLUE)
			parts[String(part.name)] = copy
	kit.free()
	return parts


func _act(delta: float) -> void:
	_wait -= delta
	_look_wait -= delta
	var eye: Vector3 = global_position + Basis(Vector3.UP, yaw) * GUN_PLACE
	if _look_wait <= 0.0:
		_look_wait = randf_range(0.9, 1.1) * 0.22
		_target = _find_target(REACH, eye)
	if not is_instance_valid(_target) or not _target.health.is_alive():
		_target = null
	# Каждый кружит по своей дуге: строй не слипается и целиться в него трудно.
	var turn: float = Time.get_ticks_msec() * 0.00028 + TAU * index / 4.0
	var ring := Vector3(cos(turn), 0.0, sin(turn))
	if _prey and is_instance_valid(_prey) and _prey.health.is_alive():
		_fly(_prey.global_position + ring * get_circle(13.0, _target != null, delta), _target.global_position if _target else _prey.global_position, delta)
	else:
		_fly(squad.get_anchor() + ring * squad.get_guard_ring(), _target.global_position if _target else Vector3.INF, delta)
	if _target:
		var miss: float = _aim_at(_target.get_aim_point(), eye, TURN, delta)
		if miss < 0.12 and _wait <= 0.0:
			_wait = INTERVAL
			squad.send_shot(self, [_shoot(_target, eye, DAMAGE)])
	else:
		aim = Vector2(lerp_angle(aim.x, yaw, 1.0 - exp(-3.0 * delta)), move_toward(aim.y, -0.1, delta))


func _get_taste(robot: Robot) -> float:
	return 0.55 if robot.is_flying else 1.0


func _build(root: Node3D) -> void:
	var parts: Dictionary[String, MeshInstance3D] = take_parts(root, "Drone")
	_gun = parts["DroneGun"]
	_fans = [parts["DroneFan1"], parts["DroneFan2"], parts["DroneFan3"]]


func _animate(delta: float) -> void:
	for i in _fans.size():
		_fans[i].rotate_y((34.0 if i % 2 else -34.0) * delta)
	_kick = move_toward(_kick, 0.0, delta * 1.2)
	# Подвес держит цель, как бы ни качался корпус.
	_gun.basis = (_model.basis.inverse() * Basis(Vector3.UP, aim.x) * Basis(Vector3.RIGHT, aim.y)).orthonormalized()
	_gun.position = GUN_PLACE + Vector3(0, 0.29, 0) + _gun.basis.z * _kick


func show_shot(points: PackedVector3Array) -> void:
	if _model == null:
		return
	_side = 1 - _side
	_kick = 0.12
	_show_beam(_gun.to_global(Vector3(0.34 if _side else -0.34, -0.17, -1.4)), points[0], 0.8)
	_play(SOUND, -15.0, 1.25)


func _leave_wreck() -> void:
	Debris.throw_plates(get_parent(), global_position, 5, 0.7, Color(0.2, 0.22, 0.25))
	MobHusk.leave(_model, get_parent(), 1.6, false, true)
