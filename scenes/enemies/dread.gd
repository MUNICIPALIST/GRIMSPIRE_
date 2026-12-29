class_name Dreadnought
extends Boss
## Дредноут — летающий босс. Щит держат два двигателя.
## 1 — залпы ракет с наведением: уводи их за стену;
## 2 — заходит на цель и сыплет бомбами по прямой;
## 3 — высаживает отряд и жжёт лазером. Без двигателей летит ниже.

const HIGH: float = 14.0
const LOW: float = 8.5
const ROCKETS: int = 6
const RUN_TIME: float = 3.4
const RUN_LENGTH: float = 46.0
const BOMBS: int = 9
const BOMB_RADIUS: float = 3.4

## Просит волны высадить солдат в этой точке.
signal dropped_squad(point: Vector3)

var _rocket_wait: float = 2.5
var _run_wait: float = 2.0
var _drop_wait: float = 1.0
var _run_left: float = 0.0
var _run_way: Vector3
var _run_from: Vector3
## Корпус тяжёлый: наклон (x) и крен (y) идут за манёвром на мягкой пружине.
const HULL_SPRING: float = 5.0
const HULL_DAMPING: float = 2.6
## Сопла в метрах от середины корабля: два главных, по одному на гондолах и подъёмные под ними.
const MAIN_NOZZLES: Array[Vector3] = [Vector3(-0.82, 0.15, 5.15), Vector3(0.82, 0.15, 5.15)]
const POD_NOZZLE := Vector3(0.0, 0.0, 1.9)
const LIFT_NOZZLE := Vector3(0.0, -1.06, 0.25)
const FLAME_COLOR := Color(1.0, 0.42, 0.16)
## Туша падает не ближе этого от края базы.
const FALL_GAP: float = 9.0

var _lean: Vector2 = Vector2.ZERO
var _lean_speed: Vector2 = Vector2.ZERO
var _last_speed: Vector3 = Vector3.ZERO
var _push: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0
var _yaw_rate: float = 0.0
var _jolt_wait: float = 2.0
## Гондолы левая и правая, их поворот и пламя: [главные], [левая], [правая].
var _engines: Array[Node3D] = []
var _engine_turn: Array[float] = [0.0, 0.0]
var _flames: Array[JetFlame] = []
var _lifts: Array[JetFlame] = []
var _throttle: float = 0.5


func _init() -> void:
	boss_name = "ДРЕДНОУТ"
	shield_word = "двигатели"
	shield_shout = "ДВИГАТЕЛЬ ПОДБИТ"
	intro_hint = "Бей по двум двигателям по бокам: без них нет щита и он снизится"
	phase_shouts = ["ФАЗА 2: БОМБЫ — УХОДИ ВБОК!", "ФАЗА 3: ОН ВЫСАЖИВАЕТ ДЕСАНТ!"]
	parts = [Vector3(-3.24, 0.3, 0.7), Vector3(3.24, 0.3, 0.7), Vector3(-1.9, -0.4, -1.2), Vector3(1.9, -0.4, -1.2)]
	arrival = Arrival.DESCEND
	part_names = ["EngL", "EngR", "GunL", "GunR"]
	part_radius = 1.15
	escorts = ["wasp", "wasp", "wasp"]
	can_dash = false


func _stomp(_delta: float) -> void:
	pass


func _crush() -> void:
	pass


func _show_broken(bits: int) -> void:
	super(bits)
	hover_height = LOW if broken & 3 == 3 else (LOW + HIGH) * 0.5 if broken & 3 else HIGH
	# Гигант летит выше: иначе он цепляет здания.
	hover_height *= 1.0 + (giant - 1.0) * 0.5


