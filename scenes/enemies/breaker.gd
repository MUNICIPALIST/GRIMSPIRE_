class_name Breaker
extends Monster
## Крушитель: мини-босс, который прыгает прямо к башням. Место удара видно заранее
## по красному кругу. Удар сносит башням рядом почти половину прочности и глушит их.

const LEAP_REACH: float = 55.0
const WINDUP: float = 1.4
const FLIGHT: float = 1.1
const HEIGHT: float = 9.0
const WAIT: float = 9.0
const SLAM_RADIUS: float = 5.5
## Какую долю прочности башня теряет от удара и на сколько секунд глохнет.
const SLAM_SHARE: float = 0.45
const SLAM_STUN: float = 4.0

var _jump_wait: float = 5.0
var _wind: float = 0.0
var _jump_time: float = 0.0
var _from: Vector3
var _to: Vector3


func _think(delta: float) -> void:
	if _jump_time > 0.0:
		_jump_time -= delta
		var share: float = clampf(1.0 - _jump_time / FLIGHT, 0.0, 1.0)
		global_position = _from.lerp(_to, share) + Vector3.UP * sin(share * PI) * HEIGHT
		velocity = Vector3.ZERO
		if _jump_time <= 0.0:
			_land()
		return
	if _wind > 0.0:
		_move(Vector3.ZERO, delta)
		_turn_to(_to - global_position, delta)
		_wind -= delta
		if _wind <= 0.0:
			_from = global_position
			_jump_time = FLIGHT
			_take_off.rpc()
		return
	_jump_wait -= delta
	if _jump_wait <= 0.0 and is_on_floor():
		var prey: Turret = _find_prey()
		_jump_wait = 1.0
		if prey:
			var foot: Vector3 = prey.get_foot()
			var back: Vector3 = ((global_position - foot) * Vector3(1, 0, 1)).normalized()
			_to = foot + back * 2.8
			_wind = WINDUP
			_jump_wait = WAIT / Difficulty.get_value("rate")
			_warn.rpc(_to)
			return
	super(delta)


## Ближайшая чужая башня на земле. До тех, что вплотную, дойдёт и так.
func _find_prey() -> Turret:
	var best: Turret = null
	var best_distance: float = LEAP_REACH
	for turret: Turret in get_tree().get_nodes_in_group("turrets"):
		if turret.team == team or turret.is_mounted or turret.is_fixed or not turret.health.is_alive():
			continue
		var distance: float = global_position.distance_to(turret.get_foot())
		if distance > 7.0 and distance < best_distance:
			best = turret
			best_distance = distance
	return best


func _land() -> void:
	global_position = _to
	reset_physics_interpolation()
	for turret: Turret in get_tree().get_nodes_in_group("turrets"):
		if turret.team != team and not turret.is_mounted and turret.health.is_alive() and turret.get_foot().distance_to(_to) < SLAM_RADIUS:
			turret.take_robot_damage(ceili(turret.health.maximum * SLAM_SHARE))
			turret.stun(SLAM_STUN)
	_slam.rpc(_to)


@rpc("authority", "call_local", "reliable")
func _warn(point: Vector3) -> void:
	_play_once("Windup")
	_charge_sound.play()
	DangerZone.show_at(get_parent(), point, SLAM_RADIUS, WINDUP + FLIGHT)


@rpc("authority", "call_local", "reliable")
func _take_off() -> void:
	_play_once("Run")


## Попал ли удар по герою, решает компьютер самого героя.
@rpc("authority", "call_local", "reliable")
func _slam(point: Vector3) -> void:
	_play_once("Look")
	if Network.mode != Network.Mode.SERVER:
		Blast.burst(get_parent(), point + Vector3.UP * 0.4, 2.6)
		CameraShake.add(get_viewport().get_camera_3d(), point, 0.7)
	var hero: Player = Player.find_local(get_tree())
	if hero and hero.team != team and hero.health.is_alive() and hero.global_position.distance_to(point) < SLAM_RADIUS:
		hero.take_damage(damage * 2, Player.Source.MELEE, get_title())
