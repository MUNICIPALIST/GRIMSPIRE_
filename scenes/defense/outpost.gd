class_name Outpost
extends Node3D
## Точка на карте «Четыре базы» и аванпост в обороне.
## В обороне (is_field) у занятого аванпоста есть свои пушки и три уровня: E рядом — улучшить. Чьи бойцы или герои одни стоят рядом, того она
## и станет. Владелец получает кредиты каждую секунду. Решает сервер, игрокам
## состояние приходит одним числом из BasesMatch.post_states.

## Кредитов в секунду владельцу.
@export var income: float = 1.5

const RANGE: float = 7.0
## Секунд, чтобы занять точку одному. Втроём — вдвое быстрее.
const CAPTURE_TIME: float = 6.0
const NOBODY := Color(0.75, 0.8, 0.85)
const LETTERS: Array[String] = ["A", "B", "C", "D", "E"]
## Аванпост в обороне: цена второго и третьего уровня, доход каждого уровня, пушки по уровням.
const MAX_LEVEL: int = 3
const PRICES: Array[int] = [400, 800]
const LEVEL_INCOME: Array[float] = [1.0, 2.0, 3.5]
const GUNS: Array[Array] = [
	[[Turret.Kind.GUN, 2]],
	[[Turret.Kind.GUN, 3], [Turret.Kind.MORTAR, 2]],
	[[Turret.Kind.GUN, 4], [Turret.Kind.MORTAR, 3], [Turret.Kind.ROCKET, 2], [Turret.Kind.TESLA, 2]],
]
const GUN_POINTS: Array[Vector3] = [Vector3(3.2, 0, 3.2), Vector3(-3.2, 0, -3.2), Vector3(3.2, 0, -3.2), Vector3(-3.2, 0, 3.2)]

## Чья точка. Минус один — ничья.
var holder: int = -1
## Кто её сейчас занимает и насколько уже занял, от 0 до 1.
var taker: int = -1
var progress: float = 0.0
var letter: String = "A"
## Аванпост обороны: с пушками, уровнями и улучшением.
var is_field: bool = false
var level: int = 1
var index: int = 0

var _glow := StandardMaterial3D.new()
var _light := OmniLight3D.new()
var _ring_paint: StandardMaterial3D
var _time: float = 0.0
var _guns: Array[Turret] = []
var _gun_state: int = -1
var _title: Label3D


func _ready() -> void:
	add_to_group("outposts")
	if Network.mode == Network.Mode.SERVER:
		return
	_glow.set_meta(Toaster.KEEP, true)
	_glow.emission_enabled = true
	_glow.emission_energy_multiplier = 2.2
	for mesh: MeshInstance3D in $Model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			if mesh.mesh.surface_get_material(i).resource_name == "glow":
				mesh.set_surface_override_material(i, _glow)
	_light.position.y = 4.6
	_light.omni_range = 11.0
	_light.light_energy = 2.0
	add_child(_light)
	Team.add_glow_ring(self, NOBODY, RANGE)
	# Берём сам материал: режим «Тостер» может надеть на кольцо другой.
	_ring_paint = (get_child(-1) as MeshInstance3D).material_override
	if is_field:
		_title = Label3D.new()
		_title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_title.no_depth_test = true
		_title.fixed_size = true
		_title.pixel_size = 0.0011
		_title.font_size = 30
		_title.outline_size = 8
		_title.position.y = 7.5
		add_child(_title)
	_paint()


func _process(delta: float) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	# Чем активнее захват, тем быстрее крутятся кольца.
	var speed: float = 0.5 + (3.0 if progress > 0.0 else 0.0)
	$Model/Ring1.rotation.y += delta * speed
	$Model/Ring2.rotation.y -= delta * speed * 0.7


## Считает, кто стоит рядом. Возвращает true, если точка сменила хозяина.
func advance(delta: float) -> bool:
	var counts: Dictionary[int, int] = {}
	# Аванпост обороны занимают только герои: иначе каждая колонна врагов отбирала бы его по дороге.
	for group: String in (["player"] if is_field else ["player", "enemies"]):
		for node: Node3D in get_tree().get_nodes_in_group(group):
			if node.health.is_alive() and not (node is Robot and node.is_flying) and node.global_position.distance_to(global_position) < RANGE:
				counts[node.team] = counts.get(node.team, 0) + 1
	if counts.size() > 1:
		return false
	if counts.is_empty() or counts.keys()[0] == holder:
		progress = maxf(progress - delta / CAPTURE_TIME, 0.0)
		return false
	var team: int = counts.keys()[0]
	if team != taker:
		taker = team
		progress = 0.0
	progress += delta / CAPTURE_TIME * (1.0 + 0.5 * (mini(counts[team], 3) - 1))
	if progress < 1.0:
		return false
	holder = team
	progress = 0.0
	_place_guns()
	return true