func _prepare_model() -> void:
	super()
	if Network.mode == Network.Mode.SERVER:
		return
	for part: String in ["EngL", "EngR"]:
		_engines.append(_model.find_child(part, true, false))
	for place: Vector3 in MAIN_NOZZLES:
		_flames.append(_add_flame(_model, place, 0.4, 3.4))
	for engine: Node3D in _engines:
		_flames.append(_add_flame(engine, POD_NOZZLE, 0.42, 2.8))
		var lift: JetFlame = _add_flame(engine, LIFT_NOZZLE, 0.26, 1.7)
		(lift.get_parent() as Node3D).rotation.x = PI * 0.5
		_lifts.append(lift)


## Пламя в метрах: модель увеличена в девять раз, держатель возвращает размер.
func _add_flame(parent: Node3D, place: Vector3, width: float, length: float) -> JetFlame:
	var holder := Node3D.new()
	var size: float = _model.scale.x
	holder.scale = Vector3.ONE / size
	holder.position = place / size
	parent.add_child(holder)
	var flame: JetFlame = JetFlame.create(width, length, FLAME_COLOR)
	holder.add_child(flame)
	flame.set_power(0.0)
	return flame


func _get_pod_place(side: float, size: float, _usual: Vector3) -> Vector3:
	# На палубе по бокам от рубки.
	return Vector3(side * 1.5, 1.2 + size * 1.1, 1.5)


func _get_pod_home() -> Node3D:
	return _model


## Тяжёлый корабль: крен от поворота и сноса, нос вниз на разгоне и вверх на торможении,
## подбитый оседает на сторону мёртвого двигателя и вздрагивает.
func _animate(is_warning: bool) -> void:
	super(is_warning)
	if not health.is_alive():
		return
	var delta: float = get_physics_process_delta_time()
	var speed: Vector3 = _visual.global_basis.orthonormalized().inverse() * Vector3(velocity.x, 0, velocity.z)
	var push: Vector3 = ((speed - _last_speed) / delta).limit_length(20.0)
	_last_speed = speed
	_push = _push.lerp(push, 0.08)
	var yaw: float = _visual.rotation.y
	_yaw_rate = lerpf(_yaw_rate, clampf(angle_difference(_last_yaw, yaw) / delta, -2.0, 2.0), 0.1)
	_last_yaw = yaw
	var limp: float = 0.11 * (int(broken & 1) - int(broken >> 1 & 1))
	var wish := Vector2(
		clampf(speed.z * 0.011, -0.14, 0.14) + clampf(_push.z * 0.014, -0.16, 0.16) + sin(_age * 0.7) * 0.018,
		clampf(_yaw_rate * 0.3 - speed.x * 0.03, -0.3, 0.3) + limp + sin(_age * 0.53 + 1.0) * 0.025)
	_jolt_wait -= delta
	if _jolt_wait <= 0.0:
		# Целый идёт ровно, подбитый дёргается: двигатель чихает.
		_jolt_wait = randf_range(0.7, 2.2)
		if broken & 3:
			_lean_speed += Vector2(randf_range(-0.12, 0.2), randf_range(-0.3, 0.3))
			_throttle = 0.1
	_lean_speed += ((wish - _lean) * HULL_SPRING - _lean_speed * HULL_DAMPING) * delta
	_lean = (_lean + _lean_speed * delta).clampf(-0.42, 0.42)
	_model.rotation = Vector3(_lean.x, 0.0, _lean.y)
	_model.position.y = sin(_age * 0.9) * 0.22 + sin(_age * 0.41) * 0.14
	# Гондолы клонятся туда, куда тянут, в повороте — навстречу друг другу.
	for i in 2:
		var turn: float = clampf(speed.z * 0.03 + _push.z * 0.03, -0.3, 0.3) + clampf(_yaw_rate * (0.35 if i == 1 else -0.35), -0.3, 0.3)
		_engine_turn[i] = lerpf(_engine_turn[i], turn, 0.05)
	_throttle = lerpf(_throttle, clampf(0.45 - speed.z * 0.035 - _push.z * 0.03, 0.25, 1.5), 0.05)


