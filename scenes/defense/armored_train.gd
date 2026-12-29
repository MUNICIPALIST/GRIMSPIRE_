class_name ArmoredTrain
extends Node3D
## Бронепоезд: поезд на эстакаде, который команда покупает и улучшает в магазине (B, раздел «База»).
## Ездит по кругу и сам бьёт врагов рядом с рельсами. Где поезд и в кого он попал, решает сервер,
## игроки видят башни на вагонах и лучи. Сам поезд рисует SkyLife.

const GROUP: StringName = &"armored_train"
## Модули поезда: отдельные товары магазина (CoreGuard). Сам поезд — товар "train".
const PARTS: Array[String] = ["train_guns", "train_ring", "train_field", "train_lance", "train_shot"]
## Сколько бортовых пушек на каждой ступени "train_guns" и какие вагоны их несут.
const GUNS: Array[int] = [0, 3, 6, 9]
const GUN_CARS: Array[int] = [2, 5, 8, 3, 6, 9, 1, 4, 7]
const GUN_DAMAGE: Array[int] = [0, 6, 10, 16]
const GUN_RANGE: float = 75.0
const GUN_INTERVAL: float = 0.5
## Главный калибр на локомотиве: есть у самого поезда.
const CANNON_DAMAGE: int = 150
const CANNON_RADIUS: float = 7.0
const CANNON_RANGE: float = 130.0
const CANNON_INTERVAL: float = 7.0
const CANNON_SOUND: AudioStream = preload("res://assets/audio/tank_cannon.wav")
## Как часто сервер напоминает игрокам, где поезд.
const SYNC_TIME: float = 3.0
## Модули "train_ring" и "train_field": круговой залп всех вагонов и поле, которое тормозит врагов у поезда.
const RING_RANGE: float = 62.0
const RING_DAMAGE: int = 70
const RING_INTERVAL: float = 16.0
const FIELD_RANGE: float = 48.0
const FIELD_SLOW: float = 0.6
## Модуль "train_lance": рельсотрон прошивает всех на линии.
const LANCE_RANGE: float = 230.0
const LANCE_DAMAGE: int = 420
const LANCE_WIDTH: float = 3.5
const LANCE_INTERVAL: float = 11.0
const LANCE_LIMIT: int = 14
## Наводчик: выстрел из главного калибра туда, куда он смотрит.
const SHOT_INTERVAL: float = 1.1
## Урон по ступеням "train_shot": без модуля, потом три ступени.
const SHOT_DAMAGE: Array[int] = [45, 70, 100, 135]
const SHOT_RADIUS: float = 5.5
const SHOT_RANGE: float = 240.0
## Ход: от полного назад до двойного вперёд, и как быстро поезд меняет скорость.
const DRIVE_LOW: float = -1.0
const DRIVE_HIGH: float = 2.0
const DRIVE_PULL: float = 14.0
const BEAM_COLOR := Color(0.45, 0.85, 1.0)

## Куплен ли сам поезд: 0 или 1. Что на нём стоит — в parts.
var rank: int = 0
## Ступени модулей: имя товара → ступень.
var parts: Dictionary[String, int] = {"train_guns": 0, "train_ring": 0, "train_field": 0, "train_lance": 0, "train_shot": 0}
## Кто сидит за пушками: номер игрока в сети, 0 — никто.
var gunner: int = 0
## Скорость поезда сейчас. Наводчик может тормозить и ехать назад.
var speed: float = SkyLife.TRAIN_SPEED
## Сколько секунд до выстрела наводчика и до залпа.
var shot_wait: float = 0.0
var ring_wait: float = RING_INTERVAL
## Сколько секунд до выстрела рельсотрона: только для экрана наводчика.
var lance_wait: float = 0.0
## Путь носа поезда вдоль рельса, метров. У игроков подтягивается к серверному.
var way: float = 0.0
## Сколько ещё поезд стоит: крот взорвал рельсы. Пушки в это время молчат.
var halt_time: float = 0.0

