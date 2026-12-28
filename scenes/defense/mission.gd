class_name Mission
extends Node3D
## Задание в здании во время волны. Три вида: запустить пульт, перебить засаду
## или вынести груз на базу. Когда герой входит в здание, срабатывает тревога
## и внутри появляются враги. Они охотятся на героев, а волна их не ждёт.
## Решает всё сервер, остальные только показывают (см. _sync).

enum Kind {
	LAUNCH, CLEAR, CARGO,
	HUNT, ## Командир врага идёт к базе: убей его раньше.
	DEFUSE, ## Заряд у базы: обезвредь, пока не рванул.
	HOLD, ## Зона высадки: удержи её под атакой.
	RELAY, ## Три маяка по очереди: включил один — загорается следующий.
}
enum State {
	WAIT, ## Внутри ещё никого не было.
	FIGHT, ## Засада сработала.
	CARRY, ## Груз кто-то несёт.
	DONE,
	FAILED,
}

## Что делать в каждом здании: вид, надпись на экране, что даёт и как это назвать.
const SITES: Dictionary[String, Dictionary] = {
	"Power": {"kind": Kind.LAUNCH, "text": "Запусти электростанцию", "bonus": "power", "gift": "башни стреляют на 50% быстрее"},
	"Command": {"kind": Kind.LAUNCH, "text": "Включи наведение в штабе", "bonus": "strikes", "gift": "удары с орбиты по врагам"},
	"Barracks": {"kind": Kind.CLEAR, "text": "Отбей казарму", "bonus": "repair", "gift": "база и башни починены"},
	"Warehouse": {"kind": Kind.CLEAR, "text": "Отбей склад оружия", "bonus": "ammo", "gift": "урон героев на 50% больше"},
	"Hangar": {"kind": Kind.CARGO, "text": "Вынеси груз из ангара", "bonus": "credits", "gift": "двойная награда"},
	"Lab": {"kind": Kind.CARGO, "text": "Спаси данные из лаборатории", "bonus": "skill", "gift": "очко прокачки"},
	# Большие здания внешнего кольца: `far` — до них далеко, времени и награды больше.
	"Terminal": {"kind": Kind.CLEAR, "far": true, "text": "Отбей терминал космопорта", "bonus": "ammo", "gift": "урон героев на 50% больше"},
	"Factory": {"kind": Kind.LAUNCH, "far": true, "text": "Запусти сборочную линию цеха", "bonus": "power", "gift": "башни стреляют на 50% быстрее"},
	"Research": {"kind": Kind.CARGO, "far": true, "text": "Вынеси образцы из комплекса", "bonus": "skill", "gift": "очко прокачки"},
	# Задания под открытым небом: здания у них нет, место выбирает DefenseWaves.
	"Hunt": {"kind": Kind.HUNT, "text": "Убей командира врага", "bonus": "skill", "gift": "очко прокачки"},
	"Bomb": {"kind": Kind.DEFUSE, "text": "Обезвредь заряд у базы", "bonus": "repair", "gift": "база и башни починены"},
	"Zone": {"kind": Kind.HOLD, "text": "Удержи зону высадки", "bonus": "credits", "gift": "двойная награда"},
	"Relay": {"kind": Kind.RELAY, "text": "Включи три маяка связи", "bonus": "strikes", "gift": "удары с орбиты по врагам"},
	# Задания у больших ориентиров карты: `place` — узел в Field. Здания нет, место рядом с ним.
	"Wreck": {"kind": Kind.LAUNCH, "place": "Wreck", "text": "Запусти реактор крейсера", "bonus": "ammo", "gift": "урон героев на 50% больше"},
	"Reactor": {"kind": Kind.LAUNCH, "place": "Reactor", "text": "Запусти термоядерный реактор", "bonus": "power", "gift": "башни стреляют на 50% быстрее"},
	"Radar": {"kind": Kind.LAUNCH, "place": "Radar", "text": "Наведи радар на флот врага", "bonus": "strikes", "gift": "удары с орбиты по врагам"},
	"Launch": {"kind": Kind.LAUNCH, "place": "Launch", "text": "Запусти ракету со стартового стола", "bonus": "repair", "gift": "база и башни починены"},
	"Rig": {"kind": Kind.CARGO, "place": "Rig", "text": "Вынеси топливные стержни с буровой", "bonus": "credits", "gift": "двойная награда"},
	"Spire": {"kind": Kind.LAUNCH, "place": "Spire", "text": "Включи передатчик у вышки", "bonus": "strikes", "gift": "удары с орбиты по врагам"},
	"Colossus": {"kind": Kind.CARGO, "place": "Colossus", "text": "Вынеси ядро гиганта", "bonus": "skill", "gift": "очко прокачки"},
}
## Откуда до базы ставить задание под открытым небом: ближе и дальше, метров.
const FIELD_RANGES: Dictionary[Kind, Vector2] = {Kind.HUNT: Vector2(70, 100), Kind.DEFUSE: Vector2(20, 30), Kind.HOLD: Vector2(42, 65), Kind.RELAY: Vector2(45, 80)}
## Сколько секунд стоять у цели и на каком расстоянии.
const WORK_TIMES: Dictionary[Kind, float] = {Kind.LAUNCH: 12.0, Kind.DEFUSE: 9.0, Kind.HOLD: 28.0, Kind.RELAY: 18.0}
## Сколько маяков в задании RELAY.
const RELAYS: int = 3
const WORK_RADII: Dictionary[Kind, float] = {Kind.LAUNCH: 3.0, Kind.DEFUSE: 2.6, Kind.HOLD: 7.0, Kind.RELAY: 3.5}
## С какого расстояния задание под открытым небом замечает героя.
const FIELD_TRIGGER: float = 12.0
## Какую долю здоровья базы снимает заряд, если его не обезвредить.
const BOMB_HARM: float = 0.12
const BOMB_TIME: float = 75.0
const MODEL: PackedScene = preload("res://assets/models/shared/mission_kit.glb")
const RING: Shader = preload("res://scenes/defense/mission_ring.gdshader")
const WALL: Shader = preload("res://scenes/defense/mission_wall.gdshader")
const ALARM: AudioStream = preload("res://assets/audio/alarm.wav")
const DONE_SOUND: AudioStream = preload("res://assets/audio/tower_upgrade.wav")

