class_name Turret
extends Structure
## Башня. Сама ищет цель и стреляет, а игрок может «вселиться» в неё
## и целиться мышью. Здесь только механика: кого выбрать и когда стрелять.
## Всё, что движется и светится, живёт в TurretModel.

enum Kind {
	GUN, ## Пулемёт: стреляет часто, бьёт слабо. Хорош против толпы и дронов.
	RAIL, ## Рельса: долго заряжается, пробивает всех на линии.
	MORTAR, ## Мортира: взрыв по площади, но дронов не достаёт.
	CRYO, ## Крио: замораживает всех вокруг, почти не ранит.
	LASER, ## Лазер: непрерывный луч, который разогревается на одной цели.
	TESLA, ## Тесла: молния перескакивает с врага на врага.
	ROCKET, ## Ракеты: сами догоняют цель, летающих тоже.
	DOOM, ## Аннигилятор: редкий луч, который прошивает стены и всех на линии.
	STORM, ## Громовержец: молнии с неба сразу по многим, летающих тоже.
	ORBITAL, ## Орбитальный маяк: наводит удар с орбиты по толпе далеко от себя.
}

## Откуда смотрит тот, кто сел за супер-башню: они выше обычных и закрывали бы обзор.
const SEATS: Dictionary[Kind, Vector3] = {
	Kind.DOOM: Vector3(0, 1.55, 2.0), Kind.STORM: Vector3(0, 3.1, 1.6), Kind.ORBITAL: Vector3(0, 3.1, 1.6),
}
## Супер-башни: дорогие, строятся при сильной базе, путей на третьем уровне у них нет.
const SUPER: Array[Kind] = [Kind.DOOM, Kind.STORM, Kind.ORBITAL]

const NAMES: Dictionary[Kind, String] = {
	Kind.GUN: "Пулемёт", Kind.RAIL: "Рельса", Kind.MORTAR: "Мортира", Kind.CRYO: "Крио",
	Kind.LASER: "Лазер", Kind.TESLA: "Тесла", Kind.ROCKET: "Ракетница",
	Kind.DOOM: "Аннигилятор", Kind.STORM: "Громовержец", Kind.ORBITAL: "Орбитальный маяк",
}
const HINTS: Dictionary[Kind, String] = {
	Kind.GUN: "толпа и дроны", Kind.RAIL: "пробивает насквозь",
	Kind.MORTAR: "взрыв, не бьёт дронов", Kind.CRYO: "замедляет всех рядом",
	Kind.LASER: "прожигает великанов", Kind.TESLA: "молния по толпе", Kind.ROCKET: "догоняет цель, бьёт далеко",
	Kind.DOOM: "луч сквозь стены и всех на линии", Kind.STORM: "молнии с неба по десятку врагов", Kind.ORBITAL: "удар с орбиты по толпе вдали",
}
const COSTS: Dictionary[Kind, int] = {Kind.GUN: 100, Kind.RAIL: 175, Kind.MORTAR: 200, Kind.CRYO: 125, Kind.LASER: 260, Kind.TESLA: 220, Kind.ROCKET: 320, Kind.DOOM: 900, Kind.STORM: 800, Kind.ORBITAL: 1200}
## С какого уровня базы башню можно строить.
const BASE_LEVELS: Dictionary[Kind, int] = {Kind.TESLA: 2, Kind.ROCKET: 2, Kind.LASER: 3, Kind.STORM: 3, Kind.DOOM: 4, Kind.ORBITAL: 5}
const DAMAGE: Dictionary[Kind, int] = {Kind.GUN: 1, Kind.RAIL: 8, Kind.MORTAR: 5, Kind.CRYO: 1, Kind.LASER: 1, Kind.TESLA: 3, Kind.ROCKET: 5, Kind.DOOM: 60, Kind.STORM: 9, Kind.ORBITAL: 70}
const INTERVAL: Dictionary[Kind, float] = {Kind.GUN: 0.35, Kind.RAIL: 2.6, Kind.MORTAR: 3.0, Kind.CRYO: 0.8, Kind.LASER: 0.2, Kind.TESLA: 1.2, Kind.ROCKET: 2.8, Kind.DOOM: 5.0, Kind.STORM: 1.4, Kind.ORBITAL: 12.0}
const RANGE: Dictionary[Kind, float] = {Kind.GUN: 18.0, Kind.RAIL: 32.0, Kind.MORTAR: 28.0, Kind.CRYO: 10.0, Kind.LASER: 24.0, Kind.TESLA: 13.0, Kind.ROCKET: 38.0, Kind.DOOM: 50.0, Kind.STORM: 26.0, Kind.ORBITAL: 80.0}
## Три уровня доступны сразу, четвёртый и пятый открывает уровень базы.
const FREE_LEVELS: int = 3
const MAX_LEVEL: int = 5
## Во сколько раз быстрее стреляет башня каждого уровня.
const LEVEL_SPEED: Array[float] = [1.0, 1.45, 2.1, 2.7, 3.4]
const BASE_HEALTH: int = 30
## Каждый уровень прибавляет такую долю прочности.
const LEVEL_HEALTH: float = 0.25
## Лазер разогревается за столько секунд и тогда бьёт во столько раз сильнее.
const HEAT_TIME: float = 3.0
const HEAT_POWER: float = 3.0
## Молния перескакивает не дальше этого, у башни первого уровня — четыре раза.
const TESLA_JUMP: float = 7.0
const TESLA_TARGETS: int = 4
const TESLA_COLOR := Color(0.55, 0.75, 1.0)
const PRISM_COLOR := Color(1.0, 0.5, 0.25)
## Под управлением игрока башня стреляет быстрее: есть смысл вселяться.
const MANUAL_SPEED: float = 1.6
const TURN_SPEED: float = 6.0
const MIN_PITCH: float = -40.0
const MAX_PITCH: float = 60.0
## Доля потраченных кредитов, которую возвращает продажа.
const REFUND: float = 0.6
## Ближе мортира не стреляет: снаряд летит по дуге.
const MORTAR_MIN_RANGE: float = 6.0
const CHILL_TIME: float = 1.3
## Аннигилятор: длина и полуширина луча, круг взрыва в конце.
const DOOM_LENGTH: float = 70.0
const DOOM_WIDTH: float = 2.4
## Громовержец: сколько врагов бьёт сразу на первом уровне.
const STORM_TARGETS: int = 6
const STORM_COLOR := Color(0.75, 0.6, 1.0)
## Орбитальный маяк: круг удара и сколько секунд луч идёт до земли.
const ORBITAL_RADIUS: float = 9.0
const ORBITAL_DELAY: float = 1.3
const SOUNDS: Dictionary[Kind, AudioStream] = {
	Kind.GUN: preload("res://assets/audio/turret_gun.wav"), Kind.RAIL: preload("res://assets/audio/turret_rail.wav"),
	Kind.MORTAR: preload("res://assets/audio/turret_mortar.wav"), Kind.CRYO: preload("res://assets/audio/turret_cryo.wav"),
	Kind.LASER: preload("res://assets/audio/turret_laser.wav"), Kind.TESLA: preload("res://assets/audio/turret_tesla.wav"),
	Kind.ROCKET: preload("res://assets/audio/turret_rocket.wav"),
	Kind.DOOM: preload("res://assets/audio/base_cannon.wav"), Kind.STORM: preload("res://assets/audio/turret_tesla.wav"),
	Kind.ORBITAL: preload("res://assets/audio/orbital_charge.wav"),
}
const VOLUMES: Dictionary[Kind, float] = {Kind.GUN: -13.0, Kind.RAIL: -7.0, Kind.MORTAR: -7.0, Kind.CRYO: -15.0, Kind.LASER: -14.0, Kind.TESLA: -10.0, Kind.ROCKET: -8.0, Kind.DOOM: -4.0, Kind.STORM: -7.0, Kind.ORBITAL: -6.0}
const LASER_BEAM: PackedScene = preload("res://scenes/weapons/laser_beam.tscn")
const RAIL_BEAM: Material = preload("res://scenes/defense/rail_beam.tres")
const TRACER: Material = preload("res://scenes/defense/tracer.tres")
## Стены (слой 1) и точные хитбоксы роботов (слой 3).
const HIT_LAYERS: int = 1 | 4
const HERO_LAYER: int = 8
## Урон по чужому герою: у него мало здоровья, поэтому бьём слабее.
const HERO_DAMAGE: Dictionary[Kind, int] = {Kind.GUN: 1, Kind.RAIL: 4, Kind.MORTAR: 2, Kind.CRYO: 0, Kind.LASER: 1, Kind.TESLA: 1, Kind.ROCKET: 2, Kind.DOOM: 6, Kind.STORM: 2, Kind.ORBITAL: 6}
## Пушки вражеского аванпоста в обороне: урон по герою свой, ракет в залпе несколько.
const FOE_HERO_DAMAGE: Dictionary[Kind, int] = {Kind.MORTAR: 2, Kind.TESLA: 1, Kind.ROCKET: 1, Kind.STORM: 1}
const FOE_TITLE: String = "Аванпост врага"
## Насколько вражеский миномёт берёт упреждение: от полного герой не успевал бы уйти.
const FOE_LEAD: float = 0.6

