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
const INTRO_TIME: float = 4.6
## Ворота ближе этого — босс выходит из них: сколько ворота копят силу и сколько он идёт.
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
		_has_shown_intro = true
		if health.current == health.maximum and (Network.is_host() or _motion.net_flags & FLAG_INTRO):
			_show_intro()
	if Network.is_host() and is_ready_to_fight():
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
	return super(is_warning) | (FLAG_INTRO if _intro_time > 0.0 else 0)


func _think(delta: float) -> void:
	if _intro_time > 0.0:
		_move(Vector3.ZERO, delta)
		return
	_energy_wait -= delta
	if _energy_wait <= 0.0:
		_energy_wait = ENERGY_TIME + ENERGY_PAUSE / Difficulty.get_value("rate")
		ward(ENERGY_TIME)
	_use_powers(delta)
	super(delta)


## Особые удары по фазам. У каждого босса свои.
func _use_powers(_delta: float) -> void:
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
	for i in parts.size():
		if not broken >> i & 1 and point.distance_to(_visual.global_transform * parts[i]) < part_radius * giant + 0.25:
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
	# У вошедшего по сети тело ещё не на месте: берём точку, которую прислал сервер.
	var here: Vector3 = global_position if Network.is_host() else _motion.net_position
	for portal: Node in get_tree().get_nodes_in_group("enemy_portals"):
		if portal is EnemyPortal and portal.global_position.distance_to(here) < GATE_RANGE \
				and (best == null or portal.global_position.distance_to(here) < best.global_position.distance_to(here)):
			best = portal
	return best


## Босс выходит из ворот: ворота раздуваются и бьют молниями, тело вытягивается из их плоскости
## и шагает на место. Позади плоскости оно сплюснуто, поэтому за воротами его не видно.
func _show_gate(gate: EnemyPortal) -> void:
	var body: AABB = _measure_body()
	var tall: float = maxf(body.size.y * _base_scale.y, 4.0)
	var center: Vector3 = goal.global_position if goal else Vector3.ZERO
	var out: Vector3 = ((center - gate.global_position) * Vector3(1, 0, 1)).normalized()
	if out == Vector3.ZERO:
		out = Vector3.BACK
	# Босс встаёт перед воротами на глубину своего корпуса.
	var from: Vector3 = gate.global_position * Vector3(1, 0, 1) + Vector3.UP * global_position.y
	# Число без замера модели: у сервера моделей нет, а место должно совпасть у всех.
	var to: Vector3 = from + out * (6.0 * maxf(giant, 1.0))
	# Следом из тех же ворот выходит ещё один: он встаёт сбоку от первого.
	if gate.is_surging():
		gate.queue += 1
		to += out.cross(Vector3.UP) * (9.0 * maxf(giant, 1.0)) * (1.0 if gate.queue % 2 else -1.0) * ceilf(gate.queue / 2.0)
	else:
		gate.queue = 0
	var home: Vector3 = _visual.position
	gate.surge(GATE_WAIT + GATE_WALK + 0.6, tall * 1.25)
	_visual.rotation.y = atan2(-out.x, -out.z)
	# Сплющиваем только модель: хитбокс под Visual такого масштаба не терпит.
	var model_scale: Vector3 = _model.scale
	_model.scale = model_scale * Vector3(1.0, 1.0, 0.02)
	# Тело сразу стоит на месте (решает сервер), а вид идёт к нему от ворот.
	if Network.is_host():
		global_position = Vector3(to.x, global_position.y, to.z)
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
	var emerge := func(part: float) -> void:
		var place: Vector3 = from.lerp(to, part)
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
		BossArrival.send_ring(parent, to, 26.0, glow, 0.8)
		BossArrival.send_ring(parent, to, 14.0, Color(1.0, 0.9, 0.7), 0.45)
		BossArrival.kick_dust(parent, to, 6.0, 8, 1.1)
		BossArrival.shove_hero(get_tree(), to, 14.0, 14.0)
		CameraShake.add(get_viewport().get_camera_3d(), to, 1.3))
	tween.tween_interval(0.25)
	tween.tween_callback(_roar)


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
	_visual.scale = _base_scale * Vector3(1.18, 0.7, 1.18)
	var squash: Tween = create_tween()
	squash.tween_property(_visual, "scale", _base_scale, 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)


func _roar() -> void:
	_play_once("Look")
	if Network.mode == Network.Mode.SERVER:
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = ROAR
	sound.bus = &"SFX"
	sound.unit_size = 25.0
	sound.max_distance = 200.0
	add_child(sound)
	sound.global_position = get_aim_point()
	sound.play()
	sound.finished.connect(sound.queue_free)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.7)