const COLOR := Color(0.35, 0.9, 1.0)
const DANGER := Color(1.0, 0.35, 0.2)
const GOOD := Color(0.4, 1.0, 0.55)
## Сколько секунд ждёт задание и сколько даётся после начала засады.
const WAIT_TIME: float = 100.0
## До дальних сооружений ещё надо добраться.
const FAR_WAIT_TIME: float = 170.0
const FIGHT_TIME: float = 90.0
const PICK_RADIUS: float = 1.8
## На каком расстоянии от базы груз считается доставленным.
const HOME_RADIUS: float = 10.0
## С грузом герой идёт медленнее.
const LOAD_FACTOR: float = 0.8
const ENEMY_GAP: float = 0.35

## Название из SITES и здание, если задание в здании.
var site: String
var building: Building
var kind: Kind
var state: State = State.WAIT
## Секунды до провала и готовность от 0 до 1.
var time_left: float = WAIT_TIME
var progress: float = 0.0
## Номер игрока, который несёт груз.
var carrier: int = 0
var reward: int = 0

var _waves: DefenseWaves
var _guards: Array[Robot] = []
## Сколько отрядов засады уже вышло и сколько врагов в них.
var _squads: int = 0
var _sent: int = 0
var _coming: int = 0
var _sync_time: float = 0.0
var _pick_wait: float = 0.0
var _model: Node3D
var _glow: StandardMaterial3D
var _ring: MeshInstance3D
var _wall: MeshInstance3D
var _shown_progress: float = 0.0
var _siren: AudioStreamPlayer3D
## Какое состояние уже показали на экране.
var _shown: State = State.WAIT
## Сколько секунд сервер молчит об этом задании.
var _silence: float = 0.0
## Сервер шлёт состояние четыре раза в секунду. Молчит дольше — задания у него уже нет.
const SILENCE_LIMIT: float = 6.0


