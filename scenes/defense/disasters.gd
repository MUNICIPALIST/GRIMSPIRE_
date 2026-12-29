class_name Disasters
extends Node3D
## Стихийные бедствия посреди волны: смерч, метеоритный дождь, грозовой шторм.
## Достаётся всем: героям, врагам, башням, базе и самой карте.
## Когда и что случится, решает сервер. Врагов и постройки ранит он же,
## а своего героя каждый игрок двигает и ранит сам, как и в остальной игре.

enum Kind { NONE = -1, TORNADO, METEORS, STORM }

const TITLES: Dictionary[Kind, String] = {
	Kind.TORNADO: "СМЕРЧ! УЙДИ С ЕГО ПУТИ",
	Kind.METEORS: "МЕТЕОРИТНЫЙ ДОЖДЬ! СМОТРИ НА КРАСНЫЕ КРУГИ",
	Kind.STORM: "ГРОЗОВОЙ ШТОРМ! ПРЯЧЬСЯ ПОД КРЫШУ",
}
const NAMES: Dictionary[Kind, String] = {Kind.TORNADO: "Смерч", Kind.METEORS: "Метеорит", Kind.STORM: "Молния"}
## Какой вид неба и света просить у погоды.
const LOOKS: Dictionary[Kind, String] = {Kind.TORNADO: "twister", Kind.METEORS: "meteors", Kind.STORM: "tempest"}
## С какой волны бывают, как часто, и сколько секунд от сирены до удара.
const FIRST_WAVE: int = 3
const CHANCE: float = 0.55
const WARNING: float = 7.0
## Одно бедствие не снимет с базы больше этой доли здоровья: добивать её должны враги.
const CORE_LIMIT: float = 0.12
const LENGTHS: Dictionary[Kind, float] = {Kind.TORNADO: 90.0, Kind.METEORS: 21.0, Kind.STORM: 24.0}
const SIREN: AudioStream = preload("res://assets/audio/alarm.wav")

# --- Смерч ---
const TORNADO_SPEED: float = 6.0
## Ближе этого швыряет и ломает, до второго числа тянет к себе.
const TORNADO_CORE: float = 8.0
const TORNADO_PULL: float = 40.0
## С какой высоты смерч выбрасывает врага наружу.
const TORNADO_TOP: float = 12.0
const TORNADO_WIND: float = 8.0
const TORNADO_TICK: float = 0.25
const TORNADO_ROBOT_DAMAGE: int = 7
const TORNADO_ROBOT_SHARE: float = 0.025
const TORNADO_TOWER_DAMAGE: int = 3
const TORNADO_CORE_DAMAGE: int = 2
const TORNADO_HERO_DAMAGE: int = 3
## Ближе этого героя и машину отрывает от земли. Машине достаётся сильнее.
const TORNADO_LIFT: float = 9.0
const TORNADO_VEHICLE_DAMAGE: int = 9
const TORNADO_RUIN: float = 40.0
## Смерч живёт: столько секунд набирает силу и столько слабеет в конце пути.
const TORNADO_GROW: float = 14.0
const TORNADO_FADE: float = 10.0
## Во сколько раз слабый и полный смерч шире и тянет дальше обычного.
const TORNADO_WIDTH := Vector2(0.5, 1.25)
const TORNADO_REACH := Vector2(0.55, 1.15)
## Малые вихри кружат вокруг столба, когда он набрал эту силу.
const SATELLITES: int = 2
const SATELLITE_FORCE: float = 0.55
const SATELLITE_ORBIT: float = 17.0
const SATELLITE_SPIN: float = 0.55
const SATELLITE_CORE: float = 3.6
const SATELLITE_DAMAGE: int = 4
## Смерч швыряет обломки: пауза, как далеко, сколько летит, круг и урон.
const THROW_GAP := Vector2(2.4, 4.4)
const THROW_REACH := Vector2(16.0, 44.0)
const THROW_FLIGHT: float = 1.9
const THROW_RADIUS: float = 4.0
const THROW_ROBOT_DAMAGE: int = 10
const THROW_ROBOT_SHARE: float = 0.12
const THROW_GIANT_DAMAGE: int = 6
const THROW_TOWER_DAMAGE: int = 4
const THROW_CORE_DAMAGE: int = 1
const THROW_HERO_DAMAGE: int = 2
## Сколько секунд столб кружит пойманного героя, прежде чем выбросить.
const GRIP_TIME: float = 2.4
const GRIP_TICK: float = 0.45
## Под крышей ветер слабее во столько раз, и от земли не отрывает.
const SHELTER_WIND: float = 0.35
## На сколько секунд вперёд карта показывает путь смерча.
const COURSE_TIME: float = 22.0

