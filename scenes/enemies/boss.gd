class_name Boss
extends Monster
## Титан — главный враг боя. Падает с неба и дерётся в три фазы:
## 1 — его прикрывает щит, пока целы два генератора на плечах;
## 2 — бьёт ногой, и по земле идёт волна: её надо перепрыгнуть;
## 3 — ярость: водит по полю лазером, от которого спасают укрытия.
## Генераторы и обе пушки можно отстрелить.

## Детали: два генератора щита и две пушки. Место — относительно модели.
## Прочность детали: доля от здоровья титана.
const PART_SHARE: float = 0.09
## Какая часть урона проходит, пока цел хотя бы один генератор.
const SHIELD_FACTOR: float = 0.6
## На какой доле здоровья начинаются вторая и третья фазы.
const PHASES: Array[float] = [0.66, 0.33]
const FLAG_INTRO: int = 1 << 8
## Появление идёт из ворот: игрокам по сети не надо гадать по расстоянию.
const FLAG_GATE: int = 1 << 11
const INTRO_TIME: float = 4.6
## Ворота ближе этого — босс выходит из них: сколько ворота копят силу и сколько он идёт.
## Сколько секунд игрок ждёт от сервера признак появления.
const INTRO_NEWS: float = 1.0
const POD_SHADER: Shader = preload("res://scenes/enemies/carrier_metal.gdshader")
const GATE_RANGE: float = 14.0
const GATE_WAIT: float = 1.5
const GATE_WALK: float = 2.4
const FALL_TIME: float = 1.0
const FALL_DELAY: float = 1.3
## Ошеломлён, когда отстрелили деталь или сменилась фаза.
const STUN_TIME: float = 2.2
const WAVE_INTERVAL: float = 7.0
const WAVE_RANGE: float = 26.0
const LASER_INTERVAL: float = 9.0
const LASER_RANGE: float = 42.0
const ROAR: AudioStream = preload("res://assets/audio/boss_roar.wav")
const GATE_SOUND: AudioStream = preload("res://assets/audio/boss_gate.wav")
const LAND_SOUND: AudioStream = preload("res://assets/audio/boss_land.wav")
const PHASE_SOUND: AudioStream = preload("res://assets/audio/boss_phase.wav")
const DEATH_SOUND: AudioStream = preload("res://assets/audio/boss_death.wav")
## Перегрузка реактора: на последних процентах здоровья босс идёт вразнос
## и через MELT_TIME секунд взрывается сам. Числа предложил агент.
const MELT_SHARE: float = 0.14
const MELT_TIME: float = 22.0
const MELT_RADIUS: float = 20.0
const MELT_DAMAGE: int = 25
const MELT_CORE_DAMAGE: int = 6
## Таран: разбег по прямой и удар волной в конце.
const DASH_INTERVAL: float = 13.0
const DASH_WARNING: float = 1.0
const DASH_TIME: float = 1.5
const DASH_SPEED: float = 21.0
const DASH_HIT: float = 8.0
## Гибель: сколько босс шатается под взрывами и сколько падает.
## Где искать место перед воротами: вперёд и вбок, в метрах для обычного роста.
const EXITS: Array[Vector2] = [Vector2(6, 5), Vector2(6, -5), Vector2(9, 0), Vector2(4, 0), Vector2(6, 9), Vector2(6, -9), Vector2(3, 3),
	Vector2(3, -3), Vector2(12, 0), Vector2(9, 6), Vector2(9, -6), Vector2(2, 0), Vector2(12, 7), Vector2(12, -7), Vector2(16, 0), Vector2(20, 0)]
const DEATH_SHAKE: float = 1.9
const DEATH_FALL: float = 1.15
const SHIELD_COLOR := Color(0.3, 0.75, 1.0)
const GUN_COLOR := Color(1.0, 0.5, 0.12)

## Детали: первые две держат щит, остальные две — пушки. Место — относительно модели.
## У других боссов всё это своё, см. Arachna и Dreadnought.
var parts: Array[Vector3] = [Vector3(-2.25, 6.9, 0.2), Vector3(2.25, 6.9, 0.2), Vector3(-2.35, 4.1, -1.6), Vector3(2.35, 4.1, -1.6)]
## Как эти детали называются в модели.
var part_names: Array[String] = ["GenL", "GenR", "GunL", "GunR"]
var part_radius: float = 0.75
var boss_name: String = "ТИТАН"
## Как называется то, что держит щит: для подписи и для крика «разбит».
var shield_word: String = "генераторы"
var shield_shout: String = "ГЕНЕРАТОР РАЗБИТ"
var intro_hint: String = "Сначала отстрели два синих генератора на плечах"
var phase_shouts: Array[String] = ["ФАЗА 2: ПРЫГАЙ ЧЕРЕЗ ВОЛНУ!", "ФАЗА 3: ПРЯЧЬСЯ ОТ ЛАЗЕРА!"]

## Идёт появление: титан ещё не дерётся, и ранить его нельзя.
var _intro_time: float = INTRO_TIME
var _news_time: float = 0.0
var _is_from_gate: bool = false
## Как босс приходит на поле: падает с орбиты, роется из-под земли или спускается из туч.
enum Arrival { DROP, BURROW, DESCEND }
var arrival: Arrival = Arrival.DROP
## Во сколько раз больше обычного. Гиганты выходят на поздних волнах.
## Великан ломает вещи карты под собой: круг и сила за один шаг (0,4 с).
const CRUSH_RADIUS: float = 3.2
const CRUSH_POWER: float = 22.0
@export var giant: float = 1.0
## Имя гиганта на экране. Пусто — прежнее имя босса.
@export var giant_name: String = ""
var _base_scale := Vector3.ONE
var _has_shown_intro: bool = false
var _phase: int = 1
var _wave_wait: float = 3.0
var _laser_wait: float = 3.0
var _crush_wait: float = 0.0
var _damage_rest: float = 0.0
var _part_nodes: Array[Node3D] = []
var _is_left_step: bool = false
## Кого босс зовёт на помощь при смене фазы.
var escorts: Array[String] = ["heavy", "heavy", "shielder"]
var can_dash: bool = true
## Сигнал волнам: выпустить охрану рядом с боссом.
signal called_escort(kinds: Array[String], point: Vector3)
var _is_melting: bool = false
var _melt_left: float = 0.0
var _melt_light: OmniLight3D
var _dash_wait: float = 6.0
var _dash_left: float = 0.0
var _dash_delay: float = 0.0
var _dash_way: Vector3


func _ready() -> void:
	for i in parts.size():
		_add_part(i)
	super()
	health.changed.connect(_check_phase.unbind(2))
	if giant != 1.0:
		_grow()