## Здоровье приходит всем, поэтому фазу каждый компьютер считает сам.
func _check_phase() -> void:
	var share: float = float(health.current) / health.maximum
	var now: int = 1 + int(share <= PHASES[0]) + int(share <= PHASES[1])
	if now <= _phase or not health.is_alive():
		return
	var before: int = _phase
	_phase = now
	_roar()
	Debris.throw_plates(get_parent(), get_aim_point(), 10, 2.4, Color(0.5, 0.2, 0.18), Vector3.UP * 4.0)
	_announce(phase_shouts[_phase - 2])
	if _phase == 3:
		_rest_color = Color(1.0, 0.12, 0.02, 0.22)
		_flash_material.albedo_color = _rest_color
	if before < 2 and not Network.is_bases:
		get_tree().create_timer(2.6, false).timeout.connect(_announce.bind("ОХОТА НА БАШНИ"))
	if Network.is_host():
		if before < 2:
			_hunt_time = HUNT_TIME + STUN_TIME
		walk_speed *= 1.2
		_stun()
		_wave_wait = STUN_TIME + 0.5
		_laser_wait = STUN_TIME + 1.0
		_help_time = STUN_TIME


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


## Взрывы по всему корпусу, и только потом последний, самый большой.
func _show_death() -> void:
	_player.play("TurnOff", 0.05, 0.7)
	for i in 6:
		var point: Vector3 = get_aim_point() + Vector3(randf_range(-2.8, 2.8), randf_range(-1.5, 1.5), randf_range(-1.8, 1.8))
		Blast.burst(get_parent(), point, randf_range(0.8, 1.5))
		await get_tree().create_timer(0.2, false).timeout
		if not is_inside_tree():
			return
	_visual.hide()
	Debris.throw_plates(get_parent(), get_aim_point(), 16, 3.0, Color(0.4, 0.2, 0.18), Vector3.UP * 5.0)
	Blast.burst(get_parent(), global_position + Vector3.UP * 2.0, 4.5)


# --- Энергощит и ракетницы ---

func _has_ward_film() -> bool:
	return false


func _process(delta: float) -> void:
	super(delta)
	if Network.mode != Network.Mode.SERVER:
		if _pods.is_empty() and barrage > 0 and is_ready_to_fight() and _visual.visible:
			_add_pods()
		_show_energy(delta)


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
func _add_pods() -> void:
	if barrage <= 0 or Network.mode == Network.Mode.SERVER or not _pods.is_empty():
		return
	var body: AABB = _measure_body()
	if body.size == Vector3.ZERO:
		return
	var size: float = minf(minf(body.size.x, body.size.z), body.size.y) * 0.085
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.11, 0.12, 0.13)
	metal.metallic = 0.7
	metal.roughness = 0.45
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.02, 0.02)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.35, 0.1)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.3, 0.05)
	glow.emission_energy_multiplier = 2.5
	for side: float in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.position = Vector3(body.get_center().x + side * maxf(body.size.x * 0.16, size * 1.3), body.get_center().y + body.size.y * 0.3, body.get_center().z)
		# Ракетница задрана вверх и чуть развёрнута наружу.
		pod.rotation = Vector3(deg_to_rad(38.0), deg_to_rad(-12.0 * side), 0.0)
		_visual.add_child(pod)
		var stand := MeshInstance3D.new()
		var post := CylinderMesh.new()
		post.top_radius = size * 0.28
		post.bottom_radius = size * 0.4
		post.height = size * 2.4
		post.material = metal
		stand.mesh = post
		stand.rotation.x = -pod.rotation.x
		stand.position = Vector3(0.0, -size * 1.2, 0.0)
		pod.add_child(stand)
		var case := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(size * 1.5, size * 1.05, size * 2.4)
		box.material = metal
		case.mesh = box
		pod.add_child(case)
		for row in 2:
			for column in 3:
				var tube := MeshInstance3D.new()
				var hole := CylinderMesh.new()
				hole.top_radius = size * 0.19
				hole.bottom_radius = size * 0.19
				hole.height = size * 0.12
				hole.material = dark if (row + column) % 2 else glow
				tube.mesh = hole
				tube.rotation.x = PI * 0.5
				tube.position = Vector3((column - 1) * size * 0.46, (row - 0.5) * size * 0.46, -size * 1.21)
				pod.add_child(tube)
		var muzzle := Node3D.new()
		muzzle.position = Vector3(0.0, 0.0, -size * 1.4)
		pod.add_child(muzzle)
		_pods.append(muzzle)


func _get_barrage_point(index: int) -> Vector3:
	if _pods.is_empty():
		return super(index)
	return _pods[index % _pods.size()].global_position
