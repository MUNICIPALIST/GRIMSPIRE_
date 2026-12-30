class_name CoreGuard
extends Node3D
## Защита реактора: энергощит, стражи и отталкивающая волна.
## Покупают в магазине (B), одна на всю команду. Решает сервер, у игроков —
## картинка и числа для экрана.

## Изменилась ступень защиты или запас щита.
signal changed
## Включился аварийный купол.
signal stood

const PRICES: Dictionary[String, Array] = {
	"shield": [150, 220, 320, 450, 620],
	"guards": [180, 250, 350],
	"wave": [160, 260],
	"train": [500],
	"train_guns": [400, 700, 1000],
	"train_ring": [900],
	"train_field": [700],
	"train_lance": [1400],
	"train_shot": [250, 350, 400],
	"ally_drone": [280, 330, 400, 480],
	"ally_tank": [450, 650],
	"ally_heli": [600, 850],
	"ally_medic": [300, 400],
	"ally_power": [300, 500, 800, 1200, 1700, 2300],
}
const TITLES: Dictionary[String, String] = {
	"shield": "Щит реактора", "guards": "Стражи", "wave": "Импульс реактора", "train": "Бронепоезд",
	"train_guns": "Бортовые пушки", "train_ring": "Круговой залп", "train_field": "Тормозящее поле",
	"train_lance": "Рельсотрон", "train_shot": "Снаряды главного калибра",
	"ally_drone": "Летающая турель", "ally_tank": "Танк-страж", "ally_heli": "Вертолёт прикрытия",
	"ally_medic": "Ремонтный дрон", "ally_power": "Выучка отряда",
}
const HINTS: Dictionary[String, String] = {
	"shield": "Купол над базой держит заряды и удары: 80, 160, 280, 450, 700 урона. Через 6 секунд тишины заряжается сам.",
	"guards": "Шары летают вокруг базы и сами стреляют по врагам до 22 м. Каждая ступень: ещё один страж, и все сильнее.",
	"wave": "Когда враги подошли вплотную, база бьёт волной: ранит, отбрасывает и замедляет.",
	"train": "Поезд на эстакаде встаёт в строй: главный калибр на локомотиве сам бьёт самого крепкого врага до 130 м от рельсов. Клавиша J — сесть за главный калибр и вести поезд самому. Остальное ставь сам, в любом порядке: бортовые пушки, залп, поле, рельсотрон.",
	"train_guns": "Автоматические пушки на вагонах бронепоезда: 3, 6 и 9 стволов, бьют врагов до 75 м от рельсов. Каждая ступень ещё и сильнее.",
	"train_ring": "Раз в 16 секунд все вагоны бронепоезда дают залп по кругу: 70 урона каждому врагу ближе 62 м.",
	"train_field": "Поле вокруг локомотива тормозит врагов ближе 48 м. Великанов — слабее.",
	"train_lance": "Рельсотрон бронепоезда раз в 11 секунд бьёт по самому крепкому врагу до 230 м и прошивает всех на линии.",
	"train_shot": "Выстрел наводчика бронепоезда (клавиша J) сильнее: 70, 100 и 135 урона вместо 45. На автоматический огонь не влияет.",
	"ally_drone": "Сама кружит над врагами и бьёт из двух стволов, летающих сбивает в первую очередь. До четырёх сразу. Сбитая вернётся через 30 секунд. Приказы отряду: Y — в атаку, U — к базе, I — за мной.",
	"ally_tank": "Сам едет к врагам, стреляет разрывными и прикрывает бронёй. До двух сразу. Подбитый вернётся через 30 секунд.",
	"ally_heli": "Держится над боем: пулемёт и залпы самонаводящихся ракет, сначала по великанам. До двух сразу.",
	"ally_medic": "Летит к самому побитому и чинит: башни, отряд, технику. Лечит и героев. До двух сразу.",
	"ally_power": "Весь отряд сильнее: каждая ступень прибавляет 45% урона и 40% прочности.",
}
const SHIELD_POWER: Array[int] = [0, 80, 160, 280, 450, 700]
const SHIELD_RADIUS: float = 8.0
const SHIELD_WAIT: float = 6.0
## За сколько секунд пустой щит заряжается полностью.
const SHIELD_FILL_TIME: float = 14.0
const GUARD_DAMAGE: Array[int] = [0, 3, 5, 8]
const GUARD_RANGE: float = 22.0
const GUARD_INTERVAL: float = 0.55
const PULSE_DAMAGE: Array[int] = [0, 12, 26]
const PULSE_COOLDOWN: Array[float] = [0.0, 12.0, 8.0]
const PULSE_RADIUS: float = 10.0
## Волна ждёт, пока кто-то подойдёт так близко к краю базы.
const PULSE_TRIGGER: float = 2.5
## «Последний рубеж»: на этой доле здоровья база один раз за волну сама закрывается куполом.
## Без него она гибла за секунды после того, как лопнул щит, и ответить было нечем.
const STAND_SHARE: float = 0.35
const STAND_TIME: float = 12.0
const STAND_RADIUS: float = 26.0
const STAND_DAMAGE: int = 90
const STAND_COLOR := Color(1.0, 0.38, 0.05)
const ALARM: AudioStream = preload("res://assets/audio/alarm.wav")
const ORBIT: float = 5.2
const ORBIT_HEIGHT: float = 5.5
const WAVE: PackedScene = preload("res://scenes/player/ability_wave.tscn")