## В метель башни видят хуже. Одно число на все башни.
static var range_factor: float = 1.0
## Электростанция запущена: башни стреляют быстрее.
static var speed_factor: float = 1.0

## Что башням каждой команды дают исследования базы, см. CoreTown.
static var boosts: Array[Dictionary] = [{}, {}, {}, {}]

## Форсаж с командного мостика: во сколько раз быстрее стреляют башни команды.
static var rushes: Array[float] = [1.0, 1.0, 1.0, 1.0]
## Общая цель, которую назначил командир: моб или null.
static var focuses: Array = [null, null, null, null]
static var _deck_mesh: Mesh
static var _deck_shape: Shape3D

## На сколько поднимается башня третьего уровня: под ней вырастает площадка,
## с которой герой стреляет из своего оружия.
const LIFT: float = 3.35
const DECK_HEIGHT: float = 2.88
const DECK_RADIUS: float = 2.6
const FOCUS_DAMAGE: float = 1.25
## Дальномер: отдельное улучшение башни, каждая ступень прибавляет столько дальности.
## С какого расстояния глушилка отключает супер-башню (то же число — Jammer.SUPER_RANGE).
const JAM_RANGE: float = 26.0
const REACH_STEP: float = 0.15
const REACH_PRICES: Array[int] = [70, 120, 190]

var kind: Kind = Kind.GUN
## Стоит в гнезде на стене базы: мобы до неё не достают, площадки у неё нет.
var is_mounted: bool = false
## Насколько поднята над своим основанием.
var lift: float = 0.0
## Своя башня базы: она стоит на крепости, её нельзя ни сломать, ни продать.
var is_fixed: bool = false
var level: int = 1
## Путь, выбранный на третьем уровне, см. TurretPaths. Минус один — ещё не выбран.
var path: int = -1
var spent: int = 0
## Сколько ступеней дальномера куплено.
var reach_rank: int = 0
## Башней управляет игрок за этим компьютером.
var is_manual: bool = false
## Номер игрока, который сел за башню. Ноль — стреляет сама.
var driver: int = 0

