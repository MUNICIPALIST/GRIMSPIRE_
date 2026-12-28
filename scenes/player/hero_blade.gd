class_name HeroBlade
extends Node
## Энергоклинок «Дуга» в руках героя. ЛКМ — серия из трёх ударов, ПКМ — блок
## (часть выстрелов отражается во врага), Shift+ЛКМ на бегу — рывок с разрезом,
## ЛКМ в прыжке — удар сверху, R — бросок клинка, ПКМ+ЛКМ — ударная волна.
## Попал ли удар, решает компьютер самого героя, как и с выстрелами.
## Остальные игроки видят только движения (_show).

enum Move { NONE, SLASH_A, SLASH_B, CHOP, DASH, SLAM, THROW, WAVE }

## Замах, сам удар и возврат, секунды.
const TIMES: Dictionary[Move, Array] = {
	Move.SLASH_A: [0.07, 0.13, 0.22], Move.SLASH_B: [0.06, 0.13, 0.22], Move.CHOP: [0.13, 0.13, 0.3],
	Move.DASH: [0.04, 0.24, 0.22], Move.SLAM: [0.1, 1.6, 0.4], Move.THROW: [0.12, 0.7, 0.18], Move.WAVE: [0.14, 0.12, 0.32],
}
const DAMAGE: Dictionary[Move, int] = {
	Move.SLASH_A: 9, Move.SLASH_B: 9, Move.CHOP: 16, Move.DASH: 14, Move.SLAM: 22, Move.THROW: 12, Move.WAVE: 6,
}
## Сколько секунд ждать приём заново.
const WAITS: Dictionary[Move, float] = {Move.DASH: 3.0, Move.SLAM: 4.0, Move.THROW: 5.0, Move.WAVE: 7.0}
const COMBO: Array[Move] = [Move.SLASH_A, Move.SLASH_B, Move.CHOP]
## Следующий удар серии надо начать не позже этого срока.
const COMBO_WINDOW: float = 0.55
const REACH: float = 3.6
## Насколько враг может быть сбоку: 0.2 — почти полукруг перед героем.
const ARC: float = 0.2
## Больше врагов за один взмах не раним: клинок не должен косить толпу целиком.
const HIT_LIMIT: int = 4
const GUARD_FACTOR: float = 0.3
const DASH_SPEED: float = 27.0
const DASH_TIME: float = 0.24
const DASH_REACH: float = 2.6
const SLAM_SPEED: float = 32.0
const SLAM_HEIGHT: float = 1.8
const SLAM_RADIUS: float = 5.5
const THROW_RANGE: float = 22.0
const THROW_REACH: float = 1.8
const WAVE_RANGE: float = 13.0
const WAVE_PUSH: float = 20.0
const COLOR := Color(0.35, 0.95, 1.0)
const BEAM: PackedScene = preload("res://scenes/weapons/laser_beam.tscn")
const SWING_SOUND: AudioStream = preload("res://assets/audio/hero_melee.wav")
const HIT_SOUND: AudioStream = preload("res://assets/audio/impact.wav")
const POWER_SOUND: AudioStream = preload("res://assets/audio/ability_zap.wav")

## Позы в осях скелета: вперёд — плюс Z, вправо — минус X. Куда смотрит клинок
## и где рукоять относительно правого плеча.
const IDLE_WAY := Vector3(0.38, 0.8, 0.46)
const IDLE_PLACE := Vector3(0.12, -0.36, 0.3)
const GUARD_WAY := Vector3(0.9, 0.42, 0.2)
const GUARD_PLACE := Vector3(-0.02, -0.14, 0.44)

var move: Move = Move.NONE
var is_guarding: bool = false

var _time: float = 0.0
var _combo: int = 0
var _combo_time: float = 0.0
var _has_struck: bool = false
var _waits: Dictionary[Move, float] = {}
var _struck: Array[Node] = []
var _guard_rest: float = 0.0
var _guard_shown: float = 0.0
var _flying: Node3D
var _trail: MeshInstance3D
var _samples: Array[Vector3] = []
var _sound: AudioStreamPlayer3D

@onready var _hero: Player = get_parent()