var levels: Dictionary[String, int] = {
	"shield": 0, "guards": 0, "wave": 0, "train": 0,
	"train_guns": 0, "train_ring": 0, "train_field": 0, "train_lance": 0, "train_shot": 0,
	"ally_drone": 0, "ally_tank": 0, "ally_heli": 0, "ally_medic": 0, "ally_power": 0,
}
var dome: EnergyDome
## Есть ли аварийный купол в запасе и сколько секунд ещё держится включённый.
var stand_ready: bool = true
var stand_left: float = 0.0
## На каком здоровье он включится. База, начавшая волну побитой, не тратит его на первый же укус.
var _stand_line: int = -1
var _stand_dome: EnergyDome

## Дальше от середины, чем стены базы: база растёт, и защита вместе с ней.
var _orbit: float = ORBIT
var _core: Structure
var _orbs: Array[Node3D] = []
var _quiet_time: float = 0.0
var _charge: float = 0.0
var _guard_time: float = 0.0
var _pulse_time: float = 0.0
var _pulse_check: float = 0.0
var _sent_power: int = 0
var _send_time: float = 0.0


func _ready() -> void:
	name = "Guard"
	_core = get_parent()
	dome = EnergyDome.new()
	dome.name = "Dome"
	dome.radius = SHIELD_RADIUS
	dome.team = _core.team
	dome.color = Color(1.0, 0.45, 0.2) if _core.team == Team.RED else Team.COLORS[_core.team]
	# Единица, а не ноль: ноль значит «держит всё», а щита ещё нет.
	dome.max_power = 1
	add_child(dome)


## База стала шире или выше: купол и стражи раздвигаются.
func fit(radius: float, top: float) -> void:
	_orbit = maxf(ORBIT, radius + 1.8)
	dome.cover(maxf(SHIELD_RADIUS, radius + 4.0), top)


static func get_price(item: String, owned: int) -> int:
	return PRICES[item][owned] if owned < PRICES[item].size() else -1


## Щит принимает удар на себя. Возвращает урон, который дошёл до базы.
func absorb(amount: int) -> int:
	if stand_left > 0.0:
		return 0
	return dome.absorb(amount) if dome.is_up() else amount


## Удар опускает базу ниже черты: включаем аварийный купол, и дальше черты удар не проходит.
func brace(amount: int) -> int:
	var line: int = ceili(_core.health.maximum * STAND_SHARE)
	if _stand_line >= 0:
		line = mini(line, _stand_line)
	if amount <= 0 or not stand_ready or not has_stand() or _core.health.current - amount > line:
		return amount
	_start_stand.rpc()
	return clampi(_core.health.current - line, 0, amount)


## В «базах» купола нет: там две стороны, и каждая спасалась бы за счёт другой.
static func has_stand() -> bool:
	return not Network.is_bases


@rpc("authority", "call_local", "reliable")
func _start_stand() -> void:
	stand_ready = false
	stand_left = STAND_TIME
	_raise_stand()
	for robot: Robot in _find_foes(STAND_RADIUS):
		robot.chill(0.4, 5.0)
		if Network.is_host():
			robot.knock_back(global_position)
			Robot.hurt_from(Robot.Hurt.BASE, robot, STAND_DAMAGE)
	stood.emit()
	changed.emit()
	if Network.mode == Network.Mode.SERVER:
		return
	var wave: AbilityWave = WAVE.instantiate()
	add_child(wave)
	wave.play(global_position, STAND_COLOR, STAND_RADIUS)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.9)
	var alarm := AudioStreamPlayer.new()
	alarm.stream = ALARM
	alarm.bus = &"SFX"
	alarm.volume_db = -12.0
	alarm.finished.connect(alarm.queue_free)
	add_child(alarm)
	alarm.play()
	get_tree().call_group("hud", "show_big", "ПОСЛЕДНИЙ РУБЕЖ! Купол держится 12 секунд")