# --- Метеориты ---
const METEOR_GAP: float = 0.55
const METEOR_FALL: float = 1.7
const METEOR_RADIUS: float = 5.5
const METEOR_ROBOT_DAMAGE: int = 18
const METEOR_ROBOT_SHARE: float = 0.3
const METEOR_GIANT_DAMAGE: int = 14
const METEOR_TOWER_DAMAGE: int = 12
const METEOR_CORE_DAMAGE: int = 5
const METEOR_HERO_DAMAGE: int = 4
const METEOR_RUIN: float = 70.0
const FIRE_TIME: float = 7.0
const FIRE_RADIUS: float = 3.0
const METEOR_SOUND: AudioStream = preload("res://assets/audio/bomb_drop.wav")

# --- Гроза ---
const BOLT_WARNING: float = 0.85
const BOLT_RADIUS: float = 3.2
const BOLT_ROBOT_DAMAGE: int = 14
const BOLT_ROBOT_SHARE: float = 0.2
const BOLT_GIANT_DAMAGE: int = 10
const BOLT_TOWER_DAMAGE: int = 5
const BOLT_STUN: float = 4.0
const BOLT_HERO_DAMAGE: int = 3
const BOLT_COLOR := Color(0.7, 0.82, 1.0)
const THUNDER: AudioStream = preload("res://assets/audio/thunder_near.wav")

var kind: Kind = Kind.NONE

var _waves: DefenseWaves
## Сколько секунд идёт бедствие. Меньше нуля — ещё воет сирена.
var _time: float = 0.0
var _quiet_waves: int = 0
var _last: Kind = Kind.NONE
var _tick: float = 0.0
var _next: float = 0.0
var _path: Curve3D
var _twister: Twister
var _satellites: Array[Twister] = []
var _throw_wait: float = 0.0
var _grip: float = 0.0
var _grip_tick: float = 0.0
var _is_peak_told: bool = false
var _hero_wait: float = 0.0
var _fires: Array[Dictionary] = []
var _fire_tick: float = 0.0
var _shake_wait: float = 0.0
var _core_budget: int = 0


static func find(tree: SceneTree) -> Disasters:
	return tree.get_first_node_in_group("disasters")


func _init(waves: DefenseWaves) -> void:
	name = "Disasters"
	_waves = waves


func _ready() -> void:
	add_to_group("disasters")
	if Network.is_host():
		_waves.wave_started.connect(_plan)


## Идёт ли сейчас бедствие, считая сирену перед ним.
func is_active() -> bool:
	return kind != Kind.NONE


## Где сейчас смерч. Пока его нет — далеко за картой.
func get_eye() -> Vector3:
	if kind != Kind.TORNADO or _path == null:
		return Vector3(0, -1000, 0)
	return _path.sample_baked(clampf(_time, 0.0, LENGTHS[kind]) * TORNADO_SPEED)


## Сила смерча от 0 до 1: растёт в начале пути и падает в конце.
func get_force() -> float:
	if kind != Kind.TORNADO or _path == null or _time < 0.0:
		return 0.0
	var life: float = minf(LENGTHS[kind], _path.get_baked_length() / TORNADO_SPEED)
	return smoothstep(0.0, TORNADO_GROW, _time) * (1.0 - smoothstep(life - TORNADO_FADE, life, _time))


## Радиус столба сейчас: карта рисует его кольцом.
func get_core() -> float:
	return TORNADO_CORE * lerpf(TORNADO_WIDTH.x, TORNADO_WIDTH.y, get_force())


## Где малый вихрь. Считается от времени, поэтому у всех игроков одинаково.
func get_satellite(index: int) -> Vector3:
	var angle: float = _time * SATELLITE_SPIN + TAU * index / SATELLITES
	return get_eye() + Vector3(cos(angle), 0.0, sin(angle)) * SATELLITE_ORBIT


func has_satellites() -> bool:
	return get_force() >= SATELLITE_FORCE


## Куда смерч пойдёт в ближайшие секунды: точки для карты.
func get_course() -> PackedVector3Array:
	var points: PackedVector3Array = []
	if kind != Kind.TORNADO or _path == null:
		return points
	var from: float = maxf(_time, 0.0) * TORNADO_SPEED
	var length: float = _path.get_baked_length()
	for i in 12:
		var way: float = from + COURSE_TIME * TORNADO_SPEED * i / 11.0
		if way > length:
			break
		points.append(_path.sample_baked(way))
	return points


## Конец боя или перезапуск: всё стихает сразу.
func reset() -> void:
	_quiet_waves = 0
	if kind != Kind.NONE:
		_end.rpc()


# --- Сервер решает ---

func _plan(number: int, _total: int) -> void:
	if number < FIRST_WAVE or kind != Kind.NONE:
		return
	_quiet_waves += 1
	if _quiet_waves < 3 and randf() > CHANCE:
		return
	await get_tree().create_timer(randf_range(9.0, 20.0), false).timeout
	if not is_inside_tree() or _waves.wave != number or _waves.is_preparing() or _waves.outcome != WaveManager.Outcome.NONE or kind != Kind.NONE:
		return
	var kinds: Array[Kind] = [Kind.TORNADO, Kind.METEORS, Kind.STORM]
	kinds.erase(_last)
	start(kinds.pick_random())