var _gun_time: float = 0.0
var _next_gun: int = 0
var _cannon_time: float = CANNON_INTERVAL
var _sync_time: float = 0.0
var _drive: float = 1.0
var _lance_time: float = LANCE_INTERVAL
var _field_time: float = 0.0
var _seat_check: float = 0.0
var _seat_seen: int = 0
var _turrets: Array[Node3D] = []
var _beam_look: StandardMaterial3D
var _sound: AudioStreamPlayer3D


static func find(tree: SceneTree) -> ArmoredTrain:
	return tree.get_first_node_in_group(GROUP) as ArmoredTrain


func _ready() -> void:
	name = "ArmoredTrain"
	add_to_group(GROUP)
	if Network.mode != Network.Mode.SERVER:
		var seat := TrainSeat.new()
		seat.name = "Seat"
		add_child(seat)


## Куплен поезд или модуль: зовёт CoreGuard у всех. Порядок покупок любой.
func set_part(item: String, level: int) -> void:
	if item == "train":
		rank = clampi(level, 0, 1)
		if rank == 0:
			halt_time = 0.0
		if rank == 0 and gunner != 0 and Network.is_host():
			_set_gunner.rpc(0)
	elif parts.has(item):
		parts[item] = clampi(level, 0, CoreGuard.PRICES[item].size())
		# Свежий модуль стреляет не в тот же миг.
		if item == "train_ring":
			ring_wait = RING_INTERVAL
		elif item == "train_lance":
			_lance_time = LANCE_INTERVAL
	else:
		return
	if Network.mode != Network.Mode.SERVER:
		_show_turrets()


## Крот подорвал путь. Решает ведущий бой.
func halt(time: float) -> void:
	_show_halt.rpc(time)


func is_halted() -> bool:
	return halt_time > 0.0


@rpc("authority", "call_local", "reliable")
func _show_halt(time: float) -> void:
	halt_time = clampf(time, 0.0, 60.0)
	_sync_time = 0.0
	if Network.mode == Network.Mode.SERVER:
		return
	for i in 4:
		Blast.burst(self, get_car_place(i * 2) + Vector3.UP * 2.0, 1.2)
	get_tree().call_group("hud", "show_news", tr("Рельсы взорваны: бронепоезд встал на %d с") % roundi(time), Color(1.0, 0.45, 0.3))


## Ступень модуля. Без самого поезда модулей нет.
func get_part(item: String) -> int:
	return parts.get(item, 0) if rank > 0 else 0


func get_gun_count() -> int:
	return GUNS[get_part("train_guns")]


## У игроков поезд едет каждый кадр: по шагам физики он дёргался бы на быстром экране.
func _process(delta: float) -> void:
	if Network.mode != Network.Mode.SERVER:
		way = fposmod(way + speed * delta, TAU * SkyLife.RAIL_RADIUS)