## Гигант — тот же босс, но в разы больше: вид, зоны попаданий и дуло растут вместе.
## Ходовое тело остаётся прежним, иначе он застрянет в проходах.
func _grow() -> void:
	# Точка головы и границы зон заданы в месте модели: они растут вместе с ней сами.
	_visual.scale *= giant
	head_radius *= giant
	aim_height *= giant
	blast_size *= sqrt(giant)
	if is_flying:
		hover_height *= 1.0 + (giant - 1.0) * 0.5
	if giant_name != "":
		boss_name = giant_name


## Энергощит есть у каждого босса: включается сам, режет урон вдвое (как щит оракула)
## и бьёт током тех, кто подошёл вплотную. Цифры предложил агент.
const ENERGY_TIME: float = 6.0
const ENERGY_PAUSE: float = 13.0
const SHOCK_REACH: float = 2.5
const SHOCK_INTERVAL: float = 1.0
const SHOCK_DAMAGE: int = 1
## С какого расстояния герой видит предупреждение о щите.
const SHOUT_RANGE: float = 45.0
const ENERGY_SHADER: Shader = preload("res://scenes/enemies/electric_shield.gdshader")

## Цвет разрядов щита.
@export var energy_color := Color(0.35, 0.75, 1.0)

var _energy_wait: float = 7.0
## Охота на башни: во второй фазе босс бросает всё и идёт ломать ближайшие башни.
const HUNT_TIME: float = 24.0
const HUNT_RANGE: float = 75.0
var _hunt_time: float = 0.0
var _shock_wait: float = 0.0
var _energy_ball: MeshInstance3D
var _energy_look: ShaderMaterial
var _energy_lamp: OmniLight3D
var _energy_power: float = 0.0
var _energy_reach: float = 5.0
## Дула ракетниц на спине, в месте узла Visual.
var _pods: Array[Node3D] = []


func _physics_process(delta: float) -> void:
	if Network.is_host():
		_intro_time -= delta
	elif _motion.net_flags & FLAG_INTRO == 0:
		_intro_time = 0.0
	if not _has_shown_intro and state != State.DEAD:
		var is_called: bool = Network.is_host() or _motion.net_flags & FLAG_INTRO != 0
		# Признак появления приходит с сервера не в первый миг: раньше вошедшие по сети
		# решали сразу, что его нет, и босс просто возникал.
		_has_shown_intro = is_called or _news_time > INTRO_NEWS
		_news_time += delta
		if is_called and health.current == health.maximum:
			_intro_time = INTRO_TIME
			_show_intro()
	# Отсчёт до взрыва не останавливают ни оглушение, ни прыжок, ни заморозка.
	if Network.is_host() and _is_melting and health.is_alive():
		_melt_left -= delta
		if _melt_left <= 0.0:
			_blow_reactor.rpc()
			health.take_damage(health.current)
	if Network.is_host() and is_ready_to_fight():
		# Оглушили посреди тарана: он сорван, а не продолжится потом в старую сторону.
		if (_dash_left > 0.0 or _dash_delay > 0.0) and (_stagger_time > 0.5 or _knock_time > 0.0):
			_dash_left = 0.0
			_dash_delay = 0.0
		_hunt_time -= delta
		_wave_wait -= delta
		_laser_wait -= delta
		_crush_wait -= delta
		if _crush_wait <= 0.0:
			# Титан не обходит укрытия, а давит их.
			_crush_wait = 0.4
			_crush()
	super(delta)


func _crush() -> void:
	Cover.hurt_all(get_tree(), global_position, 2.2, 1000)
	# Ящики, контейнеры и стены под ногами тоже не выдерживают. Летающий босс ничего не давит.
	if not is_flying:
		get_tree().call_group("map_ruin", "hurt_at", global_position + Vector3.UP, CRUSH_RADIUS * sqrt(giant), CRUSH_POWER)


func is_ready_to_fight() -> bool:
	return _intro_time <= 0.0 and state != State.DEAD


func get_phase() -> int:
	return _phase


## Подпись над полоской здоровья.
func get_status() -> String:
	if _is_melting:
		return "%s — реактор перегружен, взрыв через %d с" % [boss_name, ceili(maxf(_melt_left, 0.0))]
	var generators: int = 2 - (broken & 1) - (broken >> 1 & 1)
	if generators > 0:
		return "%s — фаза %d. Щит держат %s: %d" % [boss_name, _phase, shield_word, generators]
	return "%s — фаза %d. Щита нет, бей!" % [boss_name, _phase]


func get_armor() -> float:
	return SHIELD_FACTOR if broken & 3 != 3 else 1.0


func take_damage(amount: int) -> void:
	if Network.is_host():
		if _intro_time > 0.0:
			return
		_damage_rest += amount * get_armor()
		amount = floori(_damage_rest + 0.001)
		_damage_rest = maxf(_damage_rest - amount, 0.0)
	super(amount)


func _get_flags(is_warning: bool) -> int:
	return super(is_warning) | (FLAG_INTRO if _intro_time > 0.0 else 0) | (FLAG_GATE if _is_from_gate else 0)


func _think(delta: float) -> void:
	if _intro_time > 0.0:
		_move(Vector3.ZERO, delta)
		return
	_energy_wait -= delta
	if _energy_wait <= 0.0:
		_energy_wait = ENERGY_TIME + ENERGY_PAUSE / Difficulty.get_value("rate")
		ward(ENERGY_TIME)
	if _dash_delay > 0.0 or _dash_left > 0.0:
		_dash(delta)
		return
	_use_powers(delta)
	super(delta)


## Сначала стоит и ревёт, потом несётся по прямой и бьёт волной.
func _dash(delta: float) -> void:
	if _dash_delay > 0.0:
		_dash_delay -= delta
		_move(Vector3.ZERO, delta)
		_turn_to(_dash_way, delta * 3.0)
		return
	_dash_left -= delta
	velocity.x = _dash_way.x * DASH_SPEED
	velocity.z = _dash_way.z * DASH_SPEED
	_turn_to(_dash_way, delta * 3.0)
	if _dash_left <= 0.0:
		_dash_left = 0.0
		_stagger_time = 0.8
		_slam.rpc(global_position, _get_power(4))


## Удар в конце тарана: волна поменьше обычной, как и круг предупреждения.
@rpc("authority", "call_local", "reliable")
func _slam(point: Vector3, power: int) -> void:
	_play_once("Hit")
	_shout(LAND_SOUND)
	ShockWave.start(get_parent(), point, DASH_HIT * 1.6, power, team, get_title())
	BossArrival.kick_dust(get_parent(), point, 5.0, 7, 1.2)
	CameraShake.add(get_viewport().get_camera_3d(), point, 1.1)