## Купол снова в запасе: новая волна или покупка.
@rpc("authority", "call_local", "reliable")
func refill_stand() -> void:
	stand_ready = true
	_stand_line = ceili(_core.health.current * 0.5)
	changed.emit()


## Новый бой: прежний купол гаснет у всех.
@rpc("authority", "call_local", "reliable")
func _reset_stand() -> void:
	stand_left = 0.0
	if is_instance_valid(_stand_dome):
		_stand_dome.queue_free()
	refill_stand()
	_stand_line = -1


## Сам купол, на столько секунд, сколько осталось: вошедший посреди волны видит его тоже.
func _raise_stand() -> void:
	if is_instance_valid(_stand_dome):
		_stand_dome.queue_free()
	_stand_dome = EnergyDome.new()
	_stand_dome.name = "StandDome"
	_stand_dome.team = _core.team
	_stand_dome.color = STAND_COLOR
	_stand_dome.life_time = stand_left
	add_child(_stand_dome)
	var edge: float = maxf(SHIELD_RADIUS, _core.radius + 4.0) + 1.5
	_stand_dome.cover(edge, _core.town.get_top() + 1.5 if _core.town else edge)


func get_shield_text() -> String:
	if stand_left > 0.0:
		return "     Купол: %d с" % ceili(stand_left)
	return "     Щит: %d" % dome.power if levels.shield > 0 else ""


## Новая ступень. У всех сразу.
@rpc("authority", "call_local", "reliable")
func set_level(item: String, level: int) -> void:
	levels[item] = level
	match item:
		"shield":
			dome.max_power = maxi(SHIELD_POWER[level], 1)
			dome.power = SHIELD_POWER[level]
		"guards":
			_show_orbs(level)
		_:
			if item.begins_with("train"):
				get_tree().call_group(ArmoredTrain.GROUP, "set_part", item, level)
			elif item.begins_with("ally_"):
				get_tree().call_group(Allies.GROUP, "set_part", item, level)
	changed.emit()


## Для новичка: ступени и запас щита.
func describe() -> Array:
	return [levels, dome.power, stand_ready, stand_left]


func restore(data: Array) -> void:
	var saved: Dictionary = upgrade_train(data[0])
	for item: String in saved:
		if levels.has(item):
			set_level(item, clampi(int(saved[item]), 0, PRICES[item].size()))
	dome.power = data[1]
	stand_ready = data[2] if data.size() > 2 else true
	var left: float = data[3] if data.size() > 3 else 0.0
	if left > 0.0 and Network.is_online():
		stand_left = left
		# Размер базы приходит следом, купол ставим по нему.
		_raise_stand.call_deferred()
	elif left > 0.0:
		# Вышли из боя посреди купола: он ещё не истрачен.
		stand_ready = true
	changed.emit()


## Старый бой: поезд был одной покупкой из пяти ступеней. Раздаём её по модулям.
static func upgrade_train(saved: Dictionary) -> Dictionary:
	var old: int = int(saved.get("train", 0))
	if old < 1 or saved.has("train_guns"):
		return saved
	var fresh: Dictionary = saved.duplicate()
	fresh["train"] = 1
	fresh["train_guns"] = mini(old, 3)
	fresh["train_ring"] = int(old >= 4)
	fresh["train_field"] = int(old >= 4)
	fresh["train_lance"] = int(old >= 5)
	fresh["train_shot"] = clampi(old - 2, 0, 3) if old > 2 else 1
	return fresh


func reset() -> void:
	for item: String in levels:
		set_level.rpc(item, 0)
	_reset_stand.rpc()


func _process(_delta: float) -> void:
	var time: float = Time.get_ticks_msec() * 0.001
	for i in _orbs.size():
		var angle: float = time * 0.8 + TAU * i / _orbs.size()
		_orbs[i].position = Vector3(cos(angle) * _orbit, ORBIT_HEIGHT + sin(time * 1.6 + i * 2.0) * 0.4, sin(angle) * _orbit)
		_orbs[i].rotation.y = -angle


func _physics_process(delta: float) -> void:
	if stand_left > 0.0:
		var second: int = ceili(stand_left)
		stand_left = maxf(stand_left - delta, 0.0)
		if ceili(stand_left) != second:
			changed.emit()
	if not Network.is_host():
		return
	_charge_shield(delta)
	if not _core.health.is_alive():
		return
	_guard_time -= delta
	if levels.guards > 0 and _guard_time <= 0.0:
		_guard_time = GUARD_INTERVAL
		_shoot_guards()
	_pulse_time -= delta
	# Готовый импульс проверяет врагов раз в четверть секунды, а не каждый шаг.
	_pulse_check -= delta
	if levels.wave > 0 and _pulse_time <= 0.0 and _pulse_check <= 0.0:
		_pulse_check = 0.25
	else:
		return
	if _find_foes(_core.radius + PULSE_TRIGGER).size() > 0:
		_pulse_time = PULSE_COOLDOWN[levels.wave]
		_strike_pulse.rpc()