func _ready() -> void:
	if Network.mode == Network.Mode.SERVER:
		set_process(false)
		return
	_sound = AudioStreamPlayer3D.new()
	_sound.bus = &"SFX"
	_sound.unit_size = 6.0
	_sound.max_distance = 45.0
	_hero.add_child.call_deferred(_sound)
	_trail = MeshInstance3D.new()
	_trail.mesh = ImmediateMesh.new()
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.vertex_color_use_as_albedo = true
	look.set_meta(Toaster.KEEP, true)
	_trail.material_override = look
	add_child(_trail)


func is_held() -> bool:
	return _hero.get_weapon().is_blade


## Игрок нажал удар. Возвращает, начался ли приём.
func attack() -> bool:
	if not is_held() or not _can_start():
		return false
	var next: Move = COMBO[_combo]
	if not _hero.is_on_floor() and _get_height() > SLAM_HEIGHT and _is_ready(Move.SLAM):
		next = Move.SLAM
	elif Input.is_action_pressed("aim") and _is_ready(Move.WAVE):
		next = Move.WAVE
	elif Input.is_action_pressed("sprint") and _hero.is_on_floor() and Vector2(_hero.velocity.x, _hero.velocity.z).length() > 4.0 and _is_ready(Move.DASH):
		next = Move.DASH
	_begin(next)
	return true


## Бросок клинка: летит вперёд и возвращается в руку.
func throw() -> void:
	if is_held() and _can_start() and _is_ready(Move.THROW):
		_begin(Move.THROW)


## Сколько секунд до приёма. Для подсказки на экране.
func get_wait(which: Move) -> float:
	return _waits.get(which, 0.0)


## Блок: сколько урона проходит. Отбитое копим, потому что здоровье целое.
func guard(amount: int, source: int) -> int:
	if not is_guarding or not is_held() or source == Player.Source.OTHER:
		return amount
	_guard_rest += amount * GUARD_FACTOR
	var passed: int = floori(_guard_rest + 0.001)
	_guard_rest -= passed
	if amount > passed:
		_deflect(amount - passed, source == Player.Source.SHOT)
	return passed


func _can_start() -> bool:
	if not _hero.health.is_alive() or _hero.vehicle or _hero.climb.is_active or not _hero.moves.can_shoot():
		return false
	if move == Move.NONE:
		return true
	# Серию можно продолжить, как только клинок прошёл дугу.
	return move in COMBO and _time >= TIMES[move][0] + TIMES[move][1]


func _is_ready(which: Move) -> bool:
	return _waits.get(which, 0.0) <= 0.0


func _get_height() -> float:
	var from: Vector3 = _hero.global_position + Vector3.UP * 0.3
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, Player.WORLD_LAYER)
	var hit: Dictionary = _hero.get_world_3d().direct_space_state.intersect_ray(query)
	return from.y - hit.position.y if hit else 60.0


func _begin(next: Move) -> void:
	if next in COMBO:
		_combo = (COMBO.find(next) + 1) % COMBO.size()
		_combo_time = TIMES[next][0] + TIMES[next][1] + COMBO_WINDOW
	else:
		_combo = 0
		_waits[next] = WAITS[next]
	_hero.face_view()
	match next:
		Move.DASH:
			_hero.dash(_get_look() * DASH_SPEED, DASH_TIME)
		Move.SLAM:
			_hero.velocity = Vector3(_hero.velocity.x * 0.3, -SLAM_SPEED, _hero.velocity.z * 0.3)
	_start(next)
	if Network.is_online():
		_show.rpc(next)


## Товарищи видят приём, но никого им не ранят.
@rpc("any_peer", "call_remote", "reliable")
func _show(next: int) -> void:
	if multiplayer.get_remote_sender_id() == _hero.peer_id and next > Move.NONE and next <= Move.WAVE:
		_start(next as Move)


@rpc("any_peer", "call_remote", "reliable")
func _show_guard(value: bool) -> void:
	if multiplayer.get_remote_sender_id() == _hero.peer_id:
		is_guarding = value


func _start(next: Move) -> void:
	move = next
	_time = 0.0
	_has_struck = false
	_struck.clear()
	_samples.clear()
	_play(SWING_SOUND if next in COMBO or next == Move.DASH else POWER_SOUND, 1.25 if next == Move.CHOP else randf_range(1.5, 1.8))