## Начинает бедствие сейчас. Смерчу нужен путь: его считают по числу seed.
func start(what: Kind) -> void:
	_quiet_waves = 0
	_last = what
	_begin.rpc(what, randi())


func _pick_target() -> Vector3:
	var center: Vector3 = _waves.get_cores()[0].global_position
	var reach: float = minf(Network.get_map_radius() * 0.5, 62.0)
	var roll: float = randf()
	var heroes: Array = get_tree().get_nodes_in_group("player").filter(func(hero: Player) -> bool: return hero.health.is_alive() and not hero.is_inside)
	var robots: Array = get_tree().get_nodes_in_group("enemies").filter(func(robot: Robot) -> bool: return robot.health.is_alive() and robot.global_position.distance_to(center) < reach * 1.6)
	var towers: Array = get_tree().get_nodes_in_group("turrets")
	var spot: Vector3
	if roll < 0.3 and heroes:
		spot = heroes.pick_random().global_position + _random_flat(7.0)
	elif roll < 0.62 and robots:
		spot = robots.pick_random().global_position + _random_flat(2.5)
	elif roll < 0.76 and towers:
		spot = towers.pick_random().global_position + _random_flat(7.0)
	elif roll < 0.82:
		spot = center + _random_flat(12.0)
	else:
		spot = center + _random_flat(reach)
	return _find_ground(spot)


func _random_flat(reach: float) -> Vector3:
	var way: Vector2 = Vector2.from_angle(randf() * TAU) * sqrt(randf()) * reach
	return Vector3(way.x, 0.0, way.y)


## Куда здесь упадёт то, что летит с неба: на крышу, скалу или землю.
func _find_ground(spot: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(spot.x, 90.0, spot.z), Vector3(spot.x, -20.0, spot.z), 1 | 32)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else Vector3(spot.x, 0.0, spot.z)


## Есть ли над точкой крыша: под ней молния не достанет.
func _is_sheltered(point: Vector3) -> bool:
	var from: Vector3 = point + Vector3.UP * 2.2
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 60.0, 1 | 32)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _hurt_robots(point: Vector3, radius: float, damage: int, share: float, giant_damage: int) -> void:
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if not robot.health.is_alive() or robot.global_position.distance_to(point) > radius + 0.6:
			continue
		var is_giant: bool = robot is Boss or not robot.is_head_deadly
		robot.knock_back(point)
		Robot.hurt_from(Robot.Hurt.OTHER, robot, giant_damage if is_giant else damage + roundi(robot.health.maximum * share))


func _hurt_structures(point: Vector3, radius: float, tower_damage: int, core_damage: int, stun: float = 0.0) -> void:
	for turret: Turret in get_tree().get_nodes_in_group("turrets"):
		if turret.is_mounted or turret.get_foot().distance_to(point) > radius + 1.0:
			continue
		if stun > 0.0:
			turret.stun(stun)
		turret.take_robot_damage(tower_damage)
	for home: Structure in _waves.get_cores():
		var blow: int = mini(core_damage, _core_budget)
		if blow > 0 and home.health.is_alive() and (home.global_position - point).length() < radius + home.radius:
			_core_budget -= blow
			home.take_robot_damage(blow)


# --- Происходит у всех ---

@rpc("authority", "call_local", "reliable")
func _begin(what: int, number: int) -> void:
	kind = what as Kind
	_time = -WARNING
	_tick = 0.0
	_next = 0.0
	_hero_wait = 0.0
	_throw_wait = TORNADO_GROW * 0.5
	_grip = 0.0
	_is_peak_told = false
	_core_budget = roundi(_waves.get_cores()[0].health.maximum * CORE_LIMIT)
	if kind == Kind.TORNADO:
		_path = _make_path(number)
	if Network.mode == Network.Mode.SERVER:
		return
	get_tree().call_group("player_ui", "show_big", tr(TITLES[kind]))
	var horn := AudioStreamPlayer.new()
	horn.stream = SIREN
	horn.bus = &"SFX"
	horn.volume_db = -4.0
	add_child(horn)
	horn.play()
	horn.finished.connect(horn.queue_free)
	if kind == Kind.TORNADO:
		_twister = Twister.new()
		add_child(_twister)
		_twister.global_position = _find_ground(_path.sample_baked(0.0))


@rpc("authority", "call_local", "reliable")
func _end() -> void:
	if kind == Kind.NONE:
		return
	kind = Kind.NONE
	_set_wind(Vector3.ZERO)
	if is_instance_valid(_twister):
		_twister.fade()
	_twister = null
	for small: Twister in _satellites:
		if is_instance_valid(small):
			small.fade()
	_satellites.clear()
	_grip = 0.0
	if Network.mode != Network.Mode.SERVER:
		get_tree().call_group("player_ui", "show_big", tr("БУРЯ СТИХЛА"))


