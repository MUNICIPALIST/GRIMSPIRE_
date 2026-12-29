class_name MortarShell
extends Node3D
## Снаряд мортиры: летит по дуге и взрывается, раня всех рядом.

const FLIGHT_TIME: float = 1.3
const RADIUS: float = 4.0

## Гранаты героя. Номера идут по сети и в сохранения: не переставляй.
enum Kind { FRAG, CRYO, FIRE, CLUSTER }
const KIND_NAMES: Array[String] = ["Осколочная", "Крио", "Огонь", "Кассета"]
## Крио: какая доля скорости остаётся у врага и на сколько секунд.
const CRYO_SPEED: float = 0.3
const CRYO_TIME: float = 5.0
## Крио и огонь сразу ранят слабее фугаса.
const SOFT_SHARE: float = 0.4
## Кассета: сколько малых зарядов и как далеко они разлетаются.
const BOMBLETS: int = 6
const BOMBLET_SPREAD: float = 5.5
const BOMBLET_SHARE: float = 0.5

## У гранаты полёт короче и ниже.
var flight_time: float = FLIGHT_TIME
var arc_height: float = 9.0
var radius: float = RADIUS

## Ранит ли взрыв. У остальных игроков тот же снаряд летит только для вида.
var is_real: bool = true
## Чей это урон, см. FoeLab.
var source: Robot.Hurt = Robot.Hurt.HERO
## Больше нуля — снаряд моба: ранит героев и башни в обороне.
var hero_damage: int = 0
var shooter_title: String = "Взрыв"
## Кто стрелял: своих взрыв не трогает.
var team: int = Team.BLUE
## Граната отбрасывает мобов, а башня — нет: иначе они бы не дошли.
var has_push: bool = false
## Ядерный заряд: ломает всё вокруг, достаёт и летающих.
var is_nuke: bool = false
## Урон стенам, когда он больше обычного.
var ruin_damage: int = 0
## Вид гранаты героя. У снарядов башен и мобов всегда FRAG.
var kind: Kind = Kind.FRAG

var _from: Vector3
var _to: Vector3
var _damage: int
var _time: float = 0.0


static var _scene: PackedScene


## Как и у взрыва, preload здесь замкнул бы круг.
static func create() -> MortarShell:
	if _scene == null:
		_scene = load("res://scenes/defense/mortar_shell.tscn")
	return _scene.instantiate()


func launch(from: Vector3, to: Vector3, damage: int) -> void:
	_from = from
	_to = to
	_damage = damage
	global_position = from
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_time += delta / flight_time
	var previous: Vector3 = global_position
	global_position = _from.lerp(_to, _time) + Vector3.UP * arc_height * 4.0 * _time * (1.0 - _time)
	# Чужой купол снаряд не пробивает: он взрывается на его поверхности.
	var dome: Dictionary = EnergyDome.find_hit(get_tree(), previous, global_position, team)
	if dome:
		_to = dome.position + dome.normal * 0.2
		global_position = _to
		dome.collider.show_hit(_to)
		_explode()
		return
	if global_position.distance_to(previous) > 0.01:
		var direction: Vector3 = previous.direction_to(global_position)
		var size: Vector3 = scale
		look_at(global_position + direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)
		scale = size
	if _time >= 1.0:
		_explode()


func _explode() -> void:
	for node: Node in get_tree().get_nodes_in_group("enemies") if is_real else []:
		var robot := node as Robot
		if robot == null or robot.team == team or not robot.health.is_alive() or (robot.is_flying and not is_nuke):
			continue
		if robot.global_position.distance_to(_to) < radius and not EnergyDome.is_covered(get_tree(), _to, robot.get_aim_point(), team):
			if has_push:
				robot.feel_hit(Robot.Part.BLAST, _to.direction_to(robot.get_aim_point()), _damage)
			Robot.hurt_from(source, robot, _damage)
			if kind == Kind.CRYO:
				robot.chill_by_hero(CRYO_SPEED, CRYO_TIME)
	if is_real and hero_damage > 0:
		Team.hurt_by_mob(get_tree(), _to, radius, team, hero_damage, shooter_title)
	elif is_real:
		Team.hurt_others(get_tree(), _to, radius, team, _damage / 2, mini(_damage, 45), mini(_damage, 45))
	if is_real and is_nuke:
		get_tree().call_group("map_ruin", "nuke_at", _to)
	elif is_real:
		Cover.hurt_all(get_tree(), _to, radius * 0.8, maxi(maxi(_damage, ruin_damage), hero_damage * 6))
	if is_nuke:
		NukeBlast.show_at(get_parent(), _to)
	else:
		Blast.burst(get_parent(), _to, radius / RADIUS, Blast.Look.PLASMA if kind == Kind.CRYO else Blast.Look.FIRE)
	if kind == Kind.FIRE:
		FireZone.light(get_parent(), _to, radius, maxi(roundi(_damage * FireZone.TICK_SHARE), 1), team, is_real)
	elif kind == Kind.CLUSTER:
		_scatter()
	queue_free()


## Кассета: малые заряды разлетаются вокруг и рвутся следом.
func _scatter() -> void:
	for i in BOMBLETS:
		var turn: float = TAU * (i + randf() * 0.6) / BOMBLETS
		var point: Vector3 = _to + Vector3(cos(turn), 0.0, sin(turn)) * BOMBLET_SPREAD * randf_range(0.55, 1.0)
		var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point + Vector3.DOWN * 12.0, 1)
		var ground: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if ground:
			point = ground.position
		var bomblet: MortarShell = MortarShell.create()
		bomblet.source = source
		bomblet.is_real = is_real
		bomblet.team = team
		bomblet.has_push = true
		bomblet.radius = radius * 0.7
		bomblet.flight_time = randf_range(0.3, 0.55)
		bomblet.arc_height = 2.4
		bomblet.scale = scale * 0.6
		bomblet.ruin_damage = roundi(ruin_damage * BOMBLET_SHARE)
		get_parent().add_child(bomblet)
		bomblet.launch(_to + Vector3.UP * 0.4, point, maxi(roundi(_damage * BOMBLET_SHARE), 1))