@rpc("authority", "call_local", "reliable")
func _warn_dash(to: Vector3) -> void:
	_roar()
	DangerZone.show_at(get_parent(), to, DASH_HIT, DASH_WARNING + DASH_TIME)
	var hero: Player = Player.find_local(get_tree())
	if hero and hero.global_position.distance_to(to) < 30.0:
		_announce("%s ИДЁТ НА ТАРАН — В СТОРОНУ!" % boss_name)


## Реактор рванул: всё вокруг получает удар.
@rpc("authority", "call_local", "reliable")
func _blow_reactor() -> void:
	var reach: float = MELT_RADIUS * sqrt(giant)
	if Network.mode != Network.Mode.SERVER:
		var parent: Node = get_parent()
		var point: Vector3 = get_aim_point()
		Blast.burst(parent, point, 9.0 * sqrt(giant))
		Blast.burst(parent, point + Vector3.UP * 4.0, 6.0 * sqrt(giant), Blast.Look.PLASMA)
		BossArrival.send_ring(parent, global_position + Vector3.UP * 0.4, reach * 1.6, Color(1.0, 0.35, 0.1), 1.0)
		BossArrival.flash(parent, point, Color(1.0, 0.6, 0.3), 140.0, 1.4)
		BossArrival.shove_hero(get_tree(), global_position, reach * 1.3, 26.0)
		CameraShake.add(get_viewport().get_camera_3d(), point, 2.4)
		_announce("РЕАКТОР ВЗОРВАЛСЯ")
	if Network.is_host():
		# Базе достаётся немного: иначе дюжина боссов последней волны сносила бы её взрывами.
		Team.hurt_by_mob(get_tree(), global_position, reach, team, _get_power(MELT_DAMAGE), get_title(), MELT_CORE_DAMAGE)
		get_tree().call_group("map_ruin", "hurt_at", global_position, reach * 0.7, 400.0)


## Особые удары по фазам. У каждого босса свои.
func _use_powers(_delta: float) -> void:
	_dash_wait -= _delta
	if can_dash and _phase >= 2 and _dash_wait <= 0.0:
		_dash_wait = 2.0
		var prey: Player = _find_victim(55.0)
		var way: Vector3 = (prey.global_position - global_position) * Vector3(1, 0, 1) if prey else Vector3.ZERO
		if way.length() > 14.0:
			_dash_wait = DASH_INTERVAL / Difficulty.get_value("rate")
			_dash_way = way.normalized()
			_dash_delay = DASH_WARNING
			_dash_left = minf(DASH_TIME, (way.length() + 4.0) / DASH_SPEED)
			_warn_dash.rpc(global_position + _dash_way * DASH_SPEED * _dash_left)
			return
	if _phase >= 2 and _wave_wait <= 0.0:
		_wave_wait = WAVE_INTERVAL / Difficulty.get_value("rate")
		if _find_victim(WAVE_RANGE):
			_stagger_time = 0.6
			_launch_wave.rpc(global_position, _get_power(3))
	if _phase >= 3 and _laser_wait <= 0.0:
		var victim: Player = _find_victim(LASER_RANGE)
		_laser_wait = LASER_INTERVAL / Difficulty.get_value("rate") if victim else 1.0
		if victim:
			_stagger_time = BossLaser.WARNING + BossLaser.SWEEP
			_launch_laser.rpc(victim.global_position, [-1.0, 1.0].pick_random(), _get_power(2))


func _get_power(value: int) -> int:
	return maxi(roundi(value * Difficulty.get_value("damage")), 1)


func _find_victim(distance: float) -> Player:
	var best: Player = null
	for hero: Player in get_tree().get_nodes_in_group("player"):
		var away: float = hero.global_position.distance_to(global_position)
		if hero.team != team and hero.health.is_alive() and not hero.is_hidden and away < distance:
			best = hero
			distance = away
	return best


@rpc("authority", "call_local", "reliable")
func _launch_wave(point: Vector3, power: int) -> void:
	_play_once("Hit")
	ShockWave.start(get_parent(), point, WAVE_RANGE, power, team, get_title())


@rpc("authority", "call_local", "reliable")
func _launch_laser(point: Vector3, side: float, power: int) -> void:
	var laser := BossLaser.new()
	_muzzle.add_child(laser)
	laser.start(self, point, side, power)
	_charge_sound.play()


# --- Детали ---

func get_part(point: Vector3) -> int:
	# Детали стоят на корпусе и кренятся вместе с ним.
	var tilt: Transform3D = _model.transform * _model_rest.affine_inverse()
	for i in parts.size():
		if not broken >> i & 1 and point.distance_to(_visual.global_transform * tilt * parts[i]) < part_radius * giant + 0.25:
			return Part.BOSS_PARTS + i
	return super(point)


func get_zone(from: Vector3, direction: Vector3, point: Vector3) -> Blaster.Zone:
	return Blaster.Zone.BODY if get_part(point) >= Part.BOSS_PARTS else super(from, direction, point)


func _hurt_part(part: int, amount: int) -> void:
	var index: int = part - Part.BOSS_PARTS
	if index < 0 or index >= parts.size() or broken >> index & 1 or _intro_time > 0.0:
		return
	_parts_damage[part] = _parts_damage.get(part, 0.0) + amount
	if _parts_damage[part] >= health.maximum * PART_SHARE:
		_show_broken(broken | 1 << index)
		_stun()


func _stun() -> void:
	_stagger_time = STUN_TIME
	_attack_timer = maxf(_attack_timer, STUN_TIME)


func _show_broken(bits: int) -> void:
	var fresh: int = bits & ~broken
	broken = bits
	bolts = 4 - 2 * (broken >> 2 & 1) - 2 * (broken >> 3 & 1)
	for i in parts.size():
		if fresh >> i & 1 == 0:
			continue
		_part_nodes[i].hide()
		$Visual/Hitbox.get_node("Part%d" % i).set_deferred("disabled", true)
		var point: Vector3 = _visual.global_transform * parts[i]
		Blast.burst(get_parent(), point, 0.9)
		Debris.throw_plates(get_parent(), point, 6, 2.0, Color(0.5, 0.5, 0.55), Vector3.UP * 3.0)
		_play_once("Hit")
		if broken & 3 == 3 and i < 2:
			_announce("ЩИТ БОССА СБИТ!")
		else:
			_announce(shield_shout if i < 2 else "ПУШКА СБИТА")


## Хитбокс детали. Сама она — часть модели, отстрелили — исчезает.
func _add_part(index: int) -> void:
	var shape := CollisionShape3D.new()
	shape.name = "Part%d" % index
	var ball := SphereShape3D.new()
	ball.radius = part_radius
	shape.shape = ball
	shape.position = parts[index]
	$Visual/Hitbox.add_child(shape)
	var node: MeshInstance3D = $Visual/Model.find_child(part_names[index], true, false)
	_part_nodes.append(node)
	if index < 2 and Network.mode != Network.Mode.SERVER:
		# Генераторы щита светятся голубым: их видно издалека.
		var last: int = node.mesh.get_surface_count() - 1
		var light: BaseMaterial3D = node.mesh.surface_get_material(last).duplicate()
		light.albedo_color = SHIELD_COLOR * 0.4
		light.emission = SHIELD_COLOR
		node.set_surface_override_material(last, light)


