class_name FireZone
extends Node3D
## Горящая земля после зажигательной гранаты: жжёт врагов, пока не погаснет.
## Урон считает только компьютер того, кто бросил, остальные видят пламя.

const LIFE: float = 5.0
const TICK: float = 0.5
## Какую долю урона гранаты огонь снимает за один раз.
const TICK_SHARE: float = 0.25

var radius: float = 4.0
var damage: int = 1
var team: int = Team.BLUE
var is_real: bool = true

var _time: float = 0.0
var _tick: float = 0.0
var _lamp := OmniLight3D.new()


static func light(parent: Node, point: Vector3, size: float, tick_damage: int, owner_team: int, real: bool) -> void:
	var zone := FireZone.new()
	zone.radius = size
	zone.damage = tick_damage
	zone.team = owner_team
	zone.is_real = real
	parent.add_child(zone)
	zone.global_position = point


func _ready() -> void:
	_lamp.light_color = Color(1.0, 0.5, 0.15)
	_lamp.light_energy = 3.0
	_lamp.omni_range = radius * 2.2
	_lamp.position.y = 1.2
	add_child(_lamp)


func _physics_process(delta: float) -> void:
	_time += delta
	_tick -= delta
	_lamp.light_energy = 3.0 * clampf((LIFE - _time) / 1.2, 0.0, 1.0) * randf_range(0.8, 1.1)
	if _time >= LIFE:
		queue_free()
		return
	if _tick > 0.0:
		return
	_tick = TICK
	# Языки пламени в случайных местах круга.
	for i in 2:
		var turn: float = randf() * TAU
		Blast.burst(get_parent(), global_position + Vector3(cos(turn), 0.0, sin(turn)) * radius * sqrt(randf()) * 0.85, 0.32)
	if not is_real:
		return
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var robot := node as Robot
		if robot == null or robot.team == team or not robot.health.is_alive() or robot.is_flying:
			continue
		if robot.global_position.distance_to(global_position) < radius:
			robot.take_damage(damage)