func _physics_process(delta: float) -> void:
	if Network.mode == Network.Mode.SERVER:
		way = fposmod(way + speed * delta, TAU * SkyLife.RAIL_RADIUS)
	shot_wait = maxf(shot_wait - delta, 0.0)
	lance_wait = maxf(lance_wait - delta, 0.0)
	halt_time = maxf(halt_time - delta, 0.0)
	if not Network.is_host():
		if get_part("train_ring") > 0:
			ring_wait = maxf(ring_wait - delta, 0.0)
		return
	var wish: float = SkyLife.TRAIN_SPEED * (_drive if gunner != 0 else 1.0) if halt_time <= 0.0 else 0.0
	if not is_equal_approx(speed, wish):
		speed = move_toward(speed, wish, DRIVE_PULL * delta)
		_sync_time = minf(_sync_time, 0.25)
	_sync_time -= delta
	if _sync_time <= 0.0:
		_sync_time = SYNC_TIME
		_set_way.rpc(way, speed, gunner)
	_seat_check -= delta
	if _seat_check <= 0.0:
		_seat_check = 1.0
		_check_gunner()
	if rank <= 0 or halt_time > 0.0:
		return
	if get_part("train_field") > 0:
		_update_field(delta)
	if get_part("train_ring") > 0:
		_update_ring(delta)
	if get_part("train_lance") > 0:
		_update_lance(delta)
	var guns: int = get_gun_count()
	_gun_time -= delta
	if guns > 0 and _gun_time <= 0.0:
		# Пушки стреляют по очереди: за GUN_INTERVAL успевают все.
		_gun_time = GUN_INTERVAL / guns
		_next_gun = (_next_gun + 1) % guns
		var from: Vector3 = get_car_place(GUN_CARS[_next_gun]) + Vector3.UP * 4.0
		var victim: Robot = _find_victim(from, GUN_RANGE, false)
		if victim:
			var point: Vector3 = victim.global_position + Vector3.UP * victim.aim_height
			Robot.hurt_from(Robot.Hurt.TRAIN, victim, GUN_DAMAGE[get_part("train_guns")])
			_show_shot.rpc(_next_gun, point)
	_cannon_time -= delta
	if _cannon_time <= 0.0:
		var from: Vector3 = get_car_place(0) + Vector3.UP * 4.5
		var victim: Robot = _find_victim(from, CANNON_RANGE, true)
		if victim == null:
			_cannon_time = 0.5
			return
		_cannon_time = CANNON_INTERVAL
		var point: Vector3 = victim.global_position
		for robot: Robot in get_tree().get_nodes_in_group("enemies"):
			if robot.health.is_alive() and robot.team != Team.BLUE and robot.global_position.distance_to(point) < CANNON_RADIUS + robot.body_half_width:
				Robot.hurt_from(Robot.Hurt.TRAIN, robot, CANNON_DAMAGE if robot == victim else CANNON_DAMAGE / 2)
		_show_cannon.rpc(point, false)


## Где вагон с этим номером (0 — локомотив). То же считает SkyLife.
func get_car_place(index: int) -> Vector3:
	var angle: float = (way - index * SkyLife.CAR_LENGTH) / SkyLife.RAIL_RADIUS
	return Vector3(cos(angle), 0.0, sin(angle)) * SkyLife.RAIL_RADIUS + Vector3.UP * SkyLife.RAIL_HEIGHT


## Ближайший враг, а для главного калибра — самый крепкий.
func _find_victim(from: Vector3, reach: float, is_strongest: bool) -> Robot:
	var best: Robot = null
	var best_score: float = -INF
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if not robot.health.is_alive() or robot.team == Team.BLUE or robot.is_cloaked:
			continue
		var far: float = robot.global_position.distance_to(from)
		if far > reach:
			continue
		var score: float = float(robot.health.current) if is_strongest else -far
		if score > best_score:
			best_score = score
			best = robot
	return best


@rpc("authority", "call_remote", "unreliable")
func _set_way(value: float, pace: float, seat: int) -> void:
	speed = pace
	# Вошедший посреди боя узнаёт, занято ли место. Один пакет мог опоздать: верим двум подряд.
	if seat != gunner and seat == _seat_seen:
		_set_gunner(seat)
	_seat_seen = seat
	# Небольшую разницу не трогаем: рывок поезда заметнее, чем полметра ошибки.
	var length: float = TAU * SkyLife.RAIL_RADIUS
	var gap: float = fposmod(value - way + length * 0.5, length) - length * 0.5
	if absf(gap) > 1.5:
		way = value


# --- Модули: поле, залп, рельсотрон ---

func _get_foes(point: Vector3, reach: float) -> Array[Robot]:
	var foes: Array[Robot] = []
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if robot.health.is_alive() and robot.team != Team.BLUE and Vector2(robot.global_position.x - point.x, robot.global_position.z - point.z).length() < reach + robot.body_half_width:
			foes.append(robot)
	return foes


func _update_field(delta: float) -> void:
	_field_time -= delta
	if _field_time <= 0.0:
		_field_time = 0.5
		for robot: Robot in _get_foes(get_car_place(0), FIELD_RANGE):
			robot.chill(FIELD_SLOW if robot.is_head_deadly else lerpf(FIELD_SLOW, 1.0, 0.5), 0.8)


