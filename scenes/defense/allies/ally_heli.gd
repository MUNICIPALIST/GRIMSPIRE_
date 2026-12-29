class_name AllyHeli
extends AllyUnit
## Вертолёт прикрытия: держится поодаль, бьёт очередями и даёт залп самонаводящихся ракет.
## Предпочитает крупных врагов.

const REACH: float = 58.0
const GUN_REACH: float = 44.0
const GUN_INTERVAL: float = 0.16
const GUN_DAMAGE: float = 2.0
const VOLLEY_WAIT: float = 7.0
const VOLLEY: int = 4
const ROCKET_DAMAGE: float = 11.0
const SIZE: float = 0.72
const GUN_PLACE := Vector3(0.0, 0.5, -2.2)
const MODEL: PackedScene = preload("res://assets/models/vehicles/heli.glb")
const ENGINE: AudioStream = preload("res://assets/audio/heli_engine.wav")
const GUN: AudioStream = preload("res://assets/audio/rover_shoot.wav")
const SALVO: AudioStream = preload("res://assets/audio/rocket_salvo.wav")

var _volley: float = 3.0
var _gun_wait: float = 0.0
var _look_wait: float = 0.0
var _target: Robot
var _rotor: Node3D
var _rotor_rest: Basis
var _tail: Node3D
var _gun: Node3D
var _barrels: Node3D
var _pods: Array[Node3D] = []
var _spin: float = 0.0


func _init() -> void:
	super()
	kind = Kind.HELI
	base_health = 130
	radius = 2.6
	hover = 14.0
	top_speed = 21.0
	var ball := SphereShape3D.new()
	ball.radius = 2.2
	_shape.shape = ball
	_shape.position.y = 0.6


## Великаны в первую очередь: по ним ракетам работа.
func _get_taste(robot: Robot) -> float:
	return 0.4 if not robot.is_head_deadly else 1.0


func _act(delta: float) -> void:
	_volley -= delta
	_gun_wait -= delta
	_look_wait -= delta
	var eye: Vector3 = global_position + Basis(Vector3.UP, yaw) * GUN_PLACE
	if _look_wait <= 0.0:
		_look_wait = randf_range(0.9, 1.1) * 0.3
		_target = _find_target(REACH, eye)
	if not is_instance_valid(_target) or not _target.health.is_alive():
		_target = null
	var turn: float = Time.get_ticks_msec() * 0.00012 + PI * index
	var ring := Vector3(cos(turn), 0.0, sin(turn))
	if _prey and is_instance_valid(_prey) and _prey.health.is_alive():
		_fly(_prey.global_position + ring * get_circle(27.0, _target != null, delta), _target.global_position if _target else _prey.global_position, delta)
	else:
		_fly(squad.get_anchor() + ring * (squad.get_guard_ring() + 9.0), _target.global_position if _target else Vector3.INF, delta)
	if _target == null:
		aim = Vector2(lerp_angle(aim.x, yaw, 1.0 - exp(-3.0 * delta)), move_toward(aim.y, 0.0, delta))
		return
	var point: Vector3 = _target.get_aim_point()
	var miss: float = _aim_at(point, eye, 3.0, delta)
	if _volley <= 0.0:
		_volley = VOLLEY_WAIT
		squad.send_shot(self, [point, Vector3.ZERO], _target)
	elif miss < 0.1 and _gun_wait <= 0.0 and eye.distance_to(point) < GUN_REACH:
		_gun_wait = GUN_INTERVAL
		squad.send_shot(self, [_shoot(_target, eye, GUN_DAMAGE)])


# --- Вид ---

func _build(root: Node3D) -> void:
	var model: Node3D = MODEL.instantiate()
	model.scale = Vector3.ONE * SIZE
	model.position.y = -0.9
	root.add_child(model)
	AllyTank.paint(model)
	var body: Node = model.find_child("Body")
	if body:
		body.set("visible", false)
	_rotor = model.find_child("RotorJoint")
	_rotor_rest = _rotor.basis
	_tail = model.find_child("TailRotorJoint")
	_gun = model.find_child("Yaw")
	_barrels = _gun.get_node("Pitch")
	_pods = [model.find_child("PodL"), model.find_child("PodR")]
	var hum := AudioStreamPlayer3D.new()
	hum.stream = ENGINE
	hum.bus = &"SFX"
	hum.volume_db = -17.0
	hum.unit_size = 7.0
	hum.max_distance = 80.0
	root.add_child(hum)
	hum.finished.connect(hum.play)
	hum.play(randf_range(0.0, 1.0))


func _animate(delta: float) -> void:
	_spin = fmod(_spin + 25.0 * delta, TAU)
	_rotor.basis = _rotor_rest * Basis(Vector3.RIGHT, _tilt.x * 0.4) * Basis(Vector3.BACK, _tilt.y * 0.4) * Basis(Vector3.UP, _spin)
	_tail.rotate_x(38.0 * delta)
	_gun.rotation.y = angle_difference(yaw, aim.x)
	_barrels.rotation.x = clampf(aim.y - _tilt.x, -1.2, 0.3)


func show_shot(points: PackedVector3Array) -> void:
	if _model:
		_show_beam(_barrels.to_global(Vector3(0, 0, -1.45)), points[0], 0.75)
		_play(GUN, -14.0, 1.0)


## Залп ракет. Ранят они только там, где решается игра.
func show_volley(point: Vector3, target: Robot) -> void:
	for i in VOLLEY:
		var rocket := HomingRocket.new()
		rocket.source = Robot.Hurt.SQUAD
		rocket.is_real = Network.is_host()
		rocket.team = team
		rocket.damage = get_damage(ROCKET_DAMAGE)
		rocket.target = target
		rocket.point = point
		rocket.top_speed = 38.0
		squad.add_child(rocket)
		var from: Vector3 = _pods[i % 2].global_position if _model else global_position
		rocket.launch(from, (from.direction_to(point) + Vector3.UP * 0.25).normalized(), i * 0.13)
	if _model:
		_play(SALVO, -8.0, 1.05)


func _leave_wreck() -> void:
	Debris.throw_plates(get_parent(), global_position, 7, 1.1, Color(0.2, 0.24, 0.28))
	MobHusk.leave(_model, get_parent(), 2.4, false, true)