var _cooldown: float = 0.0
## Моб, а в режиме «Две базы» ещё и чужой герой.
var _target: CharacterBody3D
## Башни ищут цель не в один и тот же шаг: иначе сорок башен перебирают двести врагов разом.
var _search_time: float = randf() * 0.25
var _wait_for_trigger_release: bool = false
var _model: TurretModel
var _idle_time: float = randf() * 10.0
## Куда целится и стреляет ли товарищ, который сидит в этой башне.
var _driver_aim: Vector2 = Vector2.ZERO
var _driver_fires: bool = false
var _publish_time: float = 0.0
## Насколько разогрет лазер, от 0 до 1.
var _heat: float = 0.0
var _heat_target: Object
var _burn_count: int = 0
## Дробная часть урона переходит на следующий выстрел.
var _damage_rest: float = 0.0
## Башня оглушена глушителем и не стреляет.
var _stun_time: float = 0.0
## Супер-башню глушит вражеская глушилка рядом: молчит, пока ту не убьют.
var is_jammed: bool = false
var _jam_wait: float = 0.0

@onready var camera: Camera3D = $Aim/Camera
## Куда башня смотрит. Модель повторяет этот поворот.
@onready var _aim: Node3D = $Aim


## Дальность с учётом погоды.
func get_reach() -> float:
	return RANGE[kind] * range_factor * get_boost("reach") * get_trait("reach") * (1.0 + REACH_STEP * reach_rank)


## Число выбранного пути: множитель или количество.
func get_trait(id: String, usual: float = 1.0) -> float:
	return TurretPaths.get_value(kind, path, id, usual)


## Пушка вражеского аванпоста в обороне: стреляет по героям.
func is_foe() -> bool:
	return team != Team.BLUE and not Network.is_bases


func _get_hero_damage() -> int:
	return FOE_HERO_DAMAGE.get(kind, HERO_DAMAGE[kind]) if is_foe() else HERO_DAMAGE[kind]


func _get_hero_title() -> String:
	return FOE_TITLE if is_foe() else "Башня «%s»" % NAMES[kind]


## Во сколько раз исследование базы усиливает эту башню.
func get_boost(id: String) -> float:
	return boosts[team].get(id, 1.0)


func _ready() -> void:
	if not is_fixed:
		add_to_group("turrets")
	_model = TurretModel.new()
	add_child(_model)
	_model.setup(kind)
	_model.set_level(level)
	if kind in SEATS:
		$Aim/Camera.position = SEATS[kind]
	$ShotSound.stream = SOUNDS[kind]
	$ShotSound.volume_db = VOLUMES[kind]
	refresh_health()
	health.restore()
	if is_fixed:
		add_to_group("fixed_turrets")
		$Shape.disabled = true
		return
	$BuildSound.play()
	HealthBar.attach(self, health, 2.9, 1.8, Team.COLORS[team] if Network.is_bases else Color(0.35, 0.9, 1.0))
	if Network.is_bases:
		Team.add_ring(self, team, 1.5)
	health.changed.connect(func(current: int, maximum: int) -> void: _model.set_damaged(current < maximum * 0.5))


func _unhandled_input(event: InputEvent) -> void:
	if is_manual and event is InputEventMouseMotion:
		var turn: Vector2 = event.screen_relative * deg_to_rad(0.1) * GameSettings.mouse_speed
		_aim.rotation.y -= turn.x
		_aim.rotation.x = clampf(_aim.rotation.x - turn.y, deg_to_rad(MIN_PITCH), deg_to_rad(MAX_PITCH))


func _physics_process(delta: float) -> void:
	_stun_time -= delta
	if kind in SUPER:
		_jam_wait -= delta
		if _jam_wait <= 0.0:
			_jam_wait = 0.4
			is_jammed = _find_jammer()
	_model.is_stunned = _stun_time > 0.0 or is_jammed
	if _stun_time > 0.0 or is_jammed:
		_model.is_active = false
		return
	var interval: float = INTERVAL[kind] / LEVEL_SPEED[level - 1] / speed_factor / get_boost("fire") / get_trait("speed") / rushes[team] / (MANUAL_SPEED if driver != 0 else 1.0)
	_cooldown -= delta
	_heat = maxf(_heat - delta * 0.6, 0.0)
	var wants_fire: bool
	if is_manual:
		wants_fire = _control_by_player()
		_publish_aim(wants_fire, delta)
	elif driver != 0:
		wants_fire = _control_by_teammate(delta)
	else:
		wants_fire = _control_by_itself(delta)
	_model.is_active = wants_fire
	# Рельса копит заряд только тогда, когда есть в кого стрелять.
	_model.charge = clampf(1.0 - _cooldown / interval, 0.0, 1.0)
	_model.point(_aim.rotation.y, _get_barrel_pitch())
	if wants_fire and _cooldown <= 0.0 and _model.is_ready_to_fire():
		_cooldown = interval
		_fire()


func set_manual(value: bool) -> void:
	is_manual = value
	_driver_aim = Vector2(_aim.rotation.y, _aim.rotation.x)
	_wait_for_trigger_release = value
	camera.current = value
	if is_mounted and kind in [Kind.STORM, Kind.ORBITAL]:
		# В гнезде за спиной стоит вышка: садимся ближе, чтобы не смотреть изнутри неё.
		camera.position.z = 0.8
	_target = null


func get_upgrade_cost() -> int:
	return COSTS[kind] * level


func can_upgrade() -> bool:
	return level < get_max_level()


## Выше третьего уровня башню пускает только прокачанная база.
func get_max_level() -> int:
	return clampi(roundi(get_boost("base_level")), FREE_LEVELS, MAX_LEVEL)


## Прочность зависит от уровня башни и от исследования «Броня башен».
func refresh_health() -> void:
	var full: int = roundi(BASE_HEALTH * (1.0 + LEVEL_HEALTH * (level - 1)) * get_boost("armor"))
	var gain: int = full - health.maximum
	health.maximum = full
	if health.is_alive():
		health.current = clampi(health.current + maxi(gain, 0), 1, full)


## Глушитель врага выключает башню на несколько секунд. Зовут у всех игроков.
func _find_jammer() -> bool:
	for jammer: Node in get_tree().get_nodes_in_group("jammers"):
		if jammer.team != team and jammer.health.is_alive() and jammer.global_position.distance_to(get_foot()) < JAM_RANGE:
			return true
	return false