func _update_ring(delta: float) -> void:
	ring_wait -= delta
	if ring_wait > 0.0:
		return
	var foes: Array[Robot] = _get_foes(get_car_place(0), RING_RANGE)
	if foes.is_empty():
		ring_wait = 0.5
		return
	ring_wait = RING_INTERVAL
	for robot: Robot in foes:
		Robot.hurt_from(Robot.Hurt.TRAIN, robot, RING_DAMAGE)
	_show_ring.rpc(way)


func _update_lance(delta: float) -> void:
	_lance_time -= delta
	if _lance_time > 0.0:
		return
	var from: Vector3 = get_car_place(0) + Vector3.UP * 4.5
	var victim: Robot = _find_victim(from, LANCE_RANGE, true)
	if victim == null:
		_lance_time = 0.5
		return
	_lance_time = LANCE_INTERVAL
	var to: Vector3 = victim.global_position + Vector3.UP * victim.aim_height
	var line: Vector3 = (to - from).normalized()
	var end: Vector3 = from + line * (from.distance_to(to) + 40.0)
	Robot.hurt_from(Robot.Hurt.TRAIN, victim, LANCE_DAMAGE)
	var count: int = 1
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if count >= LANCE_LIMIT or robot == victim or not robot.health.is_alive() or robot.team == Team.BLUE:
			continue
		var at: Vector3 = robot.global_position + Vector3.UP * robot.aim_height
		var along: float = clampf((at - from).dot(line), 0.0, from.distance_to(end))
		if at.distance_to(from + line * along) < LANCE_WIDTH + robot.body_half_width:
			count += 1
			Robot.hurt_from(Robot.Hurt.TRAIN, robot, LANCE_DAMAGE / 2)
	_show_lance.rpc(end)


@rpc("authority", "call_local", "reliable")
func _show_ring(at_way: float) -> void:
	ring_wait = RING_INTERVAL
	if Network.mode == Network.Mode.SERVER:
		return
	var angle: float = at_way / SkyLife.RAIL_RADIUS
	var ground := Vector3(cos(angle), 0.0, sin(angle)) * SkyLife.RAIL_RADIUS + Vector3.UP * 0.3
	BossArrival.send_ring(self, ground, RING_RANGE * 2.0, BEAM_COLOR, 0.7)
	BossArrival.send_ring(self, ground + Vector3.UP * SkyLife.RAIL_HEIGHT, RING_RANGE, BEAM_COLOR, 0.5)
	for i in mini(GUN_CARS.size(), 9):
		Blast.burst(self, get_car_place(GUN_CARS[i]) + Vector3.UP * 4.0, 0.8, Blast.Look.PLASMA)
	CameraShake.add(get_viewport().get_camera_3d(), ground, 1.0)
	_play(get_car_place(0), 0.55)


@rpc("authority", "call_local", "reliable")
func _show_lance(end: Vector3) -> void:
	lance_wait = LANCE_INTERVAL
	if Network.mode == Network.Mode.SERVER:
		return
	var from: Vector3 = get_car_place(0) + Vector3.UP * 4.5
	_add_beam(from, end, 0.5, 0.7)
	_add_beam(from, end, 0.16, 1.1)
	Blast.burst(self, from, 1.6, Blast.Look.PLASMA)
	Blast.burst(self, end, 2.0, Blast.Look.PLASMA)
	CameraShake.add(get_viewport().get_camera_3d(), from, 1.4)
	_play(from, 0.5)


# --- Наводчик ---

## Сесть за пушки или выйти. Решает ведущий бой.
func request_seat(wish: bool) -> void:
	if Network.is_host():
		_take_seat(multiplayer.get_unique_id(), wish)
	else:
		_ask_seat.rpc_id(1, wish)