## Шаг слышен и виден тогда, когда ступня касается земли в анимации.
func _stomp(_delta: float) -> void:
	if _player.current_animation != walk_clip:
		return
	var is_left: bool = _player.current_animation_position < _player.current_animation_length * 0.5
	if is_left == _is_left_step:
		return
	_is_left_step = is_left
	GroundMarks.add_step(self, global_position + _visual.global_basis.x.normalized() * (-1.0 if is_left else 1.0) + -_visual.global_basis.z.normalized(), _visual.global_rotation.y, 5.0)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.5)


# --- Появление, фазы и гибель ---

## Появление. У каждого босса своё: см. `arrival`.
func _show_intro() -> void:
	_base_scale = _visual.scale
	# Рядом ворота: босс выходит из них. Падение с орбиты и прочее — только там, где ворот нет.
	var gate: EnemyPortal = _find_gate()
	if gate:
		_is_from_gate = true
		_show_gate(gate)
		return
	match arrival:
		Arrival.BURROW:
			_show_burrow()
		Arrival.DESCEND:
			_show_descent()
		_:
			_show_drop()


func _find_gate() -> EnemyPortal:
	var best: EnemyPortal = null
	if not Network.is_host() and _motion.net_flags & FLAG_GATE == 0:
		return null
	# Тело по сети уже стоит перед воротами, а не в них.
	var reach: float = GATE_RANGE if Network.is_host() else GATE_RANGE + 21.0 * maxf(giant, 1.0)
	# У вошедшего по сети тело ещё не на месте: берём точку, которую прислал сервер.
	var here: Vector3 = global_position if Network.is_host() else _motion.net_position
	for portal: Node in get_tree().get_nodes_in_group("enemy_portals"):
		if portal is EnemyPortal and portal.global_position.distance_to(here) < reach \
				and (best == null or portal.global_position.distance_to(here) < best.global_position.distance_to(here)):
			best = portal
	return best


## Босс выходит из ворот: ворота раздуваются и бьют молниями, тело вытягивается из их плоскости
## и шагает на место. Позади плоскости оно сплюснуто, поэтому за воротами его не видно.
func _show_gate(gate: EnemyPortal) -> void:
	_shout(GATE_SOUND, 2.0)
	var body: AABB = _measure_body()
	var tall: float = maxf(body.size.y * _base_scale.y, 4.0)
	var center: Vector3 = goal.global_position if goal else Vector3.ZERO
	var out: Vector3 = ((center - gate.global_position) * Vector3(1, 0, 1)).normalized()
	if out == Vector3.ZERO:
		out = Vector3.BACK
	# Босс встаёт перед воротами на глубину своего корпуса.
	var from: Vector3 = gate.global_position * Vector3(1, 0, 1) + Vector3.UP * global_position.y
	# Число без замера модели: у сервера моделей нет.
	var to: Vector3 = from + out * (6.0 * maxf(giant, 1.0))
	# Следом из тех же ворот выходит ещё один: он встаёт сбоку от первого.
	if gate.is_surging():
		gate.queue += 1
		to += out.cross(Vector3.UP) * (9.0 * maxf(giant, 1.0)) * (1.0 if gate.queue % 2 else -1.0) * ceilf(gate.queue / 2.0)
	else:
		gate.queue = 0
	if Network.is_host() and not is_flying:
		to = _find_exit(from, out, to)
	var home: Vector3 = _visual.position
	gate.surge(GATE_WAIT + GATE_WALK + 0.6, tall * 1.25)
	_visual.rotation.y = atan2(-out.x, -out.z)
	# Сплющиваем только модель: хитбокс под Visual такого масштаба не терпит.
	var model_scale: Vector3 = _model.scale
	_model.scale = model_scale * Vector3(1.0, 1.0, 0.02)
	# Тело сразу стоит на месте (решает сервер), а вид идёт к нему от ворот.
	if Network.is_host():
		global_position = Vector3(to.x, global_position.y, to.z)
	else:
		global_position = _motion.net_position
	reset_physics_interpolation()
	_visual.global_position = Vector3(from.x, global_position.y + home.y, from.z)
	_visual.reset_physics_interpolation()
	var parent: Node = get_parent()
	var glow := Color(1.0, 0.35, 0.2)
	var tween: Tween = create_tween()
	# Ворота набирают силу: вспышки, кольца, дрожь.
	for i in 4:
		tween.tween_callback(func() -> void:
			BossArrival.flash(parent, from + Vector3.UP * tall * randf_range(0.3, 0.9), glow, 50.0 + i * 20.0 + tall * 2.0, 0.3)
			BossArrival.send_ring(parent, from, (9.0 + i * 5.0) * maxf(tall / 9.0, 1.0), glow, 0.5)
			CameraShake.add(get_viewport().get_camera_3d(), from, 0.35 + i * 0.2))
		tween.tween_interval(GATE_WAIT / 4.0)
	tween.tween_callback(func() -> void:
		if walk_clip and _player.has_animation(walk_clip):
			_player.play(walk_clip, 0.2)
		Blast.burst(parent, from + Vector3.UP * tall * 0.5, 2.5, Blast.Look.PLASMA))
	# Выход: позиция идёт от плоскости ворот к месту, толщина растёт с пройденным путём.
	# Место выбирает ведущий бой, вошедшие по сети ведут вид туда, где стоит тело.
	var emerge := func(part: float) -> void:
		var end: Vector3 = to if Network.is_host() else Vector3(_motion.net_position.x, to.y, _motion.net_position.z)
		var place: Vector3 = from.lerp(end, part)
		_visual.global_position = Vector3(place.x, global_position.y + home.y, place.z)
		_model.scale = model_scale * Vector3(1.0, 1.0, clampf(part * 1.6, 0.02, 1.0))
	tween.tween_method(emerge, 0.0, 1.0, GATE_WALK).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for i in 4:
		tween.parallel().tween_callback(func() -> void:
			BossArrival.kick_dust(parent, _visual.global_position * Vector3(1, 0, 1) + Vector3.UP * global_position.y, 3.0, 3, 0.9)
			CameraShake.add(get_viewport().get_camera_3d(), _visual.global_position, 0.7)).set_delay(GATE_WALK * (i + 0.5) / 4.0)
	tween.tween_callback(func() -> void:
		_visual.position = home
		_model.scale = model_scale
		var here := Vector3(global_position.x, to.y, global_position.z)
		BossArrival.send_ring(parent, here, 26.0, glow, 0.8)
		BossArrival.send_ring(parent, here, 14.0, Color(1.0, 0.9, 0.7), 0.45)
		BossArrival.kick_dust(parent, here, 6.0, 8, 1.1)
		BossArrival.shove_hero(get_tree(), here, 14.0, 14.0)
		CameraShake.add(get_viewport().get_camera_3d(), here, 1.3))
	tween.tween_interval(0.25)
	tween.tween_callback(_roar)