func _process(delta: float) -> void:
	super(delta)
	if _engines.is_empty():
		return
	var is_dead: bool = not health.is_alive()
	if is_dead:
		# Двигатели чихают и глохнут.
		_throttle = move_toward(_throttle, 0.0, delta * 0.35)
	for i in 2:
		_engines[i].rotation.x = _engine_turn[i]
	var is_seen: bool = _visual.visible
	for i in _flames.size():
		var is_off: bool = not is_seen or (i >= 2 and broken & (1 << (i - 2))) or (is_dead and randf() < 0.45)
		_flames[i].set_power(0.0 if is_off else _throttle)
	for i in _lifts.size():
		_lifts[i].set_power(0.0 if not is_seen or is_dead or broken & (1 << i) else 0.8)


func _think(delta: float) -> void:
	if _run_left > 0.0:
		_fly_run(delta)
		return
	super(delta)


func _use_powers(delta: float) -> void:
	_rocket_wait -= delta
	_run_wait -= delta
	_drop_wait -= delta
	var victim: Player = _find_victim(70.0)
	if _rocket_wait <= 0.0:
		_rocket_wait = (7.5 if _phase == 1 else 9.5) / Difficulty.get_value("rate") if victim else 1.0
		if victim:
			_launch_salvo.rpc(victim.get_path(), _get_power(2))
	if _phase >= 2 and _run_wait <= 0.0:
		_run_wait = 14.0 / Difficulty.get_value("rate")
		_start_run(victim)
	elif _phase >= 3:
		if _drop_wait <= 0.0:
			_drop_wait = 26.0 / Difficulty.get_value("rate")
			dropped_squad.emit(global_position)
		if _laser_wait <= 0.0 and victim:
			_laser_wait = LASER_INTERVAL * 1.3 / Difficulty.get_value("rate")
			_stagger_time = BossLaser.WARNING + BossLaser.SWEEP
			_launch_laser.rpc(victim.global_position, [-1.0, 1.0].pick_random(), _get_power(2))


@rpc("authority", "call_local", "reliable")
func _launch_salvo(path: NodePath, power: int) -> void:
	var victim: Player = get_node_or_null(path)
	if victim == null:
		return
	_play_once("Attack")
	# Залп толкает корпус: нос вверх.
	_lean_speed.x += 0.22
	if victim.is_local:
		victim.feel_threat(global_position)
	for i in ROCKETS:
		var rocket := HomingRocket.new()
		rocket.is_real = Network.is_host()
		rocket.team = team
		rocket.hero_damage = power
		rocket.shooter_title = get_title()
		rocket.target = victim
		# Поворачивает медленно: рывок в сторону или стена спасают.
		rocket.agility = 1.5
		rocket.top_speed = 19.0
		get_parent().add_child(rocket)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var from: Vector3 = _visual.global_transform * Vector3(side * 1.6, 1.6, 0.5 + (i / 2) * 0.7)
		rocket.launch(from, (Vector3.UP * 1.3 + _visual.global_basis.x * side * randf_range(0.5, 1.2)).normalized(), i * 0.16)


## Бомбы ложатся по прямой через то место, где стоит герой или база.
func _start_run(victim: Player) -> void:
	var center: Vector3 = victim.global_position if victim else goal.global_position if goal else global_position
	var way: Vector3 = (center - global_position) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > 1.0 else -_visual.global_basis.z
	_run_way = way
	_run_from = center - way * RUN_LENGTH * 0.5
	_run_left = RUN_TIME
	_drop_bombs.rpc(_run_from, way, _get_power(4))


func _fly_run(delta: float) -> void:
	_run_left -= delta
	var done: float = 1.0 - _run_left / RUN_TIME
	var place: Vector3 = _run_from + _run_way * RUN_LENGTH * done
	var need: Vector3 = (place - global_position) * Vector3(1, 0, 1)
	var push: Vector3 = (need * 3.0).limit_length(26.0)
	velocity.x = push.x
	velocity.z = push.z
	_turn_to(_run_way, delta)