@rpc("any_peer", "call_remote", "reliable")
func _ask_seat(wish: bool) -> void:
	if Network.is_host():
		_take_seat(multiplayer.get_remote_sender_id(), wish)


func _take_seat(peer: int, wish: bool) -> void:
	if wish and (rank <= 0 or gunner != 0):
		return
	if not wish and gunner != peer:
		return
	_drive = 1.0
	_set_gunner.rpc(peer if wish else 0)


@rpc("authority", "call_local", "reliable")
func _set_gunner(peer: int) -> void:
	gunner = peer
	get_tree().call_group(TrainSeat.GROUP, "gunner_changed")


## Наводчик пропал из сети: место свободно.
func _check_gunner() -> void:
	if gunner != 0 and gunner != multiplayer.get_unique_id() and not gunner in multiplayer.get_peers():
		_drive = 1.0
		_set_gunner.rpc(0)


## Ход поезда: минус один — назад, ноль — стоп, два — вдвое быстрее.
func request_drive(value: float) -> void:
	if Network.is_host():
		_take_drive(multiplayer.get_unique_id(), value)
	else:
		_ask_drive.rpc_id(1, value)


@rpc("any_peer", "call_remote", "reliable")
func _ask_drive(value: float) -> void:
	if Network.is_host():
		_take_drive(multiplayer.get_remote_sender_id(), value)


func _take_drive(peer: int, value: float) -> void:
	if peer == gunner and is_finite(value):
		_drive = clampf(value, DRIVE_LOW, DRIVE_HIGH)


## Выстрел наводчика в эту точку.
func request_fire(point: Vector3) -> void:
	if Network.is_host():
		_take_fire(multiplayer.get_unique_id(), point)
	else:
		_ask_fire.rpc_id(1, point)


@rpc("any_peer", "call_remote", "reliable")
func _ask_fire(point: Vector3) -> void:
	if Network.is_host():
		_take_fire(multiplayer.get_remote_sender_id(), point)


func _take_fire(peer: int, point: Vector3) -> void:
	# Запас в 0,15 с: игрок считает срок сам и может прийти чуть раньше.
	if peer != gunner or rank <= 0 or halt_time > 0.0 or shot_wait > 0.15 or not point.is_finite():
		return
	var from: Vector3 = get_car_place(0)
	if point.distance_to(from) > SHOT_RANGE + 20.0:
		return
	shot_wait = SHOT_INTERVAL
	for robot: Robot in _get_foes(point, SHOT_RADIUS):
		if absf(robot.global_position.y + robot.aim_height - point.y) < SHOT_RADIUS + robot.aim_height:
			var far: float = robot.global_position.distance_to(point)
			var damage: int = SHOT_DAMAGE[get_part("train_shot")]
			robot.take_damage(damage if far < SHOT_RADIUS * 0.5 else damage / 2)
	_show_cannon.rpc(point, true)


func _play(from: Vector3, pitch: float) -> void:
	if _sound == null:
		_sound = AudioStreamPlayer3D.new()
		_sound.stream = CANNON_SOUND
		_sound.bus = &"SFX"
		_sound.unit_size = 40.0
		_sound.max_distance = 320.0
		add_child(_sound)
	_sound.pitch_scale = pitch
	_sound.global_position = from
	_sound.play()


# --- Вид ---