## Где луч упирается в купол врага (зеркальщик, бастион). Только вид: кого и как ранит,
## решают прежние правила. Купол — полушарие над землёй вокруг своего хозяина.
func _clip_beam(from: Vector3, end: Vector3) -> Vector3:
	var best: float = 1.0
	for dome: Node in get_tree().get_nodes_in_group("aura_domes"):
		if dome.team == team or not dome.health.is_alive():
			continue
		var middle: Vector3 = dome.global_position
		var reach: float = dome.aura_range
		var start: Vector3 = from - middle
		if start.length() < reach:
			continue
		var way: Vector3 = end - from
		var a: float = way.length_squared()
		var b: float = 2.0 * start.dot(way)
		var root: float = b * b - 4.0 * a * (start.length_squared() - reach * reach)
		if a < 0.001 or root < 0.0:
			continue
		var part: float = (-b - sqrt(root)) / (2.0 * a)
		if part > 0.0 and part < best and (from + way * part).y > middle.y - 0.5:
			best = part
	if best >= 1.0:
		return end
	var point: Vector3 = from.lerp(end, best)
	if Network.mode != Network.Mode.SERVER and randf() < 0.6:
		Impact.burst(get_tree(), point, (from - end).normalized())
	return point


func _is_mirrored(victim: Robot) -> bool:
	for mirror: Node in get_tree().get_nodes_in_group("mirrors"):
		if mirror.team == victim.team and mirror.health.is_alive() and mirror.global_position.distance_to(victim.global_position) < mirror.aura_range:
			return true
	return false


func stun(time: float) -> void:
	_stun_time = maxf(_stun_time, time)


## Цена следующей ступени дальномера. Минус один — больше некуда.
func get_reach_price() -> int:
	return REACH_PRICES[reach_rank] if reach_rank < REACH_PRICES.size() and not is_fixed else -1


func add_reach() -> void:
	spent += maxi(get_reach_price(), 0)
	reach_rank += 1
	if not is_fixed:
		$UpgradeSound.play()


## Следующий уровень просит выбрать путь.
func needs_path() -> bool:
	return level + 1 == TurretPaths.LEVEL and path < 0 and not is_fixed and kind not in SUPER


func upgrade(chosen: int = -1) -> void:
	spent += get_upgrade_cost()
	level += 1
	if chosen >= 0 and path < 0:
		path = mini(chosen, 1)
		TurretPaths.add_ring(self, path)
	_model.set_level(level)
	refresh_health()
	if level >= FREE_LEVELS and lift == 0.0 and not is_fixed and not is_mounted:
		_raise()
	if not is_fixed:
		$UpgradeSound.play()


## Третий уровень: башня встаёт на колонну, вокруг неё площадка с бруствером.
func _raise() -> void:
	lift = LIFT
	position.y += LIFT
	var column := CollisionShape3D.new()
	var form := CylinderShape3D.new()
	form.radius = 0.95
	form.height = LIFT
	column.shape = form
	column.position.y = -LIFT * 0.5
	add_child(column)
	if Network.mode == Network.Mode.SERVER:
		return
	if _deck_mesh == null:
		var model: Node3D = load("res://assets/models/center_base/bridge.glb").instantiate()
		_deck_mesh = (model.find_child("Deck") as MeshInstance3D).mesh
		_deck_shape = _deck_mesh.create_trimesh_shape()
		model.free()
	var deck := MeshInstance3D.new()
	deck.mesh = _deck_mesh
	deck.position.y = -LIFT - TowerPad.HEIGHT
	add_child(deck)
	# Площадку замечает только герой: мобы и выстрелы проходят под ней и сквозь неё.
	var body := StaticBody3D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = _deck_shape
	body.add_child(shape)
	deck.add_child(body)
	var hero: Player = Player.find_local(get_tree())
	if hero and (hero.global_position - get_foot()).length() < DECK_RADIUS + 0.4:
		hero.teleport(get_deck_point(hero.global_position))


## Место у земли под башней.
func get_foot() -> Vector3:
	return global_position + Vector3.DOWN * lift


func is_on_deck(point: Vector3) -> bool:
	var offset: Vector3 = point - get_foot()
	return lift > 0.0 and offset.y > 2.2 and offset.y < 5.5 and Vector2(offset.x, offset.z).length() < DECK_RADIUS


## Куда встать на площадке: с той стороны, где стоял герой.
func get_deck_point(from: Vector3) -> Vector3:
	var way: Vector3 = (from - global_position) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > 0.1 else Vector3.BACK
	return get_foot() + way * 1.78 + Vector3.UP * (DECK_HEIGHT - TowerPad.HEIGHT + 0.08)


## Мобы целятся в основание: верх поднятой башни им не достать.
func get_aim_point() -> Vector3:
	return get_foot() + Vector3.UP * 1.2


func get_refund() -> int:
	return roundi(spent * REFUND)


func get_title() -> String:
	if path >= 0:
		return "%s, уровень %d" % [TurretPaths.get_title(kind, path), level]
	return "%s, уровень %d" % [NAMES[kind], level]


## Урон наносит только одна копия башни: у того, кто за ней сидит,
## а если никого — там, где решается игра. Остальные только показывают выстрел.
func _is_real() -> bool:
	return is_manual or (driver == 0 and Network.is_host())


func _publish_aim(is_firing: bool, delta: float) -> void:
	_publish_time -= delta
	if Network.is_online() and _publish_time <= 0.0:
		_publish_time = 0.06
		_show_aim.rpc(_aim.rotation.y, _aim.rotation.x, is_firing)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _show_aim(yaw: float, pitch: float, is_firing: bool) -> void:
	if multiplayer.get_remote_sender_id() == driver:
		_driver_aim = Vector2(yaw, pitch)
		_driver_fires = is_firing


