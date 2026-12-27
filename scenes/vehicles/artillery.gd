class_name Artillery
extends Tank
## Самоходная гаубица. Бьёт навесом через всю карту: мышь влево и вправо —
## направление, вверх и вниз — дальность. ПКМ показывает цель сверху.
## Вблизи беззащитна: пулемёта нет, а ближе MIN_RANGE снаряд не положить.

const MIN_RANGE: float = 28.0
const MAX_RANGE: float = 320.0
## Взгляд героя вверх и вниз задаёт дальность: от этого наклона до этого.
const NEAR_PITCH: float = -0.55
const FAR_PITCH: float = 0.3
## Скорость снаряда вдоль земли: от неё зависит время полёта.
const SHELL_PACE: float = 62.0
const MIN_FLIGHT: float = 2.6
const MAX_FLIGHT: float = 4.6
## Разброс залпа, метров.
const SCATTER: float = 10.0
const TOP_HEIGHT: float = 85.0

## Куда ляжет снаряд.
var spot: Vector3
var _top: Camera3D
var _is_top: bool = false


func _find_slots() -> void:
	_slots = [Slot.HEAVY, Slot.MISSILE]


func get_mark() -> Vector3:
	return spot if _has_hero() else Vector3.INF


## Дальность и время полёта рядом с меткой.
func get_mark_text() -> String:
	var way: float = Vector2(spot.x - global_position.x, spot.z - global_position.z).length()
	return tr("%d м   %.1f с") % [roundi(way), _get_flight(way)]


func _get_flight(way: float) -> float:
	return clampf(way / SHELL_PACE, MIN_FLIGHT, MAX_FLIGHT)


## Скорость, с которой снаряд из точки from упадёт в точку to.
func _get_push(from: Vector3, to: Vector3) -> Vector3:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var time: float = _get_flight(flat.length())
	return flat / time + Vector3.UP * ((to.y - from.y) / time + HeroShell.GRAVITY * time * 0.5)


func _find_spot(hero: Player) -> void:
	var yaw: float = hero.get_view_yaw()
	var pitch: float = hero.get_view_basis().get_euler().x
	var reach: float = lerpf(MIN_RANGE, MAX_RANGE, pow(clampf(inverse_lerp(NEAR_PITCH, FAR_PITCH, pitch), 0.0, 1.0), 1.6))
	var flat: Vector3 = hero.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * reach
	var limit: float = Network.get_map_radius() - 4.0
	if Vector2(flat.x, flat.z).length() > limit:
		flat = flat * Vector3(1, 0, 1) * (limit / Vector2(flat.x, flat.z).length())
	var ground: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(flat.x, 150.0, flat.z), Vector3(flat.x, -20.0, flat.z), Player.WORLD_LAYER))
	spot = ground.position if ground else Vector3(flat.x, 0.0, flat.z)


## Ствол смотрит туда, куда полетит снаряд, а не туда, куда глядит герой.
func _turn_gun(_wish: Vector2, delta: float) -> Vector2:
	if not _has_hero():
		return _aim
	if _hero.is_local:
		_find_spot(_hero)
	var push: Vector3 = _get_push(_get_pivot(_hero), spot).normalized()
	return Vector2(rotate_toward(_aim.x, atan2(-push.x, -push.z), TURRET_TURN * delta), move_toward(_aim.y, clampf(asin(push.y), 0.0, 1.2), delta * 1.5))


func _get_muzzle(hero: Player) -> Vector3:
	return _get_pivot(hero) + _get_aim_way() * 5.6


func _get_heavy_shot(_index: int) -> Array[Vector3]:
	var from: Vector3 = _get_muzzle(_hero)
	return [from, _get_push(from, spot)]


## Залп: несколько снарядов ложатся вокруг цели.
func _update_missiles(hero: Player, delta: float) -> void:
	if _missile_left == 0:
		missile_ready = minf(missile_ready + delta / missile_reload, 1.0)
		if missile_ready < 1.0 or not _is_pulled(hero, Slot.MISSILE):
			return
		_missile_left = missile_count
		_missile_wait = 0.0
	_missile_wait -= delta
	if _missile_wait > 0.0:
		return
	_missile_wait = missile_gap
	_missile_left -= 1
	missile_ready = float(_missile_left) / missile_count
	var from: Vector3 = _get_muzzle(hero)
	var push: Vector3 = _get_push(from, spot + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * SCATTER)
	_launch_missile(from, push, null, true)
	if Network.is_online():
		_show_missile.rpc(from, push, NodePath())


func _launch_missile(from: Vector3, way: Vector3, target: Robot, is_real: bool) -> void:
	super(from, way, target, is_real)
	_kick = 0.7
	if Network.mode != Network.Mode.SERVER:
		Blast.burst(get_parent(), _muzzle.global_position, 0.4)


func _physics_process(delta: float) -> void:
	super(delta)
	if Network.mode == Network.Mode.SERVER:
		return
	# Вид сверху на цель: только у водителя и пока зажат прицел.
	var wants: bool = _has_hero() and _hero.is_local and zoom > 0.5 and not is_broken
	if wants != _is_top:
		_is_top = wants
		if wants:
			if _top == null:
				_top = Camera3D.new()
				_top.top_level = true
				_top.fov = 55.0
				_top.far = 600.0
				add_child(_top)
			_top.make_current()
		elif _top and _top.current:
			_top.clear_current()
			if _has_hero():
				_hero.get_camera().make_current()
	if _is_top:
		var yaw: float = _hero.get_view_yaw()
		_top.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5), spot + Vector3.UP * TOP_HEIGHT)
		_top.reset_physics_interpolation()


func _release() -> void:
	if _top and _top.current:
		_top.clear_current()
		if is_instance_valid(_hero):
			_hero.get_camera().make_current()
	_is_top = false
	super()