func _physics_process(delta: float) -> void:
	for which: Move in _waits:
		_waits[which] = maxf(_waits[which] - delta, 0.0)
	_combo_time -= delta
	if _combo_time <= 0.0 and move == Move.NONE:
		_combo = 0
	if _hero.is_local:
		var wish: bool = move == Move.NONE and is_held() and _hero.is_controlled() and _hero.health.is_alive() and Input.is_action_pressed("aim") and not _hero.vehicle
		if wish != is_guarding:
			is_guarding = wish
			if Network.is_online():
				_show_guard.rpc(wish)
	if move == Move.NONE:
		return
	if not is_held() or not _hero.health.is_alive():
		_stop()
		return
	_time += delta
	var times: Array = TIMES[move]
	if _hero.is_local:
		_act(times)
	if move == Move.SLAM and not _has_struck and _hero.is_local:
		# Падаем, сколько надо: срок приёма ждёт земли.
		_time = minf(_time, times[0] + times[1] * 0.5) if _time < times[0] + 4.0 else _time
	elif move == Move.SLAM and not _has_struck and _time > times[0] + times[1]:
		_has_struck = true
	if move == Move.SLAM and _has_struck and _time < times[0] + times[1]:
		# Приземлились раньше срока: сразу к возврату.
		_time = times[0] + times[1]
	if _time >= times[0] + times[1] + times[2]:
		_stop()


func _stop() -> void:
	move = Move.NONE
	# Погибший пушку роняет: возвращать её в руку нельзя.
	if _hero.health.is_alive():
		_set_blade_shown(true)
	if is_instance_valid(_flying):
		_flying.queue_free()


## Всё, что ранит: считает только компьютер самого героя.
func _act(times: Array) -> void:
	var is_swinging: bool = _time >= times[0] and _time < times[0] + times[1]
	match move:
		Move.SLASH_A, Move.SLASH_B, Move.CHOP:
			if _time >= times[0] + times[1] * 0.4 and not _has_struck:
				_has_struck = true
				_cut(REACH + (0.5 if move == Move.CHOP else 0.0), ARC, DAMAGE[move])
		Move.DASH:
			if is_swinging:
				_cut(DASH_REACH, -0.3, DAMAGE[move])
		Move.SLAM:
			if _hero.climb.is_active or _time > times[0] + 4.0:
				_stop()
			elif not _has_struck and _time >= times[0] and _hero.is_on_floor():
				_has_struck = true
				_land()
			elif not _has_struck:
				_hero.velocity.y = minf(_hero.velocity.y, -SLAM_SPEED)
		Move.THROW:
			if is_swinging:
				_fly((_time - times[0]) / times[1])
		Move.WAVE:
			if _time >= times[0] and not _has_struck:
				_has_struck = true
				_push()


func _get_look() -> Vector3:
	var look: Vector3 = -_hero.get_view_basis().z * Vector3(1, 0, 1)
	return look.normalized() if look.length() > 0.01 else Vector3.FORWARD


## Все чужие рядом: враги и, в «базах», герои другой команды.
func _get_foes() -> Array[Node3D]:
	var foes: Array[Node3D] = []
	for body: Node in _hero.get_tree().get_nodes_in_group("enemies") + _hero.get_tree().get_nodes_in_group("player"):
		if body != _hero and body.team != _hero.team and body.health.is_alive() and not body in _struck:
			foes.append(body)
	return foes


## Дуга перед героем. arc — насколько цель может быть сбоку (косинус угла).
func _cut(reach: float, arc: float, damage: int) -> void:
	var from: Vector3 = _hero.get_aim_point()
	var look: Vector3 = _get_look()
	var near: Array[Node3D] = []
	for foe: Node3D in _get_foes():
		var to: Vector3 = foe.get_aim_point() - from
		var size: float = foe.aim_height * 0.45 if foe is Robot else 0.4
		var flat := Vector3(to.x, 0.0, to.z)
		if flat.length() > reach + size or absf(to.y) > 2.6 + size or (flat.length() > 1.0 and flat.normalized().dot(look) < arc):
			continue
		near.append(foe)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	for foe: Node3D in near.slice(0, maxi(HIT_LIMIT - _struck.size(), 0)):
		_hurt(foe, damage, look)