func _control_by_teammate(delta: float) -> bool:
	var weight: float = 1.0 - exp(-18.0 * delta)
	_aim.rotation.y = lerp_angle(_aim.rotation.y, _driver_aim.x, weight)
	_aim.rotation.x = lerp_angle(_aim.rotation.x, _driver_aim.y, weight)
	return _driver_fires


func _control_by_player() -> bool:
	if not Input.is_action_pressed("shoot"):
		_wait_for_trigger_release = false
		return false
	return not _wait_for_trigger_release


## Наводится сама. Возвращает true, когда пора стрелять.
func _control_by_itself(delta: float) -> bool:
	_search_time -= delta
	if not is_instance_valid(_target):
		_target = null
	# Без цели башня ищет раз в четверть секунды, а не каждый шаг: на большой карте
	# у большинства башен врагов рядом нет, и перебор всех врагов съедал шаг сервера.
	if _search_time <= 0.0 or (_target != null and not _is_good_target(_target)):
		_search_time = 0.25
		_target = _find_target()
	if _target == null:
		# Медленно осматривается по сторонам.
		_idle_time += delta
		_aim.rotation.y = lerp_angle(_aim.rotation.y, sin(_idle_time * 0.4) * 0.9, 1.0 - exp(-1.5 * delta))
		_aim.rotation.x = lerp_angle(_aim.rotation.x, 0.0, 1.0 - exp(-1.5 * delta))
		return false
	var direction: Vector3 = _aim.global_position.direction_to(_target.get_aim_point())
	var weight: float = 1.0 - exp(-TURN_SPEED * delta)
	var yaw: float = atan2(-direction.x, -direction.z) - global_rotation.y
	_aim.rotation.y = lerp_angle(_aim.rotation.y, yaw, weight)
	_aim.rotation.x = lerp_angle(_aim.rotation.x, asin(direction.y), weight)
	return _get_way().dot(direction) > 0.985


## Робот, которому ближе всех до базы: он самый опасный.
func _find_target() -> CharacterBody3D:
	var focus: Variant = focuses[team]
	if is_instance_valid(focus) and _is_good_target(focus):
		return focus
	var core: Node3D = _find_home()
	var best: CharacterBody3D = null
	var best_distance: float = INF
	# Вражескому аванпосту в обороне стрелять не в кого, кроме героев: мобы для него свои.
	var targets: Array[Node] = get_tree().get_nodes_in_group("player" if is_foe() else "enemies")
	if Network.is_bases:
		targets.append_array(get_tree().get_nodes_in_group("player"))
	for body: CharacterBody3D in targets:
		# Сначала дешёвое сравнение, потом проверка с лучом: лучей выходит в разы меньше.
		var distance: float = body.global_position.distance_to(core.global_position)
		if distance < best_distance and _is_good_target(body):
			best = body
			best_distance = distance
	return best


## База, которую защищает эта башня.
func _find_home() -> Node3D:
	for core: Structure in get_tree().get_nodes_in_group("core"):
		if core.team == team:
			return core
	return self


func _is_good_target(body: CharacterBody3D) -> bool:
	if not is_instance_valid(body) or body.team == team or not body.health.is_alive():
		return false
	if body is Player and (body.is_hidden or kind == Kind.CRYO):
		return false
	var point: Vector3 = body.get_aim_point()
	var distance: float = _aim.global_position.distance_to(point)
	if distance > get_reach():
		return false
	if body is Robot and body.is_cloaked and distance > Robot.CLOAK_SIGHT:
		return false
	if kind in [Kind.CRYO, Kind.DOOM, Kind.STORM, Kind.ORBITAL]:
		# Супер-башням стены не помеха: луч прошивает, молния и удар приходят с неба.
		return true
	if kind == Kind.MORTAR:
		# Снаряд перелетает стены, но в воздухе никого не догонит.
		return not (body is Robot and body.is_flying) and distance > MORTAR_MIN_RANGE
	# Стена между башней и роботом мешает стрелять.
	var hit: Dictionary = _cast_ray(_aim.global_position, point, _get_own_bodies())
	return hit.is_empty() or hit.collider.has_method("take_damage")


## Мортира всегда задирает ствол, остальные целятся прямо.
func _get_barrel_pitch() -> float:
	if kind in [Kind.TESLA, Kind.STORM]:
		return 0.0
	if kind == Kind.ORBITAL:
		return TurretModel.DISH_PITCH
	if kind == Kind.ROCKET:
		return _aim.rotation.x + 0.35
	if kind != Kind.MORTAR:
		return _aim.rotation.x
	if driver != 0:
		return clampf(1.1 + _aim.rotation.x, 0.7, 1.3)
	if not is_instance_valid(_target):
		return 0.9
	return remap(_aim.global_position.distance_to(_target.global_position), 0.0, get_reach(), 1.3, 0.8)


func _fire() -> void:
	_model.fire()
	match kind:
		Kind.GUN:
			_shoot_ray(int(get_trait("pierce")), TRACER, 0.7)
		Kind.RAIL:
			_shoot_ray(8, RAIL_BEAM, 2.6)
		Kind.MORTAR:
			_launch_shell()
		Kind.CRYO:
			_chill()
		Kind.LASER:
			_burn()
			return
		Kind.TESLA:
			_strike_chain()
		Kind.ROCKET:
			_launch_rockets()
		Kind.DOOM:
			_annihilate()
		Kind.STORM:
			_call_storm()
		Kind.ORBITAL:
			_call_orbit()
	$ShotSound.pitch_scale = randf_range(0.94, 1.06)
	$ShotSound.play()


