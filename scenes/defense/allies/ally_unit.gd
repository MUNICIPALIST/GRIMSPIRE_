class_name AllyUnit
extends Structure
## Боец своего отряда в обороне: общее для дронов, танка, вертолёта и ремонтника.
## Живёт как постройка: враги её замечают и ломают, а башни и герой не ранят.
## Думает и стреляет только там, где решается игра. Остальным приходят место,
## поворот и здоровье (Allies), а выстрелы они рисуют сами.

enum Kind { DRONE, TANK, HELI, MEDIC }

## Через сколько секунд сбитый боец возвращается.
const RETURN_TIME: float = 30.0
## Летающих замечают только вражеские заряды и взгляд: герою и его пулям они не мешают.
const AIR_LAYER: int = 128
const GROUND_LAYER: int = 8 | 128
## Стены и грубые короба: по ним меряем высоту.
const FLOOR_LAYERS: int = 1 | 32
const SKY: float = 130.0
## Невидимку видно только вблизи, как и башням.
const CLOAK_RANGE: float = 7.0
## Врага не видно так долго — значит, он под крышей: на время забываем о нём.
const BLIND_LIMIT: float = 7.0
const SKIP_TIME: int = 10000
const BEAM: PackedScene = preload("res://scenes/weapons/laser_beam.tscn")
const TRACER: Material = preload("res://scenes/defense/tracer.tres")

var kind: Kind = Kind.DRONE
## Который по счёту среди своих: у каждого своё место в строю.
var index: int = 0
var squad: Allies
var base_health: int = 40
## Прибавка от «Выучки отряда».
var power: float = 1.0
var velocity := Vector3.ZERO
## Куда смотрит корпус и куда — оружие (поворот и наклон в мире).
var yaw: float = 0.0
var aim := Vector2.ZERO
## Сколько секунд до возвращения. Ноль — в строю.
var return_time: float = 0.0
var hover: float = 9.0
var top_speed: float = 16.0
var is_flying: bool = true

var _model: Node3D
var _shape: CollisionShape3D
var _prey: Robot
var _search: float = 0.0
var _floor: float = 0.0
var _floor_step: int = 0
var _net_place := Vector3.INF
var _net_age: float = 0.0
var _tilt := Vector2.ZERO
## Сколько секунд гонимся, а цели не видно.
var _blind: float = 0.0
var _skipped: Robot
var _skip_until: int = 0
var _damage_rest: float = 0.0
var _is_quiet: bool = false
var _sound: AudioStreamPlayer3D


func _init() -> void:
	var life := Health.new()
	life.name = "Health"
	add_child(life)
	_shape = CollisionShape3D.new()
	add_child(_shape)
	collision_mask = 0


func _ready() -> void:
	add_to_group("allies")
	team = Team.BLUE
	collision_layer = AIR_LAYER if is_flying else GROUND_LAYER
	health.maximum = _get_full_health()
	health.restore()
	health.died.connect(_on_died)
	health.revived.connect(_on_revived)
	HealthBar.attach(self, health, 2.2 if is_flying else 3.4, 1.8, Color(0.3, 0.75, 1.0))
	_take_start()
	_make_model()


## Место появления: за стеной базы, у каждого своё.
func _take_start() -> void:
	var home: Structure = squad.core
	var turn: float = TAU * (index * 0.25 + int(kind) * 0.11)
	yaw = turn
	global_position = home.global_position + Vector3(-sin(turn), 0.0, -cos(turn)) * (home.radius + (5.0 if is_flying else 11.0))
	if is_flying:
		global_position.y += 3.0
	velocity = Vector3.ZERO
	_floor = _find_floor(global_position)
	_net_place = Vector3.INF
	reset_physics_interpolation()


## Запас прочности: выучка и исследования базы.
func _get_full_health() -> int:
	return roundi(base_health * (1.0 + Allies.HEALTH_STEP * squad.levels.ally_power) * float(Turret.boosts[Team.BLUE].get("armor", 1.0)))


## Новая ступень выучки или исследование: запас растёт, полученные раны остаются.
func train() -> void:
	power = (1.0 + Allies.POWER_STEP * squad.levels.ally_power) * float(Turret.boosts[Team.BLUE].get("damage", 1.0))
	var before: int = health.maximum
	health.maximum = _get_full_health()
	if health.maximum == before:
		return
	if health.is_alive() and Network.is_host():
		health.current = clampi(health.current + health.maximum - before, 1, health.maximum)