func _hurt(foe: Node3D, damage: int, way: Vector3) -> void:
	_struck.append(foe)
	var point: Vector3 = foe.get_aim_point()
	if foe is Robot:
		var robot: Robot = foe
		var is_kill: bool = robot.health.current <= damage
		# Не BLAST: тот отбрасывает на 10 м, и серия не достаёт.
		robot.feel_hit(Robot.Part.BODY, way, damage)
		robot.take_damage(damage)
		_hero.hit_confirmed.emit(is_kill, false)
	else:
		foe.take_damage(maxi(damage / 4, 2), Player.Source.MELEE, _hero.get_title())
		_hero.hit_confirmed.emit(false, false)
	Impact.burst(_hero.get_tree(), point, -way)
	_play(HIT_SOUND, randf_range(1.3, 1.6))
	CameraShake.add(_hero.get_viewport().get_camera_3d(), _hero.global_position, 0.35)


## Удар сверху: волна вокруг места, куда упал герой.
func _land() -> void:
	var point: Vector3 = _hero.global_position
	var count: int = 0
	for foe: Node3D in _get_foes():
		var to: Vector3 = foe.global_position - point
		if to.length() > SLAM_RADIUS + (foe.aim_height * 0.4 if foe is Robot else 0.0) or count >= HIT_LIMIT + 2:
			continue
		count += 1
		var out: Vector3 = (to * Vector3(1, 0, 1)).normalized()
		_hurt(foe, DAMAGE[Move.SLAM], out)
		if foe is Robot:
			foe.hurl_by_hero(out * 9.0 + Vector3.UP * 8.0)
	_show_burst(point, SLAM_RADIUS)
	if Network.is_online():
		_show_power.rpc(point, SLAM_RADIUS)


## Ударная волна: расталкивает всех в конусе перед героем.
func _push() -> void:
	var from: Vector3 = _hero.get_aim_point()
	var look: Vector3 = _get_look()
	var count: int = 0
	for foe: Node3D in _get_foes():
		var to: Vector3 = (foe.get_aim_point() - from) * Vector3(1, 0, 1)
		if to.length() > WAVE_RANGE or to.normalized().dot(look) < 0.55 or count >= HIT_LIMIT + 2:
			continue
		count += 1
		_hurt(foe, DAMAGE[Move.WAVE], look)
		if foe is Robot:
			foe.hurl_by_hero(look * WAVE_PUSH * (1.0 - to.length() / WAVE_RANGE * 0.5) + Vector3.UP * 7.0)
	var point: Vector3 = _hero.global_position + look * 3.0
	_show_burst(point, WAVE_RANGE * 0.6)
	if Network.is_online():
		_show_power.rpc(point, WAVE_RANGE * 0.6)


@rpc("any_peer", "call_remote", "reliable")
func _show_power(point: Vector3, size: float) -> void:
	if multiplayer.get_remote_sender_id() == _hero.peer_id and point.distance_to(_hero.global_position) < 30.0:
		if move == Move.SLAM:
			_has_struck = true
		_show_burst(point, clampf(size, 1.0, 10.0))


func _show_burst(point: Vector3, size: float) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	var level: Node = _hero.get_tree().current_scene
	BossArrival.send_ring(level, point + Vector3.UP * 0.2, size * 2.0, COLOR, 0.45)
	Blast.burst(level, point + Vector3.UP * 0.6, 0.55, Blast.Look.PLASMA)
	CameraShake.add(_hero.get_viewport().get_camera_3d(), point, 0.7)


## Брошенный клинок: туда и обратно, ранит всех на пути.
func _fly(part: float) -> void:
	var from: Vector3 = _hero.get_aim_point()
	var look: Vector3 = -_hero.get_view_basis().z
	var reach: float = THROW_RANGE
	var wall := PhysicsRayQueryParameters3D.create(from, from + look * THROW_RANGE, Player.WORLD_LAYER)
	var hit: Dictionary = _hero.get_world_3d().direct_space_state.intersect_ray(wall)
	if hit:
		reach = maxf(from.distance_to(hit.position) - 0.5, 1.0)
	var point: Vector3 = from + look * reach * sin(part * PI)
	for foe: Node3D in _get_foes():
		if _struck.size() >= HIT_LIMIT + 1:
			break
		if foe.get_aim_point().distance_to(point) < THROW_REACH + (foe.aim_height * 0.4 if foe is Robot else 0.0):
			_hurt(foe, DAMAGE[Move.THROW], look)