## Аннигилятор: толстый луч. Стены его не держат, а враг держит: луч упирается
## в первого, кто пережил удар. Убитого прожигает насквозь, и остаток силы идёт дальше.
func _annihilate() -> void:
	var from: Vector3 = _model.get_muzzle()
	var way: Vector3 = _get_way()
	if is_instance_valid(_target) and driver == 0:
		way = from.direction_to(_target.get_aim_point())
	var end: Vector3 = from + way * DOOM_LENGTH
	var power: int = _get_damage(DAMAGE[kind])
	var struck: Array[Array] = []
	for body: Node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("player"):
		if body.team == team or not body.health.is_alive():
			continue
		var point: Vector3 = body.get_aim_point()
		var near: Vector3 = Geometry3D.get_closest_point_to_segment(point, from, end)
		if point.distance_to(near) > DOOM_WIDTH + (body.aim_height * 0.4 if body is Robot else 0.0):
			continue
		struck.append([from.distance_to(near), body, near])
	struck.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var left: int = power
	var shown: int = 0
	for row: Array in struck:
		var body: Node = row[1]
		var life: int = body.health.current
		if shown < 6 and Network.mode != Network.Mode.SERVER:
			shown += 1
			Blast.burst(get_tree().current_scene, body.get_aim_point(), 1.6, Blast.Look.PLASMA)
		if _is_real():
			_hurt(body, left)
			# Щит или броня могли срезать урон: считаем по тому, жив ли враг на самом деле.
			if body.health.is_alive():
				end = row[2]
				break
		elif left <= life:
			# Не добил: дальше луч не идёт.
			end = row[2]
			break
		left -= life
	if _is_real():
		Team.hurt_others(get_tree(), end, 4.0, team, HERO_DAMAGE[kind], power, 0)
	if Network.mode == Network.Mode.SERVER:
		return
	var cut: Vector3 = _clip_beam(from, end)
	for width: float in [9.0, 3.0]:
		var beam: LaserBeam = LASER_BEAM.instantiate()
		beam.fade_time = 0.45
		get_parent().add_child(beam)
		beam.set_look(RAIL_BEAM, width)
		beam.show_between(from, cut)
	Blast.burst(get_tree().current_scene, cut, 2.4, Blast.Look.PLASMA)
	CameraShake.add(get_viewport().get_camera_3d(), from, 0.4)


## Громовержец: молния с неба в каждого из ближайших врагов, летающих тоже.
func _call_storm() -> void:
	var middle: Vector3 = _aim.global_position if driver == 0 else _aim.global_position + _get_way() * get_reach() * 0.6
	var reach: float = get_reach() if driver == 0 else get_reach() * 0.6
	var found: Array = []
	for robot: Node in (get_tree().get_nodes_in_group("player") if is_foe() else get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("player")):
		if robot.team != team and robot.health.is_alive() and not (robot is Player and robot.is_hidden) and not (robot is Robot and robot.is_cloaked) and robot.global_position.distance_to(middle) < reach:
			found.append(robot)
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(middle) < b.global_position.distance_squared_to(middle))
	var power: int = _get_damage(DAMAGE[kind])
	var top: Vector3 = _model.get_muzzle()
	for i in mini(found.size(), STORM_TARGETS + (level - 1) * 2):
		var point: Vector3 = found[i].get_aim_point()
		if Network.mode != Network.Mode.SERVER:
			Lightning.strike(get_parent(), Vector3(point.x + randf_range(-3.0, 3.0), point.y + 34.0, point.z + randf_range(-3.0, 3.0)), point, STORM_COLOR, 0.16)
			if i < 3:
				Lightning.strike(get_parent(), top, top + Vector3(randf_range(-1.5, 1.5), 7.0, randf_range(-1.5, 1.5)), STORM_COLOR)
		if found[i] is Robot:
			found[i].chill(0.6, 0.6)
		if _is_real():
			_hurt(found[i], power)


## Орбитальный маяк: метит место, через миг туда бьёт луч с неба.
func _call_orbit() -> void:
	var point: Vector3
	if driver != 0:
		# От камеры, а не от ствола: удар ложится туда, куда смотрит прицел.
		var from: Vector3 = camera.global_position
		var way: Vector3 = -camera.global_basis.z.normalized()
		var hit: Dictionary = _cast_ray(from, from + way * get_reach(), _get_own_bodies())
		point = hit.position if hit else from + way * get_reach() * 0.5
	elif is_instance_valid(_target):
		# С упреждением: луч идёт до земли больше секунды.
		point = _target.global_position + _target.velocity * Vector3(1, 0, 1) * ORBITAL_DELAY * 0.8
	else:
		return
	point.y = maxf(point.y - 0.5, 0.0) if driver == 0 else point.y
	var power: int = _get_damage(DAMAGE[kind])
	var is_real: bool = _is_real()
	var scene: Node = get_tree().current_scene
	if Network.mode != Network.Mode.SERVER:
		DangerZone.show_at(scene, point, ORBITAL_RADIUS, ORBITAL_DELAY)
		Lightning.strike(get_parent(), _model.get_muzzle(), _model.get_muzzle() + Vector3.UP * 60.0, Color(1.0, 0.55, 0.25), 0.2)
	await get_tree().create_timer(ORBITAL_DELAY, false).timeout
	if not is_inside_tree():
		return
	if Network.mode != Network.Mode.SERVER:
		for width: float in [14.0, 5.0]:
			var beam: LaserBeam = LASER_BEAM.instantiate()
			beam.fade_time = 0.6
			scene.add_child(beam)
			beam.set_look(RAIL_BEAM, width)
			beam.show_between(point + Vector3.UP * 90.0, point)
		Blast.burst(scene, point + Vector3.UP * 0.5, 4.2, Blast.Look.FIRE)
		CameraShake.add(get_viewport().get_camera_3d(), point, 0.8)
		get_tree().call_group("map_style", "shake_at", point, 3.0)
	if not is_real:
		return
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if robot.team != team and robot.health.is_alive() and robot.global_position.distance_to(point) < ORBITAL_RADIUS + robot.aim_height * 0.4:
			robot.knock_back(point)
			_hurt(robot, power)
	Team.hurt_others(get_tree(), point, ORBITAL_RADIUS, team, HERO_DAMAGE[kind], power, 0)