## Дробная часть не теряется, а копится до следующего выстрела.
func get_damage(amount: float) -> int:
	_damage_rest += amount * power
	var whole: int = floori(_damage_rest)
	_damage_rest -= whole
	return whole


## Пуля: в кого попала и куда. Поле вражеского аванпоста она разряжает.
func _shoot(target: Robot, eye: Vector3, amount: float) -> Vector3:
	var point: Vector3 = target.get_aim_point()
	var hit: Dictionary = Team.cast_ray(get_world_3d(), eye, point, 1, [], team)
	if hit and hit.collider is EnergyDome:
		hit.collider.absorb(get_damage(amount))
		return hit.position
	Robot.hurt_from(Robot.Hurt.SQUAD, target, get_damage(amount))
	return point


func get_aim_point() -> Vector3:
	return global_position + (Vector3.ZERO if is_flying else Vector3.UP * 1.3)


## Свой герой отряд не ранит.
func hit_by_player(_amount: int) -> void:
	pass


# --- Бой: только там, где решается игра ---

## Один шаг. Наследники зовут его первым.
func think(delta: float) -> void:
	if not health.is_alive():
		return_time = maxf(return_time - delta, 0.0)
		if return_time <= 0.0:
			_take_start()
			health.restore()
		return
	_search -= delta
	if _search <= 0.0:
		_search = randf_range(0.35, 0.5)
		_prey = _find_prey()
	_act(delta)


## Наследники: куда лететь и по кому стрелять.
func _act(_delta: float) -> void:
	pass


## За кем гнаться. Приказ решает, далеко ли можно уходить и кто важнее.
func _find_prey() -> Robot:
	var post: Vector3 = squad.get_anchor()
	var leash: float = squad.get_leash()
	var is_attack: bool = squad.order == Allies.Order.ATTACK
	var best: Robot = null
	var best_score: float = INF
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if not _can_hunt(robot):
			continue
		# Чужие аванпосты берут только вместе с героем: по приказу «за мной».
		if robot.has_post() and squad.order != Allies.Order.FOLLOW:
			continue
		if robot == _skipped and Time.get_ticks_msec() < _skip_until:
			continue
		var way: float = _flat(robot.global_position - post).length()
		if way > leash:
			continue
		if is_attack:
			way = _flat(robot.global_position - global_position).length()
		var score: float = way * _get_taste(robot)
		# Не мечемся: за прежней целью гонимся, пока другая не станет заметно ближе.
		if robot == _prey:
			score *= 0.7
		if score < best_score and _can_chase(robot):
			best_score = score
			best = robot
	return best


## Туда можно добраться.
func _can_chase(_robot: Robot) -> bool:
	return true


## Меньше единицы — такого врага предпочитаем.
func _get_taste(_robot: Robot) -> float:
	return 1.0


func _can_hunt(robot: Robot) -> bool:
	return robot.team != team and robot.health.is_alive() and (not robot.is_cloaked or _flat(robot.global_position - global_position).length() < CLOAK_RANGE)


## Цель для выстрела: ближайший, кого видно. Лучей не больше четырёх за раз.
func _find_target(reach: float, eye: Vector3) -> Robot:
	var near: Array[Robot] = []
	var scores: Array[float] = []
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if _can_hunt(robot) and robot.get_aim_point().distance_to(eye) < reach:
			near.append(robot)
			scores.append(robot.get_aim_point().distance_squared_to(eye) * _get_taste(robot))
	for i in mini(near.size(), 4):
		var best: int = scores.find(scores.min())
		if can_see(eye, near[best].get_aim_point()):
			return near[best]
		scores[best] = INF
	return null


func can_see(from: Vector3, to: Vector3) -> bool:
	var hit: Dictionary = Team.cast_ray(get_world_3d(), from, to, 1, [], team)
	# Поле аванпоста рядом с героем — тоже цель.
	return hit.is_empty() or (squad.order == Allies.Order.FOLLOW and hit.collider is EnergyDome and hit.collider.max_power > 0)


## Разворачивает оружие к точке. Возвращает, насколько ещё не довёл, в радианах.
func _aim_at(point: Vector3, eye: Vector3, speed: float, delta: float) -> float:
	var way: Vector3 = eye.direction_to(point)
	var wish := Vector2(atan2(-way.x, -way.z), asin(clampf(way.y, -1.0, 1.0)))
	aim = Vector2(rotate_toward(aim.x, wish.x, speed * delta), rotate_toward(aim.y, wish.y, speed * delta))
	return maxf(absf(angle_difference(aim.x, wish.x)), absf(wish.y - aim.y))