## Упал метеорит или ударила молния: сервер назвал место.
@rpc("authority", "call_local", "reliable")
func _strike(point: Vector3, is_meteor: bool) -> void:
	var wait: float = METEOR_FALL if is_meteor else BOLT_WARNING
	if Network.mode != Network.Mode.SERVER:
		DangerZone.show_at(self, point, METEOR_RADIUS if is_meteor else BOLT_RADIUS, wait)
		if is_meteor:
			_show_meteor(point)
	await get_tree().create_timer(wait, false).timeout
	if not is_inside_tree():
		return
	if is_meteor:
		_land_meteor(point)
	else:
		_land_bolt(point)


func _physics_process(delta: float) -> void:
	_burn(delta)
	if kind == Kind.NONE:
		return
	_time += delta
	if _time < 0.0:
		return
	match kind:
		Kind.TORNADO:
			_run_tornado(delta)
		Kind.METEORS, Kind.STORM:
			if Network.is_host():
				_next -= delta
				if _next <= 0.0:
					var is_meteor: bool = kind == Kind.METEORS
					_next = METEOR_GAP * randf_range(0.6, 1.4) if is_meteor else randf_range(0.4, 0.95)
					_strike.rpc(_pick_target(), is_meteor)
	if Network.is_host() and kind != Kind.NONE and _time > LENGTHS[kind]:
		_end.rpc()


# --- Смерч ---

## Путь через карту мимо базы: от края до края, с двумя изгибами.
func _make_path(number: int) -> Curve3D:
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	var center: Vector3 = _waves.get_cores()[0].global_position * Vector3(1, 0, 1)
	var reach: float = minf(Network.get_map_radius() * 0.6, 150.0)
	var angle: float = dice.randf() * TAU
	var along := Vector3(cos(angle), 0.0, sin(angle))
	var side := Vector3(-along.z, 0.0, along.x)
	# Мимо базы он проходит то вплотную, то в стороне.
	var miss: float = dice.randf_range(6.0, 24.0) * (1.0 if dice.randf() < 0.5 else -1.0)
	var curve := Curve3D.new()
	var points: Array[Vector3] = [
		center - along * reach + side * dice.randf_range(-20.0, 20.0),
		center - along * reach * 0.45 + side * (miss + dice.randf_range(-14.0, 14.0)),
		center + side * miss,
		center + along * reach * 0.45 + side * (miss + dice.randf_range(-16.0, 16.0)),
		center + along * reach + side * dice.randf_range(-20.0, 20.0),
	]
	for i in points.size():
		var way: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * 0.25
		curve.add_point(points[i], -way, way)
	return curve


func _run_tornado(delta: float) -> void:
	var is_over: bool = _time * TORNADO_SPEED >= _path.get_baked_length()
	var eye: Vector3 = get_eye()
	var force: float = get_force()
	var core: float = get_core()
	var pull: float = TORNADO_PULL * lerpf(TORNADO_REACH.x, TORNADO_REACH.y, force)
	if Network.is_host():
		if is_over:
			_end.rpc()
			return
		_tick -= delta
		if _tick <= 0.0:
			_tick = TORNADO_TICK
			_spin_robots(eye, core, pull)
			_hurt_structures(eye, core, TORNADO_TOWER_DAMAGE, TORNADO_CORE_DAMAGE)
			get_tree().call_group("map_ruin", "hurt_at", eye, core + 1.0, TORNADO_RUIN * TORNADO_TICK * (0.4 + 0.6 * force))
			if has_satellites():
				for i in SATELLITES:
					_toss_robots(get_satellite(i))
		_throw_wait -= delta
		if _throw_wait <= 0.0 and force > 0.4:
			_throw_wait = randf_range(THROW_GAP.x, THROW_GAP.y) / (0.5 + 0.5 * force)
			_throw.rpc(eye, _pick_throw(eye, core))
	if Network.mode == Network.Mode.SERVER:
		return
	if is_instance_valid(_twister):
		var ground: Vector3 = _find_ground(eye)
		_twister.global_position = Vector3(eye.x, lerpf(_twister.global_position.y, minf(ground.y, 12.0), delta * 2.0), eye.z)
		_twister.set_force(force)
	_move_satellites()
	if force > 0.97 and not _is_peak_told:
		_is_peak_told = true
		get_tree().call_group("hud", "show_news", tr("Смерч набрал полную силу"), Color(1.0, 0.45, 0.25))
	_shake_wait -= delta
	if _shake_wait <= 0.0:
		_shake_wait = 0.3
		CameraShake.add(get_viewport().get_camera_3d(), eye, 0.15 + 0.25 * force)
		get_tree().call_group("map_style", "shake_at", eye, core * 0.28)
	_blow_hero(eye, delta, core, pull)


## Малые вихри появляются и пропадают вместе с силой столба.
func _move_satellites() -> void:
	var wanted: int = SATELLITES if has_satellites() else 0
	while _satellites.size() < wanted:
		var small := Twister.new()
		small.size = 0.3
		add_child(small)
		small.global_position = get_satellite(_satellites.size())
		_satellites.append(small)
	while _satellites.size() > wanted:
		var gone: Twister = _satellites.pop_back()
		if is_instance_valid(gone):
			gone.fade()
	for i in _satellites.size():
		var spot: Vector3 = get_satellite(i)
		_satellites[i].global_position = Vector3(spot.x, minf(_find_ground(spot).y, 12.0), spot.z)