static func launch(waves: DefenseWaves, id: int, site: String, point: Vector3, value: int) -> Mission:
	var mission := Mission.new()
	# По имени игроки понимают, о каком задании говорит сервер.
	mission.name = "Mission%d" % id
	mission.site = site
	mission.building = waves.get_parent().get_node_or_null("Buildings/" + site)
	mission.kind = SITES[site].kind
	mission.reward = value
	if mission.kind == Kind.DEFUSE:
		mission.time_left = BOMB_TIME
	elif SITES[site].has("place") or SITES[site].has("far"):
		mission.time_left = FAR_WAIT_TIME
	mission._waves = waves
	mission.position = point
	waves.add_child(mission)
	return mission


func _ready() -> void:
	add_to_group("missions")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if Network.mode == Network.Mode.SERVER:
		return
	_glow = StandardMaterial3D.new()
	_glow.albedo_color = Color.BLACK
	_glow.emission_enabled = true
	_glow.emission_energy_multiplier = 1.1
	if kind not in [Kind.CLEAR, Kind.HUNT]:
		if kind != Kind.HOLD:
			_add_model("Console" if kind in [Kind.LAUNCH, Kind.RELAY] else "Cargo")
		_add_ring()
	# Под открытым небом задание издалека не видно: над ним столб света.
	if kind in [Kind.HOLD, Kind.RELAY] or get_site().has("place"):
		_add_beam()
	_siren = AudioStreamPlayer3D.new()
	_siren.stream = ALARM
	_siren.bus = &"SFX"
	_siren.unit_size = 14.0
	_siren.max_distance = 70.0
	add_child(_siren)
	_paint(COLOR)
	get_tree().call_group("hud", "show_big", get_site().text)
	get_tree().call_group("battle_sound", "say", get_site().text)


func _exit_tree() -> void:
	if is_instance_valid(building):
		building.set_alarm(false)


func get_site() -> Dictionary:
	return SITES[site]


## Всё, что нужно вошедшему посреди задания: см. launch.
func describe() -> Array:
	return [name.trim_prefix("Mission").to_int(), site, global_position, reward]


func is_active() -> bool:
	return state < State.DONE


## Куда вести игрока: к пульту, к грузу или с грузом на базу.
func get_goal_point() -> Vector3:
	if state == State.CARRY and _is_mine():
		return _waves.core.global_position
	return global_position


## Что делать прямо сейчас, одной строкой.
func get_task() -> String:
	match state:
		State.WAIT:
			return get_site().text
		State.CARRY:
			return "Неси груз на базу" if _is_mine() else "Прикрой товарища с грузом"
		State.FIGHT:
			match kind:
				Kind.LAUNCH:
					return "Стой у пульта: %d%%" % roundi(progress * 100.0)
				Kind.CLEAR:
					return "Перебей засаду: %d%%" % roundi(progress * 100.0)
				Kind.CARGO:
					return "Забери груз"
				Kind.HUNT:
					return "Убей командира: %d%%" % roundi(progress * 100.0)
				Kind.DEFUSE:
					return "Стой у заряда: %d%%" % roundi(progress * 100.0)
				Kind.HOLD:
					return "Держи зону: %d%%" % roundi(progress * 100.0)
				Kind.RELAY:
					return "Стой у маяка %d из 3: %d%%" % [mini(int(progress * RELAYS) + 1, RELAYS), roundi(fmod(progress * RELAYS, 1.0) * 100.0)]
	return ""


## Во сколько раз медленнее идёт этот герой: груз тяжёлый.
static func get_load_factor(hero: Player) -> float:
	for mission: Mission in hero.get_tree().get_nodes_in_group("missions"):
		if mission.state == State.CARRY and mission.carrier == hero.peer_id:
			return LOAD_FACTOR
	return 1.0