## Свободное место перед воротами. Рядом бывают скалы и дома: босс, поставленный внутрь,
## оказывался на крыше и «летал» над землёй.
func _find_exit(from: Vector3, out: Vector3, wish: Vector3) -> Vector3:
	var map: RID = get_world_3d().navigation_map
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var side: Vector3 = out.cross(Vector3.UP)
	var size: float = maxf(giant, 1.0)
	var places: Array[Vector3] = [wish]
	for step: Vector2 in EXITS:
		places.append(from + (out * step.x + side * step.y) * size)
	# Сначала с запасом на плечи, потом хотя бы чтобы стоять.
	for room: float in [1.9 * size, 1.0 * size]:
		var ball := SphereShape3D.new()
		ball.radius = room
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = ball
		query.collision_mask = 1 | 32
		for place: Vector3 in places:
			var ground: Vector3 = NavigationServer3D.map_get_closest_point(map, place)
			if absf(ground.y - from.y) > 1.0 or Vector2(ground.x - place.x, ground.z - place.z).length() > 0.8:
				continue
			query.transform.origin = ground + Vector3.UP * (room + 0.6)
			if not space.intersect_shape(query, 1).is_empty():
				continue
			var is_taken: bool = get_tree().get_nodes_in_group("enemies").any(func(other: Node) -> bool:
				return other is Boss and other != self and other.global_position.distance_to(ground) < 5.0 * size)
			if not is_taken:
				return Vector3(ground.x, wish.y, ground.z)
	return wish


## Титан падает с орбиты: столб света, огненный след, удар и волна по земле.
func _show_drop() -> void:
	_visual.position.y = 150.0
	_visual.reset_physics_interpolation()
	DangerZone.show_at(get_parent(), global_position, 7.0, FALL_DELAY + FALL_TIME)
	BossArrival.show_beam(get_parent(), global_position, BossArrival.RED, FALL_DELAY + FALL_TIME)
	var trail: Node3D = BossArrival.add_trail(_visual, 3.2)
	var tween: Tween = create_tween()
	tween.tween_interval(FALL_DELAY)
	tween.tween_property(_visual, "position:y", 0.0, FALL_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		if trail:
			trail.queue_free()
		_land(1.0))
	tween.tween_interval(0.8)
	tween.tween_callback(_roar)


## Арахна прорывается из-под земли: сперва трещит и дымит земля, потом рывок вверх.
func _show_burrow() -> void:
	_visual.position.y = -9.0
	_visual.reset_physics_interpolation()
	DangerZone.show_at(get_parent(), global_position, 7.0, 1.7)
	var tween: Tween = create_tween()
	for i in 5:
		tween.tween_callback(func() -> void:
			BossArrival.kick_dust(get_parent(), global_position, 1.5 + i, 3, 0.7 + i * 0.12)
			Debris.throw_plates(get_parent(), global_position, 4, 1.0, Color(0.3, 0.26, 0.22), Vector3.UP * (3.0 + i))
			CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.25 + i * 0.12))
		tween.tween_interval(0.34)
	tween.tween_callback(_land.bind(0.8))
	tween.tween_property(_visual, "position:y", 2.4, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_visual, "position:y", 0.0, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		BossArrival.send_ring(get_parent(), global_position, 14.0, Color(0.7, 1.0, 0.3), 0.5)
		CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.8))
	tween.tween_interval(0.4)
	tween.tween_callback(_roar)


## Дредноут выходит из туч: вспышки в небе, прожектор ищет цель, корабль медленно снижается.
func _show_descent() -> void:
	_visual.position.y = 95.0
	_visual.reset_physics_interpolation()
	var ground: Vector3 = global_position * Vector3(1, 0, 1)
	BossArrival.show_beam(get_parent(), ground, Color(0.5, 0.75, 1.0), 3.2, 2.4)
	var tween: Tween = create_tween()
	for i in 3:
		tween.tween_callback(func() -> void:
			BossArrival.flash(get_parent(), global_position + Vector3(randf_range(-14, 14), 60.0 - i * 18.0, randf_range(-14, 14)), Color(0.7, 0.85, 1.0), 120.0, 0.35)
			CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.3))
		tween.tween_interval(0.22)
	tween.tween_property(_visual, "position:y", 0.0, 2.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tween.tween_callback(func() -> void:
		BossArrival.send_ring(get_parent(), ground, 34.0, Color(0.5, 0.8, 1.0), 0.9)
		BossArrival.kick_dust(get_parent(), ground, 7.0, 8, 0.9)
		BossArrival.shove_hero(get_tree(), ground, 16.0, 14.0)
		CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.9))
	tween.tween_interval(0.2)
	tween.tween_callback(_roar)


## Удар о землю: взрыв, волна, воронка, пыль, обломки. Тело приседает и распрямляется.
func _land(power: float) -> void:
	var parent: Node = get_parent()
	_shout(LAND_SOUND, 2.0)
	Blast.burst(parent, global_position, 5.0 * power)
	Blast.burst(parent, global_position + Vector3.UP * 3.0, 3.0 * power)
	BossArrival.send_ring(parent, global_position, 30.0 * power, BossArrival.HOT)
	BossArrival.send_ring(parent, global_position, 17.0 * power, Color(1.0, 0.9, 0.7), 0.45)
	BossArrival.flash(parent, global_position, BossArrival.HOT, 60.0)
	BossArrival.kick_dust(parent, global_position, 7.5, 9, 1.3 * power)
	BossArrival.shove_hero(get_tree(), global_position, 18.0, 22.0 * power)
	GroundMarks.add_crater(self, global_position, 7.0 * power)
	Debris.throw_plates(parent, global_position, 26, 1.8, Color(0.75, 0.8, 0.9), Vector3.UP * 8.0)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 1.8 * power)
	if Network.is_host():
		get_tree().call_group("map_ruin", "hurt_at", global_position, 9.0, 40.0)
	# Сжимаем только модель: хитбокс под Visual такого масштаба не терпит.
	var rest: Vector3 = _model_rest.basis.get_scale()
	_model.scale = rest * Vector3(1.18, 0.7, 1.18)
	var squash: Tween = create_tween()
	squash.tween_property(_model, "scale", rest, 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)


func _roar() -> void:
	_play_once("Look")
	if Network.mode == Network.Mode.SERVER:
		return
	_shout(ROAR)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.7)