@rpc("authority", "call_local", "reliable")
func _drop_bombs(from: Vector3, way: Vector3, power: int) -> void:
	_charge_sound.play()
	for i in BOMBS:
		var point: Vector3 = from + way * RUN_LENGTH * (i + 0.5) / BOMBS
		var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 9.0, point + Vector3.DOWN * 20.0, 1)
		var ground: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if ground:
			point = ground.position
		var time: float = 1.3 + RUN_TIME * i / BOMBS
		var shell: MortarShell = MortarShell.create()
		shell.is_real = Network.is_host()
		shell.team = team
		shell.hero_damage = power
		shell.shooter_title = get_title()
		shell.radius = BOMB_RADIUS
		shell.flight_time = time
		shell.arc_height = 0.0
		get_parent().add_child(shell)
		shell.launch(Vector3(point.x, HIGH + 12.0 * time, point.z) - way * 3.0, point, 0)
		DangerZone.show_at(get_parent(), point, BOMB_RADIUS, time)


## Двигатели глохнут: корабль чуть кренится и ложится на землю брюхом.
## Сильный крен ставил его на ребро: клин втыкался углом и торчал.
func _has_death_clip() -> bool:
	return false


## Куда падает туша. Над базой корабль дотягивает до её края: лежать поперёк реактора он не должен.
func _get_fall_place() -> Vector3:
	var place: Vector3 = global_position * Vector3(1, 0, 1)
	var waves := get_tree().get_first_node_in_group("wave_manager") as DefenseWaves
	if waves == null:
		return place
	for home: Structure in waves.get_cores():
		var center: Vector3 = home.global_position * Vector3(1, 0, 1)
		var need: float = home.radius + FALL_GAP * pow(giant, 0.8)
		if place.distance_to(center) < need:
			var way: Vector3 = (place - center).normalized() if place.distance_to(center) > 0.5 else Vector3.BACK
			return center + way * need
	return place


func _collapse(_body: AABB, side: float) -> void:
	# Меряем ровный корпус: с наклоном от манёвра его низ выходил бы ниже, чем он ляжет.
	var lean: Vector3 = _model.rotation
	var lift: float = _model.position.y
	_model.rotation = Vector3.ZERO
	_model.position.y = 0.0
	var body: AABB = _measure_body()
	_model.rotation = lean
	_model.position.y = lift
	var place: Vector3 = _get_fall_place() - global_position
	# Низ корпуса встаёт на землю и немного в неё уходит.
	place.y = -global_position.y - body.position.y * _visual.scale.y * 0.88
	var fall: Tween = create_tween().set_parallel()
	fall.tween_property(_visual, "position:x", place.x, DEATH_FALL)
	fall.tween_property(_visual, "position:z", place.z, DEATH_FALL)
	fall.tween_property(_visual, "position:y", place.y, DEATH_FALL).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_property(_visual, "rotation:z", side * 0.13, DEATH_FALL)
	fall.tween_property(_visual, "rotation:x", -0.07, DEATH_FALL)
	# Сначала клюёт носом, к земле выравнивается. С наклоном от манёвра корабль вставал на нос и так и торчал.
	var dive: Tween = create_tween()
	dive.tween_property(_model, "rotation", Vector3(-0.32, 0.0, lean.z), DEATH_FALL * 0.5).set_trans(Tween.TRANS_SINE)
	dive.tween_property(_model, "rotation", Vector3.ZERO, DEATH_FALL * 0.45).set_trans(Tween.TRANS_SINE)
	dive.parallel().tween_property(_model, "position:y", 0.0, DEATH_FALL * 0.45)


## Модель уходит в остов, он сам убирает пламя: дальше её не трогаем.
func _show_crash() -> void:
	_engines.clear()
	_flames.clear()
	_lifts.clear()
	super()


func _hurt_ground() -> void:
	if is_inside_tree():
		var place: Vector3 = _get_fall_place()
		Cover.hurt_all(get_tree(), place, 8.0 * sqrt(giant), 1000)
		BossHusk.block(get_parent(), place, 3.2 * pow(giant, 0.8))
		get_tree().call_group("wave_manager", "leave_salvage", place, bounty)