func reset() -> void:
	holder = -1
	taker = -1
	progress = 0.0
	level = 1
	_place_guns()


## Кредитов в секунду с учётом уровня.
func get_income() -> float:
	return income * (LEVEL_INCOME[level - 1] if is_field else 1.0)


## Цена следующего уровня. Минус один — выше некуда.
func get_price() -> int:
	return PRICES[level - 1] if is_field and level < MAX_LEVEL else -1


## Пушки аванпоста стоят, только пока он наш. Одинаково у всех игроков.
func _place_guns() -> void:
	if not is_field:
		return
	var state: int = level if holder == Team.BLUE else 0
	if state == _gun_state:
		return
	_gun_state = state
	for gun: Turret in _guns:
		if is_instance_valid(gun):
			gun.queue_free()
	_guns.clear()
	if state == 0:
		return
	var wished: Array = GUNS[level - 1]
	for i in wished.size():
		var turret: Turret = load(TowerPad.TURRET).instantiate()
		turret.name = "Gun%d_%d" % [level, i]
		turret.kind = wished[i][0]
		turret.team = Team.BLUE
		turret.is_fixed = true
		turret.position = GUN_POINTS[i]
		add_child(turret)
		while turret.level < wished[i][1]:
			turret.upgrade()
		_guns.append(turret)


func _unhandled_input(event: InputEvent) -> void:
	if not is_field or not event.is_action_pressed("interact") or holder != Team.BLUE or get_price() < 0:
		return
	var hero: Player = Player.find_local(get_tree())
	if hero and hero.is_controlled() and hero.health.is_alive() and hero.vehicle == null and hero.global_position.distance_to(global_position) < RANGE:
		get_tree().call_group("wave_manager", "request_post", index)
		get_viewport().set_input_as_handled()


## Для сохранения боя.
func get_save() -> int:
	return pack()


func load_save(state: Variant) -> void:
	unpack(int(state))


# --- Для сети: хозяин, захватчик и доля в одном числе ---

func pack() -> int:
	return level * 100000 + (holder + 1) * 10000 + (taker + 1) * 1000 + int(progress * 100.0)


func unpack(value: int) -> void:
	level = clampi(value / 100000, 1, MAX_LEVEL)
	holder = value / 10000 % 10 - 1
	taker = value / 1000 % 10 - 1
	progress = value % 1000 / 100.0
	_place_guns()


func get_color() -> Color:
	return Team.COLORS[holder] if holder >= 0 else NOBODY


## Перекрашивает точку. Пока её занимают, она мигает цветом захватчика.
func _paint() -> void:
	var color: Color = get_color()
	if progress > 0.0 and taker >= 0 and fmod(Time.get_ticks_msec() * 0.001, 0.5) < 0.25:
		color = Team.COLORS[taker]
	_glow.albedo_color = color.darkened(0.5)
	_glow.emission = color
	_light.light_color = color
	_ring_paint.albedo_color = color
	if _title:
		var hero: Player = Player.find_local(get_tree())
		var is_near: bool = hero != null and hero.global_position.distance_to(global_position) < RANGE * 2.0
		var text: String = tr("АВАНПОСТ %s") % letter
		if holder == Team.BLUE:
			text += "\n" + tr("уровень %d · +%d в секунду") % [level, floori(get_income())]
			if is_near and get_price() >= 0:
				text += "\n" + tr("E — улучшить: %d") % get_price()
		elif progress > 0.0 and taker == Team.BLUE:
			text += "\n" + tr("захват %d%%") % roundi(progress * 100.0)
		else:
			text += "\n" + tr("встань рядом, чтобы занять")
		_title.text = text
		_title.modulate = color.lerp(Color.WHITE, 0.4)


func _physics_process(delta: float) -> void:
	_time -= delta
	if _time <= 0.0 and Network.mode != Network.Mode.SERVER:
		_time = 0.12
		_paint()