func _is_mine() -> bool:
	var hero: Player = Player.find_local(get_tree())
	return hero != null and hero.peer_id == carrier


func _find_carrier() -> Player:
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.peer_id == carrier and hero.health.is_alive():
			return hero
	return null


func _physics_process(delta: float) -> void:
	if not is_active():
		return
	time_left = maxf(time_left - delta, 0.0)
	if Network.is_host():
		_decide(delta)
	else:
		_silence += delta
		if _silence > SILENCE_LIMIT:
			queue_free()
			return
	if state == State.CARRY:
		var hero: Player = _find_carrier()
		if hero:
			var back: Vector3 = hero.get_node("Visual").global_basis.z * 0.45
			global_position = hero.global_position + Vector3.UP * 0.75 + back
			rotation.y = atan2(back.x, back.z)
	if _ring:
		_ring.visible = state != State.CARRY
		_ring.scale = Vector3.ONE * WORK_RADII.get(kind, PICK_RADIUS)
		(_ring.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("progress", progress)
	if _wall:
		_wall.visible = state != State.CARRY
		_shown_progress = move_toward(_shown_progress, progress, delta * 0.8)
		_wall.scale.y = 0.35 + 2.4 * _shown_progress
		_wall.position.y = 0.05 + _wall.scale.y * 0.5
		(_wall.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("progress", _shown_progress)


# --- Решает сервер ---

func _decide(delta: float) -> void:
	if _waves.outcome != WaveManager.Outcome.NONE:
		_end(State.FAILED)
		return
	_pick_wait = maxf(_pick_wait - delta, 0.0)
	match state:
		State.WAIT:
			if kind == Kind.HUNT or _get_heroes_inside().size() > 0:
				# Заряд тикает с самого начала: время не продлеваем.
				if kind != Kind.DEFUSE:
					time_left = FIGHT_TIME * (1.6 if kind == Kind.HUNT else 1.0)
				_set_state(State.FIGHT)
				_send_squad()
		State.FIGHT:
			match kind:
				Kind.LAUNCH, Kind.DEFUSE, Kind.HOLD, Kind.RELAY:
					_run_console(delta)
				Kind.CLEAR:
					_count_guards()
				Kind.HUNT:
					_count_guards()
					# Метка идёт за командиром.
					if _guards.size() > 0 and _is_alive(_guards[0]):
						global_position = _guards[0].global_position
						progress = 1.0 - float(_guards[0].health.current) / _guards[0].health.maximum
				Kind.CARGO:
					_wait_for_pick()
		State.CARRY:
			_watch_carrier()
	if not is_active():
		return
	# Груз в руках не пропадает: его уже спасли, осталось донести.
	if time_left <= 0.0 and state != State.CARRY:
		_end(State.FAILED)
		return
	_sync_time -= delta
	if _sync_time <= 0.0:
		_sync_time = 0.25
		_send_state()


func _get_heroes_inside() -> Array[Player]:
	var result: Array[Player] = []
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if not hero.health.is_alive():
			continue
		if building.has_inside(hero.global_position) if building else hero.global_position.distance_to(global_position) < FIELD_TRIGGER:
			result.append(hero)
	return result


func _find_near(radius: float) -> Player:
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.health.is_alive() and hero.global_position.distance_to(global_position) < radius:
			return hero
	return null


func _run_console(delta: float) -> void:
	if _find_near(WORK_RADII[kind]):
		var before: int = int(progress * RELAYS)
		progress = minf(progress + delta / WORK_TIMES[kind], 1.0)
		# Маяк включён: следующий загорается в другом месте, и туда уже идёт отряд.
		if kind == Kind.RELAY and progress < 1.0 and int(progress * RELAYS) > before:
			var place: Vector3 = _waves.find_field_place(FIELD_RANGES[kind])
			if place.is_finite():
				global_position = place
			time_left = maxf(time_left, 50.0)
			_send_state()
			_hop.rpc(place if place.is_finite() else global_position)
	elif kind == Kind.HOLD:
		# Зону бросили: она понемногу уходит обратно.
		progress = maxf(progress - delta / WORK_TIMES[kind] * 0.5, 0.0)
	# У заряда отряд один: он выходит у самой базы.
	var squads: int = 3 if kind in [Kind.HOLD, Kind.RELAY] else 1 if kind == Kind.DEFUSE else 2
	if progress >= float(_squads) / squads and _squads < squads:
		_send_squad()
	if progress >= 1.0:
		_end(State.DONE)


func _count_guards() -> void:
	var alive: int = _guards.filter(_is_alive).size() + _coming
	# Второй отряд выходит, когда от первого почти никого не осталось.
	if kind == Kind.HUNT:
		if not (_guards.size() > 0 and _is_alive(_guards[0])) and _coming == 0:
			_end(State.DONE)
		return
	if _squads < 2 and alive <= 1:
		_send_squad()
		return
	progress = clampf(float(_sent - alive) / maxi(_sent, 1) * (0.5 if _squads < 2 else 1.0), 0.0, 1.0)
	if alive == 0:
		_end(State.DONE)


func _wait_for_pick() -> void:
	var hero: Player = _find_near(PICK_RADIUS)
	if hero == null or _pick_wait > 0.0:
		return
	carrier = hero.peer_id
	_set_state(State.CARRY)
	if _squads < 2:
		_send_squad()


func _watch_carrier() -> void:
	var hero: Player = _find_carrier()
	if hero == null:
		# Погиб или вышел: груз остаётся на земле там, где упал.
		carrier = 0
		_pick_wait = 1.0
		time_left = maxf(time_left, 45.0)
		var map: RID = get_world_3d().navigation_map
		global_position = NavigationServer3D.map_get_closest_point(map, global_position + Vector3.DOWN * 0.7)
		_set_state(State.FIGHT)
		return
	progress = 0.0
	if hero.global_position.distance_to(_waves.core.global_position) < HOME_RADIUS:
		_end(State.DONE)


func _is_alive(robot: Variant) -> bool:
	return is_instance_valid(robot) and robot.health.is_alive()


## Враги выходят по одному, каждый со вспышкой, и не вплотную к герою.
func _send_squad() -> void:
	_squads += 1
	var kinds: Array[String] = _waves.pick_ambush(_squads)
	if kind == Kind.HUNT:
		# Первым выходит сам командир, за ним охрана.
		kinds.push_front(_waves.pick_leader())
	_sent += kinds.size()
	_coming += kinds.size()
	var tween: Tween = create_tween()
	for each: String in kinds:
		tween.tween_interval(ENEMY_GAP)
		tween.tween_callback(_send_guard.bind(each))


func _send_guard(each: String) -> void:
	_coming -= 1
	if not is_active():
		return
	var point: Vector3 = _pick_guard_point()
	var robot: Robot = _waves.send_ambusher(each, point)
	if kind == Kind.HUNT:
		if _guards.is_empty():
			robot.make_elite(Robot.Elite.ARMORED)
			robot.health.restore()
		# Командир с охраной не ждёт героев, а идёт ломать базу.
		robot.goal = _waves.core
	_guards.append(robot)
	_flash.rpc(point)


func _pick_guard_point() -> Vector3:
	var best: Vector3 = global_position
	var best_gap: float = -1.0
	for i in 12:
		var point: Vector3 = find_floor(building, 9.0) if building else _find_ground()
		var gap: float = INF
		for hero: Player in get_tree().get_nodes_in_group("player"):
			gap = minf(gap, hero.global_position.distance_to(point))
		if point.is_finite() and gap > best_gap:
			best = point
			best_gap = gap
		if best_gap > 7.0:
			break
	return best


## Место рядом с заданием под открытым небом.
func _find_ground() -> Vector3:
	var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(9.0, 16.0)
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, global_position + way)


## Случайное место на полу здания, куда можно дойти с улицы. INF — не нашли.
static func find_floor(house: Building, highest: float = 0.6) -> Vector3:
	var map: RID = house.get_world_3d().navigation_map
	var door: Vector3 = house.to_global(Vector3(0.0, 0.2, house.size.z * 0.5 + 6.0))
	for i in 24:
		var own := Vector3(randf_range(-0.42, 0.42) * house.size.x, randf_range(0.0, highest), randf_range(-0.42, 0.42) * house.size.z)
		var point: Vector3 = NavigationServer3D.map_get_closest_point(map, house.to_global(own))
		if not house.has_inside(point, -1.3) or point.y > highest:
			continue
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, door, point, true)
		if path.size() > 0 and path[-1].distance_to(point) < 0.6:
			return point
	return Vector3.INF