func _spin_robots(eye: Vector3, core: float, pull_reach: float) -> void:
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if not robot.health.is_alive():
			continue
		var way: Vector3 = (robot.global_position - eye) * Vector3(1, 0, 1)
		var reach: float = core * (1.8 if robot.is_flying else 1.0)
		var is_giant: bool = robot is Boss or not robot.is_head_deadly
		var around: Vector3 = way.normalized().cross(Vector3.UP)
		if way.length() > reach:
			# Кого смерч уже выбросил или кто ещё падает, того второй раз не тянет.
			var is_thrown: bool = Time.get_ticks_msec() < int(robot.get_meta(&"thrown", 0)) or (not robot.is_flying and robot.global_position.y - eye.y > 4.0)
			if way.length() < pull_reach and not is_thrown:
				robot.chill(0.6, 0.5)
				# Тянет к себе по спирали, чем ближе, тем сильнее. Великаны только вязнут.
				var pull: float = 4.0 + 10.0 * (1.0 - way.length() / pull_reach)
				robot.hurl(-way.normalized() * pull + around * pull * 0.5 + Vector3.UP * 0.5, TORNADO_TICK + 0.1)
			continue
		if not is_giant and Time.get_ticks_msec() < int(robot.get_meta(&"thrown", 0)):
			continue
		if not is_giant:
			# В столбе враг кружит и поднимается, а наверху его выбрасывает наружу.
			if robot.global_position.y - eye.y < TORNADO_TOP:
				robot.hurl(around * 16.0 - way.normalized() * 5.0 + Vector3.UP * 14.0, TORNADO_TICK + 0.15)
				Robot.hurt_from(Robot.Hurt.OTHER, robot, maxi(1, roundi(robot.health.maximum * TORNADO_ROBOT_SHARE)))
			else:
				robot.hurl(around * 10.0 + way.normalized() * 22.0 + Vector3.UP * 3.0, 2.4)
				robot.set_meta(&"thrown", Time.get_ticks_msec() + 6000)
				Robot.hurt_from(Robot.Hurt.OTHER, robot, TORNADO_ROBOT_DAMAGE + roundi(robot.health.maximum * 0.3))
			continue
		Robot.hurt_from(Robot.Hurt.OTHER, robot, TORNADO_ROBOT_DAMAGE / 2)


## Малый вихрь подбрасывает и отшвыривает, но не затягивает.
func _toss_robots(spot: Vector3) -> void:
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if not robot.health.is_alive() or robot is Boss or not robot.is_head_deadly or robot.is_flying:
			continue
		var way: Vector3 = (robot.global_position - spot) * Vector3(1, 0, 1)
		if way.length() > SATELLITE_CORE or Time.get_ticks_msec() < int(robot.get_meta(&"thrown", 0)):
			continue
		var out: Vector3 = way.normalized() if way.length() > 0.1 else Vector3.RIGHT
		robot.hurl(out * 9.0 + Vector3.UP * 11.0, 0.5)
		robot.set_meta(&"thrown", Time.get_ticks_msec() + 2500)
		Robot.hurt_from(Robot.Hurt.OTHER, robot, SATELLITE_DAMAGE + roundi(robot.health.maximum * 0.05))


## Куда упадёт обломок: чаще во врагов рядом, иногда в героя или башню.
func _pick_throw(eye: Vector3, core: float) -> Vector3:
	var near: Array = get_tree().get_nodes_in_group("enemies").filter(func(robot: Variant) -> bool:
		if not is_instance_valid(robot) or not robot.health.is_alive():
			return false
		var far: float = ((robot.global_position - eye) * Vector3(1, 0, 1)).length()
		return far > core + THROW_RADIUS and far < THROW_REACH.y)
	if near and randf() < 0.55:
		return _find_ground(near.pick_random().global_position + _random_flat(2.5))
	var way: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(THROW_REACH.x, THROW_REACH.y)
	return _find_ground(eye + Vector3(way.x, 0.0, way.y))


## Обломок вылетает из столба и падает в названное сервером место.
@rpc("authority", "call_local", "reliable")
func _throw(from: Vector3, point: Vector3) -> void:
	if Network.mode != Network.Mode.SERVER:
		DangerZone.show_at(self, point, THROW_RADIUS, THROW_FLIGHT)
		_show_chunk(from + Vector3.UP * 16.0, point)
	await get_tree().create_timer(THROW_FLIGHT, false).timeout
	if not is_inside_tree():
		return
	if Network.is_host():
		_hurt_robots(point, THROW_RADIUS, THROW_ROBOT_DAMAGE, THROW_ROBOT_SHARE, THROW_GIANT_DAMAGE)
		_hurt_structures(point, THROW_RADIUS, THROW_TOWER_DAMAGE, THROW_CORE_DAMAGE)
		get_tree().call_group("map_ruin", "hurt_at", point, THROW_RADIUS, 22.0)
	if Network.mode == Network.Mode.SERVER:
		return
	Debris.throw_plates(self, point + Vector3.UP, 10, 1.6, Color(0.2, 0.19, 0.18), Vector3.UP * 5.0)
	Blast.burst(self, point + Vector3.UP * 0.4, 1.5)
	GroundMarks.add_crater(self, point, THROW_RADIUS * 0.5)
	CameraShake.add(get_viewport().get_camera_3d(), point, 0.8)
	get_tree().call_group("map_style", "shake_at", point, 1.2)
	_hit_hero(point, THROW_RADIUS, THROW_HERO_DAMAGE, Kind.TORNADO, 8.0)