## Отбитый выстрел уходит в ближнего врага перед героем.
func _deflect(amount: int, is_shot: bool) -> void:
	# Отбивает только компьютер самого героя: у остальных его взгляд устарел.
	if not _hero.is_local or Network.mode == Network.Mode.SERVER:
		return
	var from: Vector3 = _hero.get_aim_point() + _get_look() * 0.6
	_play(HIT_SOUND, 2.0)
	Impact.burst(_hero.get_tree(), from, _get_look())
	if not is_shot:
		return
	var best: Robot = null
	var best_part: float = 0.6
	for robot: Robot in _hero.get_tree().get_nodes_in_group("enemies"):
		var to: Vector3 = robot.get_aim_point() - from
		if robot.team == _hero.team or not robot.health.is_alive() or to.length() > 40.0:
			continue
		var part: float = to.normalized().dot(-_hero.get_view_basis().z)
		if part > best_part:
			best = robot
			best_part = part
	if best == null or Team.cast_ray(_hero.get_world_3d(), from, best.get_aim_point(), Player.WORLD_LAYER, [] as Array[RID], _hero.team):
		return
	best.take_damage(amount * 2)
	var beam: LaserBeam = BEAM.instantiate()
	_hero.get_tree().current_scene.add_child(beam)
	beam.show_between(from, best.get_aim_point())


func _play(stream: AudioStream, pitch: float) -> void:
	if _sound and _sound.is_inside_tree():
		_sound.stream = stream
		_sound.pitch_scale = pitch
		_sound.volume_db = -6.0
		_sound.play()


# --- Вид: поза клинка, след и брошенный клинок ---

func _process(delta: float) -> void:
	var aim: HeroAim = _hero.get_hero_aim()
	var is_shown: bool = is_held() and _hero.health.is_alive() and _hero.vehicle == null
	aim.is_blade = is_shown
	_hero.get_view_model().is_blade = is_shown
	if not is_shown:
		_trail.hide()
		return
	_guard_shown = move_toward(_guard_shown, float(is_guarding), delta * 9.0)
	var pose: Array = _get_pose()
	aim.blade_way = pose[0]
	aim.blade_place = pose[1]
	aim.blade_twist = pose[2]
	var view: ViewModel = _hero.get_view_model()
	view.blade_way = pose[0]
	view.blade_place = pose[1]
	_update_flying()
	_update_trail(aim)


## Куда смотрит клинок, где рукоять и насколько довернут корпус.
func _get_pose() -> Array:
	var rest_way: Vector3 = IDLE_WAY.normalized().slerp(GUARD_WAY.normalized(), _guard_shown)
	var rest_place: Vector3 = IDLE_PLACE.lerp(GUARD_PLACE, _guard_shown)
	if move == Move.NONE:
		return [rest_way, rest_place, 0.0]
	var times: Array = TIMES[move]
	var swing: float = clampf((_time - times[0]) / times[1], 0.0, 1.0)
	var eased: float = swing * swing * (3.0 - 2.0 * swing)
	var way: Vector3
	var place: Vector3
	var twist: float = 0.0
	match move:
		Move.SLASH_A, Move.DASH:
			# Справа налево, чуть сверху вниз.
			way = Basis(Vector3(0.22, 1.0, 0.0).normalized(), lerpf(-1.9, 1.7, eased)) * Vector3(0.0, 0.12, 1.0).normalized()
			place = Vector3(-0.14, -0.16, 0.3).lerp(Vector3(0.32, -0.3, 0.3), eased)
			twist = lerpf(0.45, -0.5, eased)
		Move.SLASH_B, Move.THROW:
			# Обратно: слева направо.
			way = Basis(Vector3(-0.28, 1.0, 0.0).normalized(), lerpf(1.8, -1.8, eased)) * Vector3(0.0, 0.1, 1.0).normalized()
			place = Vector3(0.34, -0.2, 0.3).lerp(Vector3(-0.2, -0.3, 0.3), eased)
			twist = lerpf(-0.5, 0.45, eased)
		Move.CHOP:
			# Сверху вниз из-за головы.
			way = Basis(Vector3.RIGHT, lerpf(-0.55, 2.0, eased)) * Vector3.UP
			place = Vector3(0.1, 0.12, 0.16).lerp(Vector3(0.1, -0.42, 0.42), eased)
		Move.SLAM:
			# Клинок остриём вниз, обеими руками.
			way = Vector3(0.0, -1.0, 0.25).normalized()
			place = Vector3(0.12, 0.05, 0.3).lerp(Vector3(0.12, -0.3, 0.34), float(_has_struck))
		Move.WAVE:
			# Выпад вперёд.
			way = Vector3(0.0, 0.08, 1.0).normalized()
			place = Vector3(0.1, -0.2, 0.08).lerp(Vector3(0.1, -0.14, 0.52), eased)
	# Замах: из стойки к началу дуги. Возврат: обратно в стойку.
	var windup: float = clampf(_time / maxf(times[0], 0.001), 0.0, 1.0)
	var back: float = clampf((_time - times[0] - times[1]) / times[2], 0.0, 1.0)
	back = back * back * (3.0 - 2.0 * back)
	var blend: float = windup * (1.0 - back)
	return [rest_way.slerp(way, blend), rest_place.lerp(place, blend), twist * blend]