# --- Полёт ---

## Летит к точке над землёй: крыши, скалы и вышка базы под ним считаются землёй.
func _fly(goal: Vector3, look: Vector3, delta: float) -> void:
	var step: int = Engine.get_physics_frames()
	if step >= _floor_step:
		_floor_step = step + 6
		_floor = maxf(_find_floor(global_position), maxf(_find_floor(global_position + velocity * Vector3(0.7, 0, 0.7)), _find_floor(global_position + velocity * Vector3(1.5, 0, 1.5))))
	var height: float = _floor + hover + sin(Time.get_ticks_msec() * 0.0013 + index * 2.0) * 0.35
	var lack: float = height - global_position.y
	var way: Vector3 = _flat(goal - global_position)
	# Впереди крыша, а мы ещё низко: сначала вверх.
	var ease_off: float = clampf(1.0 - (lack - 3.0) / 8.0, 0.05, 1.0)
	var wish: Vector3 = way.limit_length(1.0) * minf(top_speed, way.length() * 1.6) * ease_off + _keep_apart()
	velocity = velocity.move_toward(Vector3(wish.x, velocity.y, wish.z), top_speed * 1.8 * delta)
	velocity.y = lerpf(velocity.y, clampf(lack * 2.2, -9.0, 15.0), 1.0 - exp(-5.0 * delta))
	global_position += velocity * delta
	var nose: Vector3 = _flat(look - global_position) if look.is_finite() else _flat(velocity)
	if nose.length() > 1.0:
		yaw = lerp_angle(yaw, atan2(-nose.x, -nose.z), 1.0 - exp(-4.0 * delta))


## Круг над врагом. Долго никого не видно (скала, навес) — круг сужается, чтобы заглянуть туда.
func get_circle(wide: float, sees: bool, delta: float) -> float:
	_watch_blind(sees, delta)
	return wide * lerpf(1.0, 0.2, clampf((_blind - 2.0) / 5.0, 0.0, 1.0))


## Давно не видим того, за кем гонимся: он под крышей. Берём другого.
func _watch_blind(sees: bool, delta: float) -> void:
	_blind = 0.0 if sees or _flat(_prey.global_position - global_position).length() > 45.0 else _blind + delta
	if _blind > BLIND_LIMIT:
		_blind = 0.0
		_skipped = _prey
		_skip_until = Time.get_ticks_msec() + SKIP_TIME
		_search = 0.0


## Свои летуны не слипаются.
func _keep_apart() -> Vector3:
	var push := Vector3.ZERO
	for other: AllyUnit in squad.units:
		if other != self and other.is_flying and other.health.is_alive():
			var gap: Vector3 = _flat(global_position - other.global_position)
			var room: float = 4.5 if kind != Kind.HELI and other.kind != Kind.HELI else 10.0
			if gap.length() < room and absf(other.global_position.y - global_position.y) < 6.0:
				push += (gap.normalized() if gap.length() > 0.1 else Vector3(cos(index), 0, sin(index))) * (room - gap.length()) * 2.0
	return push


func _find_floor(point: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(point.x, SKY, point.z), Vector3(point.x, -60.0, point.z), FLOOR_LAYERS)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else 0.0


static func _flat(way: Vector3) -> Vector3:
	return way * Vector3(1, 0, 1)


# --- Сеть ---

## Место, поворот, оружие, доля здоровья и срок возвращения.
func pack() -> PackedFloat32Array:
	return [global_position.x, global_position.y, global_position.z, yaw, aim.x, aim.y, float(health.current) / health.maximum, return_time]


func unpack(data: PackedFloat32Array) -> void:
	var place := Vector3(data[0], data[1], data[2])
	# Вошли в бой, а боец уже сбит: взрывать его второй раз незачем.
	_is_quiet = not _net_place.is_finite() and data[6] <= 0.0
	var is_first: bool = not _net_place.is_finite() or not health.is_alive()
	if not is_first:
		velocity = velocity.lerp((place - _net_place) / maxf(_net_age, Allies.SEND_TIME), 0.6)
	_net_place = place
	_net_age = 0.0
	yaw = data[3] if is_first else yaw
	_net_turn = Vector3(data[3], data[4], data[5])
	return_time = data[7]
	if is_first and data[6] > 0.0:
		velocity = Vector3.ZERO
		global_position = place
		reset_physics_interpolation()
	# Живой боец не должен «погибнуть» от округления.
	health.current = maxi(roundi(data[6] * health.maximum), 1) if data[6] > 0.0 else 0