## Летящий обломок: мятый лист железа кувыркается по дуге.
func _show_chunk(from: Vector3, to: Vector3) -> void:
	var chunk := MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(randf_range(1.6, 2.8), randf_range(0.18, 0.5), randf_range(1.0, 1.8))
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.13, 0.125, 0.12)
	metal.roughness = 0.75
	metal.metallic = 0.5
	plate.material = metal
	chunk.mesh = plate
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(chunk)
	chunk.global_position = from
	var top: float = maxf(from.y, to.y) + 14.0
	var spin := Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	var fly := func(part: float) -> void:
		if not is_instance_valid(chunk):
			return
		var flat: Vector3 = from.lerp(to, part)
		# Дуга: вверх от столба и вниз к цели.
		flat.y = lerpf(lerpf(from.y, top, part), lerpf(top, to.y, part), part)
		chunk.global_position = flat
		chunk.rotation = spin * part
	var tween: Tween = chunk.create_tween()
	tween.tween_method(fly, 0.0, 1.0, THROW_FLIGHT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(chunk.queue_free)


## Своего героя ветер тянет к смерчу, а в столбе кружит, поднимает и выбрасывает.
## Под крышей ветер слабее и от земли не отрывает: от смерча можно укрыться в здании.
func _blow_hero(eye: Vector3, delta: float, core: float, pull_reach: float) -> void:
	var hero: Player = Player.find_local(get_tree())
	_hero_wait -= delta
	if hero == null or not hero.health.is_alive() or hero.is_inside:
		_set_wind(Vector3.ZERO)
		_grip = 0.0
		return
	var way: Vector3 = (eye - hero.global_position) * Vector3(1, 0, 1)
	var far: float = way.length()
	var around: Vector3 = Vector3.UP.cross(way.normalized())
	if _grip > 0.0:
		_hold_hero(hero, eye, way, around, delta)
		return
	_blow_from_satellites(hero)
	# Столб высокий: вертолёт и самолёт он достаёт и в небе.
	if far > pull_reach or absf(hero.global_position.y - eye.y) > 70.0:
		_set_wind(Vector3.ZERO)
		return
	var is_sheltered: bool = hero.vehicle == null and _is_sheltered(hero.global_position)
	# Тянет к столбу и закручивает вокруг него; машину ветер тоже тащит (см. Player).
	hero.wind = (way.normalized() + around * 0.6) * TORNADO_WIND * (1.0 - far / pull_reach) * (0.6 + 0.6 * get_force()) * (SHELTER_WIND if is_sheltered else 1.0)
	if far < maxf(core, TORNADO_LIFT * 0.6) and _hero_wait <= 0.0 and not is_sheltered:
		_grip = GRIP_TIME
		_grip_tick = 0.0
		if hero.vehicle:
			hero.vehicle.toss()
		hero.take_damage(TORNADO_VEHICLE_DAMAGE if hero.vehicle else TORNADO_HERO_DAMAGE - 1, Player.Source.OTHER, NAMES[Kind.TORNADO])
		CameraShake.add(get_viewport().get_camera_3d(), hero.global_position, 1.2)


## Столб держит героя: кружит по кругу и поднимает, потом выбрасывает наружу.
func _hold_hero(hero: Player, eye: Vector3, way: Vector3, around: Vector3, delta: float) -> void:
	_grip -= delta
	_grip_tick -= delta
	hero.wind = Vector3.ZERO
	var is_flying: bool = hero.vehicle is Flyer
	if _grip <= 0.0:
		_hero_wait = 5.0
		hero.launch(-way.normalized() * 18.0 + around * 9.0 + Vector3.UP * (4.0 if is_flying else 8.0))
		if hero.health.is_alive():
			hero.take_damage(1, Player.Source.OTHER, NAMES[Kind.TORNADO])
		CameraShake.add(get_viewport().get_camera_3d(), hero.global_position, 1.0)
		return
	if _grip_tick <= 0.0:
		_grip_tick = GRIP_TICK
		# Держит на расстоянии четырёх метров от оси и не выше двадцати над землёй.
		var inward: Vector3 = way.normalized() * clampf((way.length() - 4.0) * 2.5, -8.0, 12.0)
		var lift: float = 10.0 if hero.global_position.y - eye.y < 20.0 else 1.0
		hero.launch(around * 14.0 + inward + Vector3.UP * (lift * (0.5 if is_flying else 1.0)))
		CameraShake.add(get_viewport().get_camera_3d(), hero.global_position, 0.5)


## Малый вихрь героя не держит, а подбрасывает.
func _blow_from_satellites(hero: Player) -> void:
	if _hero_wait > 0.0 or not has_satellites() or hero.vehicle is Flyer:
		return
	for i in SATELLITES:
		var way: Vector3 = (hero.global_position - get_satellite(i)) * Vector3(1, 0, 1)
		if way.length() < SATELLITE_CORE and absf(hero.global_position.y - get_eye().y) < 14.0 and not _is_sheltered(hero.global_position):
			_hero_wait = 2.5
			var out: Vector3 = way.normalized() if way.length() > 0.1 else Vector3.RIGHT
			if hero.vehicle:
				hero.vehicle.toss()
			hero.launch(out * 9.0 + Vector3.UP * 12.0)
			hero.take_damage(1, Player.Source.OTHER, NAMES[Kind.TORNADO])
			CameraShake.add(get_viewport().get_camera_3d(), hero.global_position, 0.8)
			return


func _set_wind(wind: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	var hero: Player = Player.find_local(get_tree())
	if hero:
		hero.wind = wind


# --- Метеориты ---

## Раскалённый камень летит наискось и тянет за собой огненный хвост.
func _show_meteor(point: Vector3) -> void:
	var rock := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.9
	ball.height = 1.8
	ball.radial_segments = 12
	ball.rings = 6
	var hot := StandardMaterial3D.new()
	hot.albedo_color = Color(0.12, 0.08, 0.06)
	hot.emission_enabled = true
	hot.emission = Color(1.0, 0.42, 0.1)
	hot.emission_energy_multiplier = 7.0
	hot.set_meta(Toaster.KEEP, true)
	ball.material = hot
	rock.mesh = ball
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(rock)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.5, 0.2)
	lamp.light_energy = 6.0
	lamp.omni_range = 22.0
	lamp.shadow_enabled = false
	rock.add_child(lamp)
	rock.add_child(_make_flames(40, 0.7, 2.6, Vector3.ZERO, 0.0, false))
	var slant: Vector3 = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 55.0 + Vector3.UP * 120.0
	rock.global_position = point + slant
	var whistle := AudioStreamPlayer3D.new()
	whistle.stream = METEOR_SOUND
	whistle.bus = &"SFX"
	whistle.unit_size = 30.0
	whistle.max_distance = 200.0
	whistle.pitch_scale = randf_range(0.75, 1.0)
	rock.add_child(whistle)
	whistle.play()
	var tween: Tween = rock.create_tween()
	tween.tween_property(rock, "global_position", point, METEOR_FALL).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(rock.queue_free)


func _land_meteor(point: Vector3) -> void:
	if Network.is_host():
		_hurt_robots(point, METEOR_RADIUS, METEOR_ROBOT_DAMAGE, METEOR_ROBOT_SHARE, METEOR_GIANT_DAMAGE)
		_hurt_structures(point, METEOR_RADIUS, METEOR_TOWER_DAMAGE, METEOR_CORE_DAMAGE)
		get_tree().call_group("map_ruin", "hurt_at", point, METEOR_RADIUS, METEOR_RUIN)
	# Каждый второй оставляет пожар.
	var has_fire: bool = int(absf(point.x * 7.0 + point.z * 3.0)) % 2 == 0
	if has_fire:
		_fires.append({"point": point, "left": FIRE_TIME})
	if Network.mode == Network.Mode.SERVER:
		return
	Blast.burst(self, point + Vector3.UP * 0.5, METEOR_RADIUS, Blast.Look.FIRE)
	GroundMarks.add_crater(self, point, METEOR_RADIUS * 0.8)
	CameraShake.add(get_viewport().get_camera_3d(), point, 1.2)
	Debris.throw_plates(self, point + Vector3.UP, 8, 1.4, Color(0.16, 0.13, 0.11), Vector3.UP * 5.0)
	get_tree().call_group("map_style", "shake_at", point, 1.6)
	if has_fire:
		var fire: GPUParticles3D = _make_flames(34, 1.0, 2.4, Vector3.UP * 4.5, FIRE_RADIUS * 0.7, true)
		add_child(fire)
		fire.global_position = point + Vector3.UP * 0.3
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.5, 0.18)
		lamp.light_energy = 3.0
		lamp.omni_range = 11.0
		lamp.position.y = 1.2
		fire.add_child(lamp)
		var tween: Tween = fire.create_tween()
		tween.tween_interval(FIRE_TIME)
		tween.tween_callback(func() -> void: fire.emitting = false)
		tween.tween_property(lamp, "light_energy", 0.0, 1.0)
		tween.tween_callback(fire.queue_free)
	_hit_hero(point, METEOR_RADIUS, METEOR_HERO_DAMAGE, Kind.METEORS, 13.0)