func _set_blade_shown(value: bool) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	_hero.get_hero_aim().set_gun_shown(value)
	_hero.get_view_model().set_gun_shown(value)


## Клинок в полёте: крутится колесом перед героем.
func _update_flying() -> void:
	var times: Array = TIMES[Move.THROW]
	var is_out: bool = move == Move.THROW and _time >= times[0] and _time < times[0] + times[1]
	if not is_out:
		if is_instance_valid(_flying):
			_flying.queue_free()
			_flying = null
			if _hero.health.is_alive():
				_set_blade_shown(true)
		return
	if not is_instance_valid(_flying):
		_flying = _hero.get_weapon().model.instantiate()
		_flying.top_level = true
		add_child(_flying)
		_set_blade_shown(false)
	var part: float = (_time - times[0]) / times[1]
	var look: Vector3 = -_hero.get_view_basis().z
	var from: Vector3 = _hero.get_aim_point()
	var reach: float = THROW_RANGE
	var wall := PhysicsRayQueryParameters3D.create(from, from + look * THROW_RANGE, Player.WORLD_LAYER)
	var hit: Dictionary = _hero.get_world_3d().direct_space_state.intersect_ray(wall)
	if hit:
		reach = maxf(from.distance_to(hit.position) - 0.5, 1.0)
	var spin := Basis(Vector3.UP, _time * 34.0)
	# Рукоять у модели в нуле, поэтому крутим вокруг середины клинка.
	_flying.global_transform = Transform3D(spin, from + look * reach * sin(part * PI) - spin * Vector3(0.0, 0.0, -0.65))


## Светящийся след за клинком, пока идёт взмах.
func _update_trail(aim: HeroAim) -> void:
	var times: Array = TIMES.get(move, [0.0, 0.0, 0.0])
	var is_swinging: bool = move in [Move.SLASH_A, Move.SLASH_B, Move.CHOP, Move.DASH] and _time >= times[0] * 0.5 and _time < times[0] + times[1] + 0.08
	if is_swinging and not (_hero.is_local and _hero.is_in_eyes()):
		_samples.append(aim.get_gun_point(Vector3(0.0, 0.0, -0.3)))
		_samples.append(aim.get_gun_point(Vector3(0.0, 0.0, -1.38)))
	elif _samples.size() >= 2:
		_samples = _samples.slice(2)
	while _samples.size() > 24:
		_samples = _samples.slice(2)
	var mesh: ImmediateMesh = _trail.mesh
	mesh.clear_surfaces()
	_trail.visible = _samples.size() >= 4
	if not _trail.visible:
		return
	_trail.global_transform = Transform3D.IDENTITY
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var count: int = _samples.size() / 2
	for i in count:
		var shade: float = float(i + 1) / count
		mesh.surface_set_color(Color(COLOR, 0.0))
		mesh.surface_add_vertex(_samples[i * 2])
		mesh.surface_set_color(Color(COLOR, 0.55 * shade * shade))
		mesh.surface_add_vertex(_samples[i * 2 + 1])
	mesh.surface_end()