## Луч из прицела. pierce: сколько роботов он может пробить.
func _shoot_ray(pierce: int, material: Material, width: float) -> void:
	var from: Vector3 = _aim.global_position
	var end: Vector3 = from + _get_way() * 90.0
	if is_instance_valid(_target) and driver == 0:
		end = from + from.direction_to(_target.get_aim_point()) * 90.0
	var exclude: Array[RID] = _get_own_bodies()
	var power: int = _get_damage(DAMAGE[kind])
	var first: Robot = null
	for i in pierce:
		var hit: Dictionary = _cast_ray(from, end, exclude)
		if hit.is_empty():
			break
		if Network.mode != Network.Mode.SERVER:
			Impact.burst(get_tree(), hit.position, hit.normal)
		if not hit.collider.has_method("take_damage"):
			# Сидя в башне, можно бить и по чужим постройкам.
			if hit.collider is Structure and is_manual and Network.is_bases:
				hit.collider.hit_by_player(power)
			# Танк отряда прикрывает героя собой, но и сам получает.
			elif is_foe() and _is_real() and hit.collider.is_in_group(&"allies"):
				hit.collider.take_robot_damage(power)
			end = hit.position
			break
		if _is_real():
			if hit.collider is Player:
				hit.collider.take_damage(_get_hero_damage(), Player.Source.SHOT, _get_hero_title())
			else:
				Robot.hurt_from(_get_source(), hit.collider, power)
		if first == null and hit.collider is AnimatableBody3D:
			first = hit.collider.get("robot")
		exclude.append(hit.rid)
		if i == pierce - 1:
			end = hit.position
	if first and get_trait("sparks", 0.0) > 0.0:
		_spread_sparks(first, int(get_trait("sparks")), ceili(power * 0.4))
	if Network.mode == Network.Mode.SERVER:
		return
	var beam: LaserBeam = LASER_BEAM.instantiate()
	get_parent().add_child(beam)
	beam.set_look(material, width)
	beam.show_between(_model.get_muzzle(), _clip_beam(_model.get_muzzle(), end))


## Молнии от цели к соседям: искровой заряд и призма.
func _spread_sparks(victim: CharacterBody3D, count: int, power: int, color: Color = TESLA_COLOR) -> void:
	var struck: Array = [victim]
	for i in count:
		var next: CharacterBody3D = _find_chain_target(victim.get_aim_point(), TESLA_JUMP, struck)
		if next == null:
			return
		struck.append(next)
		Lightning.strike(get_parent(), victim.get_aim_point(), next.get_aim_point(), color)
		if _is_real() and power > 0:
			_hurt(next, power)


func _launch_shell() -> void:
	var point: Vector3
	if driver != 0:
		var from: Vector3 = camera.global_position
		var hit: Dictionary = _cast_ray(from, from - camera.global_basis.z * 60.0, [get_rid()])
		point = hit.position if hit else global_position + _get_way() * get_reach()
	else:
		if not is_instance_valid(_target):
			return
		# Снаряд летит долго, поэтому бьём с упреждением.
		point = _target.global_position + _target.velocity * MortarShell.FLIGHT_TIME * (FOE_LEAD if is_foe() else 1.0)
	var count: int = int(get_trait("shells"))
	var turn: float = global_position.x + point.z
	for i in count:
		var shell: MortarShell = MortarShell.create()
		shell.is_real = _is_real()
		shell.source = _get_source()
		shell.team = team
		shell.radius = MortarShell.RADIUS * get_trait("blast")
		shell.flight_time = MortarShell.FLIGHT_TIME + i * 0.12
		if is_foe():
			# Урон герою идёт тем же путём, что и от гранаты моба.
			shell.hero_damage = _get_hero_damage()
			shell.shooter_title = FOE_TITLE
		get_parent().add_child(shell)
		# Кассета ложится треугольником вокруг цели.
		var aside: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, turn + TAU * i / count) * (2.2 if count > 1 else 0.0)
		shell.launch(_model.get_muzzle(), point + aside, _get_damage(DAMAGE[kind]))
		if is_foe() and Network.mode != Network.Mode.SERVER:
			# Герой видит, куда упадёт, и успевает отойти.
			DangerZone.show_at(get_parent(), point + aside, shell.radius, shell.flight_time)


## Урон с исследованием базы. Лишняя доля копится до следующего выстрела.
func _get_damage(value: float) -> int:
	_damage_rest += value * get_boost("damage") * get_trait("damage") * (FOCUS_DAMAGE if _target and is_same(_target, focuses[team]) else 1.0)
	var whole: int = maxi(floori(_damage_rest), 0)
	_damage_rest -= whole
	return whole


## Себя и базу, на которой стоит, башня не задевает.
func _get_own_bodies() -> Array[RID]:
	var bodies: Array[RID] = [get_rid()]
	if is_fixed:
		bodies.append((_find_home() as CollisionObject3D).get_rid())
	return bodies


## Куда упирается прямой выстрел: сам удар и точка, где луч кончается.
func _trace(length: float) -> Array:
	var from: Vector3 = _aim.global_position
	var way: Vector3 = _get_way()
	if is_instance_valid(_target) and driver == 0:
		way = from.direction_to(_target.get_aim_point())
	var hit: Dictionary = _cast_ray(from, from + way * length, _get_own_bodies())
	return [hit, hit.position if hit else from + way * length]