var _net_turn := Vector3.ZERO


## У остальных игроков: плавно догоняет присланное место.
func follow(delta: float) -> void:
	if not _net_place.is_finite() or not health.is_alive():
		return
	_net_age += delta
	var place: Vector3 = _net_place + velocity * minf(_net_age, 0.25)
	global_position = global_position.lerp(place, 1.0 - exp(-10.0 * delta))
	var weight: float = 1.0 - exp(-9.0 * delta)
	yaw = lerp_angle(yaw, _net_turn.x, weight)
	aim = Vector2(lerp_angle(aim.x, _net_turn.y, weight), lerpf(aim.y, _net_turn.z, weight))


# --- Вид. На сервере его нет ---

## Модель для магазина: та же, что в бою, но без боя.
static func create_sample(item: String) -> Node3D:
	var model := Node3D.new()
	match item:
		"ally_tank", "ally_heli":
			var machine: Node3D = (AllyTank.MODEL if item == "ally_tank" else AllyHeli.MODEL).instantiate()
			model.add_child(machine)
			AllyTank.paint(machine)
			if item == "ally_tank":
				TankTracks.build(machine)
		"ally_medic":
			AllyDrone.take_parts(model, "Medic")
			AllyMedic.paint(model)
		"ally_power":
			for i in 3:
				var place := Node3D.new()
				place.position = [Vector3(0, 0.9, -0.6), Vector3(-1.9, 0, 0.9), Vector3(1.9, 0, 0.9)][i]
				model.add_child(place)
				AllyDrone.take_parts(place, "Drone")
		_:
			AllyDrone.take_parts(model, "Drone")
	return model


func _make_model() -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	_model = Node3D.new()
	add_child(_model)
	_build(_model)
	_sound = AudioStreamPlayer3D.new()
	_sound.bus = &"SFX"
	_sound.unit_size = 9.0
	_sound.max_distance = 130.0
	add_child(_sound)


## Наследники ставят сюда детали.
func _build(_root: Node3D) -> void:
	pass


## Поза каждый шаг: корпус кренится туда, куда разгоняется.
func show_pose(delta: float) -> void:
	if _model == null or not health.is_alive():
		return
	if is_flying:
		var own: Vector3 = Basis(Vector3.UP, yaw).inverse() * velocity
		_tilt = _tilt.lerp(Vector2(own.z, -own.x) / top_speed * 0.34, 1.0 - exp(-4.0 * delta))
		_model.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _tilt.x) * Basis(Vector3.BACK, _tilt.y)
	_animate(delta)


func _animate(_delta: float) -> void:
	pass


## Выстрел на экране: from — откуда, points — куда.
func show_shot(_points: PackedVector3Array) -> void:
	pass


func _show_beam(from: Vector3, to: Vector3, width: float) -> void:
	var beam: LaserBeam = BEAM.instantiate()
	squad.add_child(beam)
	beam.set_look(TRACER, width)
	beam.show_between(from, to)
	Impact.burst(get_tree(), to, to.direction_to(from), 0.8)


func _play(stream: AudioStream, volume: float, pitch: float) -> void:
	_sound.stream = stream
	_sound.volume_db = volume
	_sound.pitch_scale = pitch * randf_range(0.95, 1.05)
	_sound.play()


func _on_died() -> void:
	collision_layer = 0
	_prey = null
	return_time = RETURN_TIME
	if _model:
		if not _is_quiet:
			Blast.burst(get_parent(), get_aim_point(), 1.0 if is_flying else 1.8)
			_leave_wreck()
		# Модель могла уйти в остов: тогда она уже не наша.
		if _model.get_parent() == self:
			_model.queue_free()
		_model = null


## Наследники оставляют остов.
func _leave_wreck() -> void:
	pass


func _on_revived() -> void:
	collision_layer = AIR_LAYER if is_flying else GROUND_LAYER
	return_time = 0.0
	if _model == null:
		if _sound:
			_sound.queue_free()
		_make_model()