## Здоровье приходит всем, поэтому фазу каждый компьютер считает сам.
func _check_phase() -> void:
	var share: float = float(health.current) / health.maximum
	var is_melt_due: bool = share <= MELT_SHARE and not _is_melting and health.is_alive() and _intro_time <= 0.0
	_check_stage(share)
	if is_melt_due:
		_start_meltdown()


func _check_stage(share: float) -> void:
	var now: int = 1 + int(share <= PHASES[0]) + int(share <= PHASES[1])
	if now <= _phase or not health.is_alive():
		return
	var before: int = _phase
	_phase = now
	_roar()
	_shout(PHASE_SOUND, -2.0)
	Debris.throw_plates(get_parent(), get_aim_point(), 10, 2.4, Color(0.5, 0.2, 0.18), Vector3.UP * 4.0)
	_announce(phase_shouts[_phase - 2])
	if _phase == 3:
		_rest_color = Color(1.0, 0.12, 0.02, 0.22)
		_flash_material.albedo_color = _rest_color
	if before < 2 and not Network.is_bases:
		get_tree().create_timer(2.6, false).timeout.connect(_announce.bind("ОХОТА НА БАШНИ"))
	if Network.is_host():
		called_escort.emit(escorts, global_position)
		if before < 2:
			_hunt_time = HUNT_TIME + STUN_TIME
		walk_speed *= 1.2
		_stun()
		_wave_wait = STUN_TIME + 0.5
		_laser_wait = STUN_TIME + 1.0
		_help_time = STUN_TIME


## Последний рубеж: босс быстрее, злее и скоро взорвётся сам.
func _start_meltdown() -> void:
	_is_melting = true
	_melt_left = MELT_TIME
	_roar()
	_shout(PHASE_SOUND)
	_announce("РЕАКТОР %s ПЕРЕГРУЖЕН: ДОБЕЙ ЗА %d С ИЛИ УВОДИ ОТ БАЗЫ" % [boss_name, int(MELT_TIME)])
	if Network.mode != Network.Mode.SERVER:
		_melt_light = OmniLight3D.new()
		_melt_light.light_color = Color(1.0, 0.25, 0.05)
		_melt_light.omni_range = 16.0 * sqrt(giant)
		_melt_light.shadow_enabled = false
		add_child(_melt_light)
		_melt_light.position.y = aim_height
		_rest_color = Color(1.0, 0.2, 0.02, 0.4)
		_flash_material.albedo_color = _rest_color
	if Network.is_host():
		walk_speed *= 1.25
		attack_interval *= 0.6


func _choose_target() -> void:
	if _hunt_time > 0.0 and goal and not Network.is_bases:
		var prey: Turret = _find_prey()
		if prey:
			_target = prey
			return
	super()


## Ближайшая башня игроков на земле.
func _find_prey() -> Turret:
	var best: Turret = null
	var best_distance: float = HUNT_RANGE
	for turret: Turret in get_tree().get_nodes_in_group("turrets"):
		if turret.team == team or turret.is_mounted or turret.is_fixed or not turret.health.is_alive():
			continue
		var distance: float = global_position.distance_to(turret.get_foot())
		if distance < best_distance:
			best = turret
			best_distance = distance
	return best


func _announce(text: String) -> void:
	get_tree().call_group("player_ui", "show_big", text)


## Голос босса слышно издалека. Звук живёт в уровне: босса могут убрать раньше.
func _shout(stream: AudioStream, volume: float = 0.0) -> void:
	if Network.mode == Network.Mode.SERVER or not is_inside_tree():
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.bus = &"SFX"
	sound.volume_db = volume
	sound.unit_size = 30.0 * sqrt(giant)
	sound.max_distance = 320.0
	get_parent().add_child(sound)
	sound.global_position = get_aim_point()
	sound.play()
	sound.finished.connect(sound.queue_free)


## Босс гибнет дольше обычного врага: шатается, падает и остаётся лежать.
func _die() -> void:
	state = State.DEAD
	_flash_material.next_pass = null
	get_tree().call_group("menders", "remember", self)
	$CollisionShape3D.set_deferred("disabled", true)
	$Visual/Hitbox.queue_free()
	_walk_sound.stop()
	_charge_sound.stop()
	_show_death()
	if not Network.is_host():
		return
	var crash: SceneTreeTimer = get_tree().create_timer(DEATH_SHAKE + DEATH_FALL, false)
	crash.timeout.connect(_hurt_ground)
	var tween: Tween = create_tween()
	# Запас времени: у игроков гибель начинается чуть позже, чем у сервера.
	tween.tween_interval(DEATH_SHAKE + DEATH_FALL + 1.6)
	tween.tween_callback(queue_free)


## Туша давит то, на что упала.
func _hurt_ground() -> void:
	if is_inside_tree():
		# Летающий падает на землю, она на этой карте на нуле.
		BossHusk.block(get_parent(), Vector3(global_position.x, 0.0 if is_flying else global_position.y, global_position.z), 2.6 * pow(giant, 0.8))
		get_tree().call_group("map_ruin", "hurt_at", global_position, 7.0 * sqrt(giant), 120.0)
		get_tree().call_group("wave_manager", "leave_salvage", Vector3(global_position.x, 0.0 if is_flying else global_position.y, global_position.z), bounty)


## Взрывы по корпусу, броня сыплется, потом туша рушится и остаётся на поле.
## Играть ли при гибели движение «TurnOff». У корабля оно заваливает корпус
## на нос, и остов оставался торчать под углом.
func _has_death_clip() -> bool:
	return true


func _show_death() -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	_shout(DEATH_SOUND, 2.0)
	if _energy_ball:
		_energy_ball.visible = false
	if _has_death_clip() and _player.has_animation("TurnOff"):
		_player.play("TurnOff", 0.3, 0.3)
	var body: AABB = _measure_body()
	var side: float = [-1.0, 1.0].pick_random()
	var from: Vector3 = _visual.rotation
	var sway: Tween = create_tween()
	for i in 4:
		sway.tween_property(_visual, "rotation:z", from.z + side * (0.05 + 0.03 * i) * (1.0 if i % 2 == 0 else -0.6), DEATH_SHAKE / 4.0).set_trans(Tween.TRANS_SINE)
	var blasts: int = 7
	for i in blasts:
		var point: Vector3 = _visual.global_transform * (body.position + body.size * Vector3(randf(), randf_range(0.25, 0.95), randf()))
		Blast.burst(get_parent(), point, randf_range(0.9, 1.7) * sqrt(giant))
		Debris.throw_plates(get_parent(), point, 3, 1.4 * sqrt(giant), Color(0.2, 0.2, 0.22), Vector3.UP * 4.0)
		CameraShake.add(get_viewport().get_camera_3d(), point, 0.35)
		await get_tree().create_timer(DEATH_SHAKE / blasts, false).timeout
		if not is_inside_tree():
			return
	_collapse(body, side)
	await get_tree().create_timer(DEATH_FALL, false).timeout
	if not is_inside_tree():
		return
	_show_crash()