## Пожары после метеоритов: кто стоит в огне, тот горит.
func _burn(delta: float) -> void:
	if _fires.is_empty():
		return
	_fire_tick -= delta
	var is_tick: bool = _fire_tick <= 0.0
	if is_tick:
		_fire_tick = 0.5
	for i in range(_fires.size() - 1, -1, -1):
		_fires[i].left -= delta
		if _fires[i].left <= 0.0:
			_fires.remove_at(i)
			continue
		if not is_tick:
			continue
		var point: Vector3 = _fires[i].point
		if Network.is_host():
			for robot: Robot in get_tree().get_nodes_in_group("enemies"):
				if robot.health.is_alive() and not robot.is_flying and robot.global_position.distance_to(point) < FIRE_RADIUS:
					Robot.hurt_from(Robot.Hurt.OTHER, robot, 3)
		if Network.mode != Network.Mode.SERVER and int(_fires[i].left * 2.0) % 2 == 0:
			_hit_hero(point, FIRE_RADIUS, 1, Kind.METEORS, 0.0)


## Языки пламени: светящиеся пятна летят вверх и гаснут.
func _make_flames(amount: int, life: float, size: float, push: Vector3, spread: float, is_local: bool) -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = maxf(spread, 0.4)
	process.direction = Vector3.UP
	process.spread = 30.0
	process.initial_velocity_min = push.length() * 0.5
	process.initial_velocity_max = push.length()
	process.gravity = Vector3(0, 2.0, 0)
	process.scale_min = 0.5
	process.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.85, 0.45, 0.9))
	fade.add_point(0.45, Color(1.0, 0.35, 0.06, 0.7))
	fade.set_color(2, Color(0.2, 0.05, 0.02, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	var spot := Gradient.new()
	spot.set_color(0, Color(1, 1, 1, 1))
	spot.set_color(1, Color(1, 1, 1, 0))
	var picture := GradientTexture2D.new()
	picture.gradient = spot
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(0.5, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_texture = picture
	material.albedo_color = Color(3.0, 3.0, 3.0)
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.set_meta(Toaster.KEEP, true)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = material
	var flames := GPUParticles3D.new()
	flames.amount = amount
	flames.lifetime = life
	flames.local_coords = is_local
	flames.process_material = process
	flames.draw_pass_1 = quad
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return flames


# --- Гроза ---

func _land_bolt(point: Vector3) -> void:
	if Network.is_host():
		_hurt_robots(point, BOLT_RADIUS, BOLT_ROBOT_DAMAGE, BOLT_ROBOT_SHARE, BOLT_GIANT_DAMAGE)
		_hurt_structures(point, BOLT_RADIUS, BOLT_TOWER_DAMAGE, 0, BOLT_STUN)
	if Network.mode == Network.Mode.SERVER:
		return
	var sky: Vector3 = point + Vector3(randf_range(-14, 14), 95.0, randf_range(-14, 14))
	Lightning.strike(self, sky, point, BOLT_COLOR, 0.42)
	Lightning.strike(self, sky.lerp(point, 0.45), point + _random_flat(9.0) + Vector3.UP * 9.0, BOLT_COLOR, 0.16)
	Blast.burst(self, point + Vector3.UP * 0.4, 1.8, Blast.Look.PLASMA)
	GroundMarks.add_crater(self, point, 1.6)
	CameraShake.add(get_viewport().get_camera_3d(), point, 0.7)
	var lamp := OmniLight3D.new()
	lamp.light_color = BOLT_COLOR
	lamp.light_energy = 40.0
	lamp.omni_range = 70.0
	lamp.shadow_enabled = false
	add_child(lamp)
	lamp.global_position = point + Vector3.UP * 9.0
	var tween: Tween = lamp.create_tween()
	tween.tween_property(lamp, "light_energy", 0.0, 0.4)
	tween.tween_callback(lamp.queue_free)
	var crack := AudioStreamPlayer3D.new()
	crack.stream = THUNDER
	crack.bus = &"SFX"
	crack.unit_size = 45.0
	crack.max_distance = 320.0
	crack.pitch_scale = randf_range(0.85, 1.2)
	add_child(crack)
	crack.global_position = point
	crack.play()
	crack.finished.connect(crack.queue_free)
	_hit_hero(point, BOLT_RADIUS, BOLT_HERO_DAMAGE, Kind.STORM, 0.0)


## Удар по своему герою. Под крышей молния не страшна.
func _hit_hero(point: Vector3, radius: float, damage: int, what: Kind, push: float) -> void:
	var hero: Player = Player.find_local(get_tree())
	if hero == null or not hero.health.is_alive() or hero.is_inside or hero.global_position.distance_to(point) > radius:
		return
	if what != Kind.METEORS and _is_sheltered(hero.global_position):
		return
	hero.take_damage(damage, Player.Source.OTHER, NAMES[what])
	if push > 0.0 and hero.vehicle == null:
		var way: Vector3 = (hero.global_position - point) * Vector3(1, 0, 1)
		hero.launch(way.normalized() * push + Vector3.UP * 7.0)