func _set_state(value: State) -> void:
	state = value
	_send_state()


func _send_state() -> void:
	if Network.is_online():
		_sync.rpc(state, time_left, progress, carrier, global_position)
	_show_state()


func _end(result: State) -> void:
	if not is_active():
		return
	# Кто из засады уцелел, идёт к базе вместе с остальными.
	for robot: Variant in _guards:
		if _is_alive(robot):
			robot.goal = _waves.core
	if result == State.DONE:
		_waves.take_mission(get_site().bonus, reward)
	elif kind == Kind.DEFUSE and _waves.outcome == WaveManager.Outcome.NONE:
		# Не успели: заряд бьёт по базе и по всем, кто рядом.
		_waves.core.take_robot_damage(ceili(_waves.core.health.maximum * BOMB_HARM))
		Team.hurt_by_mob(get_tree(), global_position, 9.0, Team.RED, 6, "Заряд")
		_boom.rpc(global_position)
	_finish.rpc(result)


# --- Показываем у всех ---

@rpc("authority", "call_remote", "reliable")
func _sync(new_state: State, new_time: float, new_progress: float, new_carrier: int, point: Vector3) -> void:
	if not is_active():
		return
	_silence = 0.0
	state = new_state
	time_left = new_time
	progress = new_progress
	carrier = new_carrier
	if state != State.CARRY:
		global_position = point
	_show_state()