## Как туша ложится на землю. Шагающий босс валится лицом вперёд.
func _collapse(body: AABB, side: float) -> void:
	var home: float = _visual.position.y
	var roll_from: float = _visual.rotation.z
	var size: Vector3 = _visual.scale
	# Туша валится вокруг носков: на каждом шаге считаем её нижнюю точку и ставим ровно на землю.
	# Раньше высота росла сама по себе, и посреди падения великан висел в воздухе, а лежал наискось.
	var lowest := func(turn: Vector3) -> float:
		var basis := Basis.from_euler(turn)
		var low: float = INF
		for i in 8:
			low = minf(low, (basis * (body.get_endpoint(i) * size)).y)
		return low
	var rest: float = lowest.call(Vector3(0.0, 0.0, roll_from))
	var lean := func(part: float) -> void:
		var turn := Vector3(-1.5 * part, 0.0, roll_from + side * 0.1 * part)
		_visual.rotation.x = turn.x
		_visual.rotation.z = turn.z
		# Коробка замера шире самой туши (пушки торчат вперёд), поэтому подъём берём не весь:
		# в середине падения 70%, лёжа 88% — туша касается земли и чуть вдавлена в грунт.
		_visual.position.y = home + (rest - lowest.call(turn)) * lerpf(0.7, 0.88, part)
	var fall: Tween = create_tween()
	fall.tween_method(lean, 0.0, 1.0, DEATH_FALL).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## Удар туши о землю и остов.
func _show_crash() -> void:
	var parent: Node = get_parent()
	var size: float = sqrt(giant)
	if not is_instance_valid(_model):
		return
	# Летающий падает на землю, она на этой карте на нуле.
	var point := Vector3(_visual.global_position.x, 0.0 if is_flying else global_position.y, _visual.global_position.z)
	_shout(LAND_SOUND, 3.0)
	Blast.burst(parent, point + Vector3.UP * 1.5, 4.5 * size)
	BossArrival.send_ring(parent, point + Vector3.UP * 0.3, 26.0 * size, BossArrival.HOT, 0.8)
	BossArrival.kick_dust(parent, point, 7.0 * size, 10, 1.4 * size)
	BossArrival.flash(parent, point + Vector3.UP * 2.0, BossArrival.HOT, 55.0 * size)
	BossArrival.shove_hero(get_tree(), point, 14.0 * size, 12.0)
	GroundMarks.add_crater(self, point, 6.0 * size)
	Debris.throw_plates(parent, point + Vector3.UP * 1.5, 22, 2.4 * size, Color(0.16, 0.16, 0.18), Vector3.UP * 7.0)
	CameraShake.add(get_viewport().get_camera_3d(), point, 1.6)
	for pod: Node3D in _pods:
		pod.get_parent().hide()
	# Модель больше не наша: иначе плёнка вспышки или подсветки ляжет поверх копоти и останется.
	_meshes.clear()
	_flash_material.next_pass = null
	BossHusk.leave(_model, parent, _base_scale.y)


# --- Энергощит и ракетницы ---

func _has_ward_film() -> bool:
	return false


func _process(delta: float) -> void:
	super(delta)
	if Network.mode != Network.Mode.SERVER:
		if _pods.is_empty() and barrage > 0 and is_ready_to_fight() and _visual.visible:
			_add_pods()
		if _melt_light:
			# Мигает всё чаще к взрыву.
			_melt_light.light_energy = 3.0 + 5.0 * absf(sin(Time.get_ticks_msec() * 0.004 * (1.0 + (MELT_TIME - _melt_left) * 0.15)))
		_show_energy(delta)
	if _is_melting and not Network.is_host():
		_melt_left -= delta


## Размер тела по его видимым деталям, в месте узла Visual. Так щит и ракетницы
## подходят любому боссу и гиганту без чисел в сценах.
func _measure_body() -> AABB:
	var box := AABB()
	var is_first: bool = true
	var to_visual: Transform3D = _visual.global_transform.affine_inverse()
	for mesh: MeshInstance3D in _visual.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree() or mesh == _energy_ball or mesh.get_parent() is JetFlame or mesh.mesh == null:
			continue
		var part: AABB = (to_visual * mesh.global_transform) * mesh.get_aabb()
		# Вспышки и лучи бывают огромными: их не считаем.
		if part.size.length() * _visual.global_basis.get_scale().x > 40.0 * giant:
			continue
		box = part if is_first else box.merge(part)
		is_first = false
	return box


## Шар с разрядами вокруг тела. Он же бьёт током своего героя: попал ли удар,
## решает компьютер самого героя.
func _show_energy(delta: float) -> void:
	var is_on: bool = is_warded and state != State.DEAD and _visual.visible
	if _energy_ball == null:
		if not is_on:
			return
		var body: AABB = _measure_body()
		if body.size == Vector3.ZERO:
			return
		_energy_look = ShaderMaterial.new()
		_energy_look.shader = ENERGY_SHADER
		_energy_look.set_shader_parameter("tint", energy_color)
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.material = _energy_look
		_energy_ball = MeshInstance3D.new()
		_energy_ball.mesh = ball
		_energy_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_energy_ball.set_meta(Toaster.KEEP, true)
		var across: float = maxf(body.size.x, body.size.z) * 0.62
		_energy_ball.scale = Vector3(across, maxf(body.size.y * 0.62, across * 0.6), across)
		_energy_ball.position = body.get_center()
		_visual.add_child(_energy_ball)
		_energy_reach = across * _visual.global_basis.get_scale().x
		_energy_lamp = OmniLight3D.new()
		_energy_lamp.light_color = energy_color.lerp(Color.WHITE, 0.2)
		_energy_lamp.omni_range = _energy_reach * 3.0
		_energy_lamp.position = body.get_center()
		_visual.add_child(_energy_lamp)
	if is_on and _energy_power <= 0.0:
		# Предупреждаем только того, кому щит опасен и кто рядом: иначе с дюжиной боссов надпись не гасла бы.
		var near: Player = Player.find_local(get_tree())
		if near and near.team != team and near.global_position.distance_to(global_position) < SHOUT_RANGE:
			_announce("ЩИТ ПОД ТОКОМ: НЕ ПОДХОДИ!")
	_energy_power = move_toward(_energy_power, 1.0 if is_on else 0.0, delta * 1.6)
	_energy_ball.visible = _energy_power > 0.0
	_energy_look.set_shader_parameter("power", _energy_power)
	# Свет дышит плавно: случайное число в каждом кадре давало рябь.
	_energy_lamp.light_energy = _energy_power * (2.6 + 0.6 * sin(Time.get_ticks_msec() * 0.004))
	_shock_wait -= delta
	if not is_on or _shock_wait > 0.0:
		return
	_shock_wait = SHOCK_INTERVAL
	var hero: Player = Player.find_local(get_tree())
	if hero and hero.team != team and hero.health.is_alive() and not hero.is_inside \
			and hero.get_aim_point().distance_to(_energy_ball.global_position) < _energy_reach + SHOCK_REACH:
		hero.take_damage(SHOCK_DAMAGE, Player.Source.OTHER, boss_name)
		Impact.burst(get_tree(), hero.get_aim_point(), Vector3.UP, 1.4)


