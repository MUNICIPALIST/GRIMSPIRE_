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
var _bank: float = 0.0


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


func _animate(is_warning: bool) -> void:
	super(is_warning)
	if not health.is_alive():
		return
	# Кренится в поворотах, подбитый — на сторону мёртвого двигателя.
	var side: Vector3 = _visual.global_basis.inverse() * Vector3(velocity.x, 0, velocity.z)
	var lean: float = 0.12 * (int(broken & 1) - int(broken >> 1 & 1))
	_bank = lerpf(_bank, clampf(-side.x * 0.05, -0.3, 0.3) + lean, 0.05)
	_model.rotation.z = _bank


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


func _collapse(body: AABB, side: float) -> void:
	var fall: Tween = create_tween().set_parallel()
	# Низ корпуса встаёт на землю и немного в неё уходит.
	var rest: float = -global_position.y - body.position.y * _visual.scale.y * 0.88
	fall.tween_property(_visual, "position:y", rest, DEATH_FALL).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_property(_visual, "rotation:z", side * 0.13, DEATH_FALL)
	fall.tween_property(_visual, "rotation:x", -0.07, DEATH_FALL)
	# Крен от манёвра убираем: с ним корабль ложился боком.
	fall.tween_property(_model, "rotation:z", 0.0, DEATH_FALL * 0.6)


func _hurt_ground() -> void:
	if is_inside_tree():
		Cover.hurt_all(get_tree(), global_position * Vector3(1, 0, 1), 8.0 * sqrt(giant), 1000)
		BossHusk.block(get_parent(), global_position * Vector3(1, 0, 1), 3.2 * pow(giant, 0.8))
		get_tree().call_group("wave_manager", "leave_salvage", global_position * Vector3(1, 0, 1), bounty)