func _show_state() -> void:
	if state == _shown:
		return
	var was: State = _shown
	_shown = state
	if Network.mode == Network.Mode.SERVER:
		return
	if was == State.WAIT:
		if building:
			building.set_alarm(true)
		_siren.play()
		_paint(DANGER)
		if kind != Kind.HUNT:
			get_tree().call_group("hud", "show_big", "ЗАСАДА!")
			get_tree().call_group("battle_sound", "say", "Засада!", true)
	elif state == State.CARRY:
		_paint(COLOR)
		get_tree().call_group("hud", "show_news", "Груз взят: неси на базу", COLOR)
	elif state == State.FIGHT:
		_paint(DANGER)
		get_tree().call_group("hud", "show_news", "Груз потерян: подбери его", DANGER)


## Маяк включён: вспышка на старом месте, надпись и голос про следующий.
@rpc("authority", "call_local", "reliable")
func _hop(point: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	if _siren:
		var sound := AudioStreamPlayer.new()
		sound.stream = DONE_SOUND
		sound.bus = &"SFX"
		sound.volume_db = -6.0
		add_child(sound)
		sound.play()
		sound.finished.connect(sound.queue_free)
	get_tree().call_group("hud", "show_big", "Маяк включён. Следующий отмечен на карте")
	if not Network.is_host():
		global_position = point


@rpc("authority", "call_local", "reliable")
func _boom(point: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	Blast.burst(get_parent(), point + Vector3.UP, 3.2)
	CameraShake.add(get_viewport().get_camera_3d(), point, 1.6)
	GroundMarks.add_crater(get_parent(), point, 5.0)
	if _model:
		_model.hide()


@rpc("authority", "call_local", "unreliable")
func _flash(point: Vector3) -> void:
	if Network.mode != Network.Mode.SERVER:
		Blast.burst(get_parent(), point + Vector3.UP * 0.8, 0.7, Blast.Look.PLASMA)


@rpc("authority", "call_local", "reliable")
func _finish(result: State) -> void:
	state = result
	if building:
		building.set_alarm(false)
	if _ring:
		_ring.hide()
	if _wall:
		_wall.hide()
	if Network.mode != Network.Mode.SERVER and _waves.outcome == WaveManager.Outcome.NONE:
		if result == State.DONE:
			_siren.stream = DONE_SOUND
			_siren.play()
			_paint(GOOD)
			var value: int = reward * (2 if get_site().bonus == "credits" else 1)
			get_tree().call_group("hud", "show_big", "ЗАДАНИЕ ВЫПОЛНЕНО")
			get_tree().call_group("hud", "show_news", "+%d кредитов, %s" % [value, get_site().gift], GOOD)
			get_tree().call_group("progress", "finish_mission")
			get_tree().call_group("battle_sound", "say", "Задание выполнено", true)
			# У сооружения своя радость: ракета уходит в небо, реактор разгорается.
			var mark: Node = _waves.get_node_or_null("../Field/" + String(get_site().get("place", "-")))
			if mark and mark.has_method("celebrate"):
				mark.celebrate()
		else:
			_paint(DANGER)
			get_tree().call_group("hud", "show_news", "Задание провалено", DANGER)
	await get_tree().create_timer(3.0, false).timeout
	queue_free()


func _add_model(id: String) -> void:
	_model = MODEL.instantiate()
	add_child(_model)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.name.begins_with(id):
			mesh.queue_free()
			continue
		for i in mesh.mesh.get_surface_count():
			var look: String = mesh.mesh.surface_get_material(i).resource_name
			mesh.set_surface_override_material(i, _glow if look == "glow" else MapDressing.make_worn(look, 0, Color.BLACK, 0.0))
	if id == "Console":
		_add_body()
	# Пульт стоит лицом ко входу.
	if kind == Kind.LAUNCH and building:
		rotation.y = building.global_rotation.y


## Пульт твёрдый для героя: короб по размеру модели. Врагам и пулям он не мешает.
func _add_body() -> void:
	var box := AABB()
	var is_first: bool = true
	for mesh: MeshInstance3D in _model.find_children("Console*", "MeshInstance3D", true, false):
		var own: AABB = _model.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = own if is_first else box.merge(own)
		is_first = false
	if is_first:
		return
	var body := StaticBody3D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = box.size
	shape.shape = form
	shape.position = box.get_center()
	body.add_child(shape)
	_model.add_child(body)


## Столб света над зоной: её видно издалека.
func _add_beam() -> void:
	var beam := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.9
	tube.height = 60.0
	tube.radial_segments = 12
	tube.cap_top = false
	tube.cap_bottom = false
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.albedo_color = Color(COLOR, 0.09)
	look.set_meta(Toaster.KEEP, true)
	tube.material = look
	beam.mesh = tube
	beam.position.y = 30.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)


func _add_ring() -> void:
	_ring = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	var look := ShaderMaterial.new()
	look.shader = RING
	plane.material = look
	_ring.mesh = plane
	_ring.position.y = 0.08
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	if not WORK_RADII.has(kind):
		return
	# Световая стенка по краю: растёт, пока идёт работа.
	_wall = MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = WORK_RADII[kind]
	tube.bottom_radius = WORK_RADII[kind]
	tube.height = 1.0
	tube.radial_segments = 48
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	var glow := ShaderMaterial.new()
	glow.shader = WALL
	tube.material = glow
	_wall.mesh = tube
	# Низ стенки остаётся на земле, когда она растёт.
	_wall.position.y = 0.05
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)


func _paint(color: Color) -> void:
	_glow.emission = color
	if _ring:
		(_ring.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("color", color)
	if _wall:
		(_wall.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("color", color)