## Две ракетницы на спине: из них летит залп (`barrage`). Только вид, на сервере их нет.
## Место ракетницы на теле. usual — место, посчитанное по размеру тела.
func _get_pod_place(_side: float, _size: float, usual: Vector3) -> Vector3:
	return usual


## Деталь, вместе с которой качаются ракетницы. Пусто — просто на месте.
func _get_pod_home() -> Node3D:
	return null


func _add_pods() -> void:
	if barrage <= 0 or Network.mode == Network.Mode.SERVER or not _pods.is_empty():
		return
	# Мерим и ставим по ровной модели: иначе ракетницы встали бы с её наклоном.
	var lean: Transform3D = _model.transform
	_model.transform = _model_rest
	var body: AABB = _measure_body()
	if body.size == Vector3.ZERO:
		_model.transform = lean
		return
	var size: float = minf(minf(body.size.x, body.size.z), body.size.y) * 0.07
	var metal: Material = _get_pod_metal(false)
	var plate: Material = _get_pod_metal(true)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.02, 0.02)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.35, 0.1)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.3, 0.05)
	glow.emission_energy_multiplier = 2.5
	var look: ArrayMesh = _make_pod_mesh(size, metal, plate, dark, glow)
	for side: float in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.position = Vector3(body.get_center().x + side * maxf(body.size.x * 0.16, size * 1.3), body.get_center().y + body.size.y * 0.3, body.get_center().z)
		# Ракетница задрана вверх и чуть развёрнута наружу.
		pod.rotation = Vector3(deg_to_rad(17.0), deg_to_rad(-10.0 * side), 0.0)
		pod.position = _get_pod_place(side, size, pod.position)
		_visual.add_child(pod)
		var home: Node3D = _get_pod_home()
		if home:
			pod.reparent(home, true)
		var body_look := MeshInstance3D.new()
		body_look.mesh = look
		pod.add_child(body_look)
		var muzzle := Node3D.new()
		muzzle.position = Vector3(0.0, 0.0, -size * 1.4)
		pod.add_child(muzzle)
		_pods.append(muzzle)
	_model.transform = lean


## Ракетница одним куском на четыре материала: из отдельных плит
## видеокарта рисовала бы по полсотни предметов на каждого босса.
func _make_pod_mesh(size: float, metal: Material, plate: Material, dark: Material, glow: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var lean := Basis(Vector3.RIGHT, -deg_to_rad(17.0))
	# Стойка и корпус.
	var frame := SurfaceTool.new()
	frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	var post := CylinderMesh.new()
	post.top_radius = size * 0.28
	post.bottom_radius = size * 0.4
	post.height = size * 1.1
	post.radial_segments = 16
	post.rings = 0
	frame.append_from(post, 0, Transform3D(lean, Vector3(0.0, -size * 0.75, 0.0)))
	_append_box(frame, Vector3.ZERO, Vector3(1.7, 0.8, 2.6) * size)
	# Накладная броня: крыша, борта, рамка у стволов и рёбра сзади.
	var armor := SurfaceTool.new()
	armor.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bit: Array in [
			[Vector3(0.0, 0.46, 0.25), Vector3(1.45, 0.14, 1.9)],
			[Vector3(0.9, 0.0, 0.2), Vector3(0.14, 0.62, 2.0)], [Vector3(-0.9, 0.0, 0.2), Vector3(0.14, 0.62, 2.0)],
			[Vector3(0.0, 0.42, -1.3), Vector3(1.86, 0.16, 0.34)], [Vector3(0.0, -0.42, -1.3), Vector3(1.86, 0.16, 0.34)],
			[Vector3(0.88, 0.0, -1.3), Vector3(0.14, 0.84, 0.34)], [Vector3(-0.88, 0.0, -1.3), Vector3(0.14, 0.84, 0.34)],
			[Vector3(0.45, 0.0, 1.4), Vector3(0.12, 0.6, 0.3)], [Vector3(0.0, 0.0, 1.4), Vector3(0.12, 0.6, 0.3)], [Vector3(-0.45, 0.0, 1.4), Vector3(0.12, 0.6, 0.3)]]:
		_append_box(armor, bit[0] * size, bit[1] * size)
	# Тёмные стволы, а в глубине — головки ракет.
	var tubes := SurfaceTool.new()
	tubes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heads := SurfaceTool.new()
	heads.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 2:
		for column in 3:
			var at := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3((column - 1) * size * 0.54, (row - 0.5) * size * 0.4, -size * 1.31))
			for part: Array in [[0.19, 0.12, tubes], [0.085, 0.16, heads]]:
				var hole := CylinderMesh.new()
				hole.top_radius = size * part[0]
				hole.bottom_radius = size * part[0]
				hole.height = size * part[1]
				hole.radial_segments = 16
				hole.rings = 0
				part[2].append_from(hole, 0, at)
	var paints: Array[Material] = [metal, plate, dark, glow]
	var tools: Array[SurfaceTool] = [frame, armor, tubes, heads]
	for index in tools.size():
		tools[index].commit(mesh)
		mesh.surface_set_material(index, paints[index])
	return mesh


func _append_box(tool: SurfaceTool, at: Vector3, box_size: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = box_size
	tool.append_from(box, 0, Transform3D(Basis.IDENTITY, at))


## Железо ракетниц: те же краски, что у самого босса.
func _get_pod_metal(is_plate: bool) -> ShaderMaterial:
	var metal := ShaderMaterial.new()
	metal.shader = POD_SHADER
	metal.set_shader_parameter("paint", Color(0.11, 0.12, 0.13))
	metal.set_shader_parameter("panel", 50.0)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		# Материал из самой модели: на «Тостере» поверх него лежит чужая краска.
		var look := mesh.mesh.surface_get_material(0) as ShaderMaterial if mesh.mesh and mesh.mesh.get_surface_count() > 0 else null
		if look and look.get_shader_parameter("coat_a") != null:
			metal.set_shader_parameter("paint", look.get_shader_parameter("coat_a" if is_plate else "coat_b"))
			metal.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
			break
	return metal


func _get_barrage_point(index: int) -> Vector3:
	if _pods.is_empty():
		return super(index)
	return _pods[index % _pods.size()].global_position