func _charge_shield(delta: float) -> void:
	_quiet_time += delta
	if dome.power < _sent_power:
		_quiet_time = 0.0
	if levels.shield > 0 and _quiet_time > SHIELD_WAIT and dome.power < dome.max_power:
		_charge += dome.max_power / SHIELD_FILL_TIME * delta
		dome.power += floori(_charge)
		_charge -= floori(_charge)
	_send_time -= delta
	if dome.power != _sent_power and _send_time <= 0.0:
		_send_time = 0.15
		_sent_power = dome.power
		changed.emit()
		if Network.is_online():
			_set_power.rpc(dome.power)


@rpc("authority", "call_remote", "reliable")
func _set_power(power: int) -> void:
	dome.power = power
	changed.emit()


## Живые враги не дальше radius от середины базы, ближние первыми.
func _find_foes(radius: float) -> Array[Robot]:
	var foes: Array[Robot] = []
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if robot.team != _core.team and robot.health.is_alive() and _get_flat_distance(robot) < radius:
			foes.append(robot)
	foes.sort_custom(func(a: Robot, b: Robot) -> bool: return _get_flat_distance(a) < _get_flat_distance(b))
	return foes


func _get_flat_distance(robot: Robot) -> float:
	return Vector2(robot.global_position.x, robot.global_position.z).distance_to(Vector2(global_position.x, global_position.z))


func _shoot_guards() -> void:
	var points: PackedVector3Array = []
	var from: Vector3 = global_position + Vector3.UP * (ORBIT_HEIGHT + 1.0)
	for robot: Robot in _find_foes(GUARD_RANGE):
		if points.size() == levels.guards:
			break
		var wall := PhysicsRayQueryParameters3D.create(from, robot.get_aim_point(), 1, [_core.get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(wall):
			continue
		points.append(robot.get_aim_point())
		Robot.hurt_from(Robot.Hurt.BASE, robot, GUARD_DAMAGE[levels.guards])
	if points:
		_show_shots.rpc(points)


@rpc("authority", "call_local", "unreliable")
func _show_shots(points: PackedVector3Array) -> void:
	for i in mini(points.size(), _orbs.size()):
		Lightning.strike(self, _orbs[i].global_position, points[i], dome.color)


@rpc("authority", "call_local", "reliable")
func _strike_pulse() -> void:
	if Network.mode != Network.Mode.SERVER:
		var wave: AbilityWave = WAVE.instantiate()
		add_child(wave)
		wave.play(global_position, dome.color, PULSE_RADIUS)
		CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.5)
	for robot: Robot in _find_foes(PULSE_RADIUS + _core.radius - 3.4):
		robot.chill(0.4, 3.0)
		if Network.is_host():
			robot.knock_back(global_position)
			Robot.hurt_from(Robot.Hurt.BASE, robot, PULSE_DAMAGE[levels.wave])


func _show_orbs(count: int) -> void:
	for orb: Node3D in _orbs:
		orb.queue_free()
	_orbs.clear()
	if Network.mode == Network.Mode.SERVER:
		return
	for i in count:
		var orb: Node3D = create_orb(dome.color)
		add_child(orb)
		_orbs.append(orb)


## Страж: светящийся шар в кольце. Его же показывает магазин.
static func create_orb(color: Color) -> Node3D:
	var orb := Node3D.new()
	var light := StandardMaterial3D.new()
	light.emission_enabled = true
	light.emission = color
	light.emission_energy_multiplier = 3.0
	light.albedo_color = color
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.75, 0.8, 0.86)
	metal.metallic = 0.8
	metal.roughness = 0.35
	var ball := SphereMesh.new()
	ball.radius = 0.24
	ball.height = 0.48
	var ring := TorusMesh.new()
	ring.inner_radius = 0.33
	ring.outer_radius = 0.45
	ring.rings = 32
	for part: Array in [[ball, light, Vector3.ZERO], [ring, metal, Vector3.ZERO], [ring, metal, Vector3(PI * 0.5, 0.0, 0.0)]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = part[0]
		mesh.material_override = part[1]
		mesh.rotation = part[2]
		mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		orb.add_child(mesh)
	orb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return orb