## Лазер: чем дольше держит одну цель, тем больнее жжёт.
func _burn() -> void:
	var trace: Array = _trace(get_reach() + 8.0)
	var victim: Object = trace[0].collider if trace[0] else null
	if victim != _heat_target:
		_heat_target = victim
		_heat *= 0.4
	_heat = minf(_heat + INTERVAL[kind] / LEVEL_SPEED[level - 1] / HEAT_TIME * get_trait("heat_speed") + 0.02, 1.0)
	_model.show_beam(trace[1] if Network.mode == Network.Mode.SERVER else _clip_beam(_model.get_muzzle(), trace[1]), _heat)
	if not $ShotSound.playing:
		$ShotSound.play()
	$ShotSound.pitch_scale = lerpf(0.85, 1.25, _heat)
	# Призма: каждый второй раз часть луча уходит на соседей.
	_burn_count += 1
	var mob: Robot = victim.get("robot") if victim is AnimatableBody3D else null
	if mob and _burn_count % 2 == 0 and get_trait("split", 0.0) > 0.0:
		_spread_sparks(mob, int(get_trait("split")), _get_damage(DAMAGE[kind] * lerpf(1.0, HEAT_POWER, _heat)) if _is_real() else 0, PRISM_COLOR)
	if trace[0].is_empty() or not _is_real():
		return
	var power: int = _get_damage(DAMAGE[kind] * lerpf(1.0, HEAT_POWER * get_trait("heat"), _heat))
	_hurt(victim, power)


## Чей это урон для «Разведки врага». За пультом игрок — урон его собственный, броня против башен не спасёт.
func _get_source() -> Robot.Hurt:
	if driver != 0:
		return Robot.Hurt.HERO
	if is_fixed:
		return Robot.Hurt.BASE
	return Robot.Hurt.SUPER if kind in SUPER else Robot.Hurt.TURRET


func _hurt(victim: Object, power: int) -> void:
	# Под куполом зеркальщика супер-башни бессильны.
	if kind in SUPER and victim is Robot and _is_mirrored(victim):
		return
	if victim is Player:
		victim.take_damage(_get_hero_damage(), Player.Source.SHOT, _get_hero_title())
	elif victim.has_method("take_damage"):
		Robot.hurt_from(_get_source(), victim, power)
	elif victim is Structure and is_manual and Network.is_bases:
		victim.hit_by_player(power)


## Тесла: молния бьёт ближнего и перескакивает на соседей.
func _strike_chain() -> void:
	var from: Vector3 = _model.get_muzzle()
	var struck: Array = []
	var victim: CharacterBody3D = (_target if is_instance_valid(_target) else null) if driver == 0 else _find_chain_target(_aim.global_position + _get_way() * get_reach() * 0.6, get_reach() * 0.7, struck)
	var power: int = _get_damage(DAMAGE[kind])
	for i in TESLA_TARGETS + level - 1 + int(get_trait("targets", 0.0)):
		if not is_instance_valid(victim):
			break
		struck.append(victim)
		var point: Vector3 = victim.get_aim_point()
		Lightning.strike(get_parent(), from, point, TESLA_COLOR)
		if victim is Robot:
			victim.chill(get_trait("chill", 0.75), 0.5)
		if _is_real():
			_hurt(victim, power)
		from = point
		victim = _find_chain_target(point, TESLA_JUMP * get_trait("jump"), struck)


func _find_chain_target(point: Vector3, reach: float, struck: Array) -> CharacterBody3D:
	var best: CharacterBody3D = null
	for node: Node in (get_tree().get_nodes_in_group("player") if is_foe() else get_tree().get_nodes_in_group("enemies") + (get_tree().get_nodes_in_group("player") if Network.is_bases else [])):
		var body := node as CharacterBody3D
		if body == null or body.team == team or body in struck or not body.health.is_alive():
			continue
		var distance: float = body.get_aim_point().distance_to(point)
		if distance < reach:
			reach = distance
			best = body
	return best


## Залп ракет: каждая сама выбирает цель поближе к той, что в прицеле.
func _launch_rockets() -> void:
	var victims: Array[Node3D] = []
	if is_instance_valid(_target) and driver == 0:
		victims.append(_target)
	var point: Vector3 = _trace(60.0)[1]
	var count: int = maxi(roundi((1 + level) * get_trait("rockets")), 1)
	for i in count:
		var victim: CharacterBody3D = _find_chain_target(point if driver != 0 else _target.get_aim_point() if is_instance_valid(_target) else point, 9.0, victims)
		if victim:
			victims.append(victim)
	for i in count:
		var rocket := HomingRocket.new()
		rocket.source = _get_source()
		rocket.is_real = _is_real()
		rocket.team = team
		rocket.damage = _get_damage(DAMAGE[kind])
		rocket.radius = HomingRocket.RADIUS * get_trait("blast")
		if is_foe():
			rocket.hero_damage = _get_hero_damage()
			rocket.shooter_title = FOE_TITLE
		rocket.target = victims[i % victims.size()] if victims else null
		rocket.point = point
		get_parent().add_child(rocket)
		var side: Vector3 = _aim.global_basis.x * (0.22 if i % 2 else -0.22) + _aim.global_basis.y * 0.12 * (i / 2)
		rocket.launch(_model.get_muzzle() + side, (_get_way() + Vector3.UP * 0.7).normalized(), i * 0.09)


## Замораживает всех вокруг. Под управлением игрока — только впереди,
## зато ранит втрое сильнее.
func _chill() -> void:
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var robot := node as Robot
		if robot == null or robot.team == team or not robot.health.is_alive():
			continue
		var offset: Vector3 = robot.get_aim_point() - _aim.global_position
		if offset.length() > get_reach() * (1.4 if driver != 0 else 1.0):
			continue
		if driver != 0 and _get_way().dot(offset.normalized()) < 0.8:
			continue
		robot.chill(0.6 - 0.1 * level, CHILL_TIME)
		if _is_real():
			Robot.hurt_from(_get_source(), robot, _get_damage(DAMAGE[kind] * (3 if is_manual else 1)))


## Куда смотрит ствол. В гнезде на стене базы башня уменьшена, поэтому длину приводим к единице:
## без этого башня в гнезде считала, что ещё не довернулась, и никогда не стреляла.
func _get_way() -> Vector3:
	return (-_aim.global_basis.z).normalized()


func _cast_ray(from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	var mask: int = HIT_LAYERS | HERO_LAYER if Network.is_bases or is_foe() else HIT_LAYERS
	return Team.cast_ray(get_world_3d(), from, to, mask, exclude, team)