@rpc("authority", "call_local", "unreliable")
func _show_shot(gun: int, point: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER or gun >= _turrets.size():
		return
	var turret: Node3D = _turrets[gun]
	if not turret.is_inside_tree():
		return
	var from: Vector3 = turret.global_position + Vector3.UP * 0.5
	# Враг прямо под вагоном: поворачивать башню некуда.
	if Vector2(point.x - from.x, point.z - from.z).length() > 0.5:
		turret.look_at(Vector3(point.x, turret.global_position.y, point.z), Vector3.UP)
	_add_beam(from, point, 0.05, 0.1)
	Impact.burst(get_tree(), point, (from - point).normalized(), 1.0)


@rpc("authority", "call_local", "reliable")
func _show_cannon(point: Vector3, is_manual: bool) -> void:
	# Срок наводчика сам наводчик уже считает: остальным он нужен для показа.
	if is_manual and gunner != multiplayer.get_unique_id():
		shot_wait = SHOT_INTERVAL
	if Network.mode == Network.Mode.SERVER:
		return
	var from: Vector3 = get_car_place(0) + Vector3.UP * 4.5
	_add_beam(from, point, 0.22, 0.4)
	Blast.burst(self, from, 1.2)
	Blast.burst(self, point + Vector3.UP * 0.5, 3.0, Blast.Look.PLASMA)
	GroundMarks.add_crater(self, point, CANNON_RADIUS * 0.45)
	CameraShake.add(get_viewport().get_camera_3d(), point, 1.2)
	_play(from, 0.75)


func _add_beam(from: Vector3, to: Vector3, width: float, time: float) -> void:
	if _beam_look == null:
		_beam_look = StandardMaterial3D.new()
		_beam_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beam_look.albedo_color = BEAM_COLOR
		_beam_look.emission_enabled = true
		_beam_look.emission = BEAM_COLOR
		_beam_look.emission_energy_multiplier = 5.0
		_beam_look.set_meta(Toaster.KEEP, true)
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, width, 1.0)
	box.material = _beam_look
	beam.mesh = box
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(beam)
	var length: float = from.distance_to(to)
	if length < 0.5:
		beam.queue_free()
		return
	beam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT).scaled(Vector3(1, 1, length)), (from + to) * 0.5)
	var tween: Tween = beam.create_tween()
	tween.tween_property(beam, "scale:x", 0.05, time)
	tween.parallel().tween_property(beam, "scale:y", 0.05, time)
	tween.tween_callback(beam.queue_free)


## Башни стоят на крышах вагонов и едут вместе с ними.
func _show_turrets() -> void:
	var sky: SkyLife = get_parent().get_parent().get_node_or_null("SkyLife") as SkyLife
	if sky == null:
		return
	var cars: Array[Node3D] = sky.get_cars()
	var guns: int = get_gun_count()
	while _turrets.size() > guns:
		_turrets.pop_back().queue_free()
	while _turrets.size() < guns:
		var car: Node3D = cars[GUN_CARS[_turrets.size()]] if GUN_CARS[_turrets.size()] < cars.size() else null
		if car == null:
			return
		var top: float = (car as MeshInstance3D).get_aabb().end.y if car is MeshInstance3D else 4.0
		var turret: Node3D = _make_turret()
		car.add_child(turret)
		turret.position = Vector3(0.0, top, 0.0)
		_turrets.append(turret)


func _make_turret() -> Node3D:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.17, 0.19)
	metal.metallic = 0.7
	metal.roughness = 0.45
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = BEAM_COLOR
	glow.emission_energy_multiplier = 3.0
	var turret := Node3D.new()
	var base := MeshInstance3D.new()
	var drum := CylinderMesh.new()
	drum.top_radius = 0.75
	drum.bottom_radius = 0.95
	drum.height = 0.6
	drum.material = metal
	base.mesh = drum
	base.position.y = 0.3
	turret.add_child(base)
	var head := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = Vector3(1.1, 0.6, 1.5)
	block.material = metal
	head.mesh = block
	head.position = Vector3(0.0, 0.85, 0.1)
	turret.add_child(head)
	for side: float in [-0.28, 0.28]:
		var barrel := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.09
		tube.bottom_radius = 0.11
		tube.height = 2.0
		tube.material = metal
		barrel.mesh = tube
		barrel.rotation.x = PI * 0.5
		barrel.position = Vector3(side, 0.85, -1.5)
		turret.add_child(barrel)
		var tip := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = 0.13
		ring.bottom_radius = 0.13
		ring.height = 0.16
		ring.material = glow
		tip.mesh = ring
		tip.rotation.x = PI * 0.5
		tip.position = Vector3(side, 0.85, -2.45)
		turret.add_child(tip)
	return turret
