class_name Outpost
extends Node3D
## Точка на карте «Четыре базы» и аванпост в обороне.
## В обороне (is_field) занятый аванпост — малая база: пять уровней (E рядом — улучшить), свои пушки,
## со 2-го уровня защитное поле, с 3-го лечит героев внутри, с 4-го бьёт врагов импульсом. Чьи бойцы или герои одни стоят рядом, того она
## и станет. Владелец получает кредиты каждую секунду. Решает сервер, игрокам
## состояние приходит одним числом из BasesMatch.post_states.
## Аванпост обороны бывает и вражеским: тогда пушки и поле работают против героев, рядом стоит охрана,
## а чтобы его занять, надо сбить поле и выбить охрану из круга. Охрану и штурмы ведёт DefenseWaves.

## Кредитов в секунду владельцу.
@export var income: float = 1.5

const RANGE: float = 7.0
## Секунд, чтобы занять точку одному. Втроём — вдвое быстрее.
const CAPTURE_TIME: float = 6.0
const NOBODY := Color(0.75, 0.8, 0.85)
const LETTERS: Array[String] = ["A", "B", "C", "D", "E", "F", "G", "H"]
## Аванпост в обороне: цена второго и третьего уровня, доход каждого уровня, пушки по уровням.
const MAX_LEVEL: int = 5
const PRICES: Array[int] = [300, 600, 1000, 1600]
const LEVEL_INCOME: Array[float] = [1.0, 1.5, 2.0, 2.5, 3.0]
const GUNS: Array[Array] = [
	[[Turret.Kind.GUN, 2]],
	[[Turret.Kind.GUN, 3], [Turret.Kind.MORTAR, 2]],
	[[Turret.Kind.GUN, 4], [Turret.Kind.MORTAR, 3], [Turret.Kind.ROCKET, 2]],
	[[Turret.Kind.GUN, 4], [Turret.Kind.MORTAR, 3], [Turret.Kind.ROCKET, 3], [Turret.Kind.TESLA, 3]],
	[[Turret.Kind.GUN, 5], [Turret.Kind.MORTAR, 4], [Turret.Kind.ROCKET, 4], [Turret.Kind.TESLA, 4], [Turret.Kind.LASER, 3], [Turret.Kind.RAIL, 3]],
]
const GUN_POINTS: Array[Vector3] = [Vector3(3.2, 0, 3.2), Vector3(-3.2, 0, -3.2), Vector3(3.2, 0, -3.2), Vector3(-3.2, 0, 3.2), Vector3(4.6, 0, 0), Vector3(-4.6, 0, 0)]
## Что даёт следующий уровень: подсказка у кнопки улучшения.
const NEXT: Array[String] = ["", "защитное поле, миномёт", "лечение героев, ракеты", "импульс по врагам, тесла", "лазер и рельса"]
## Защитное поле: запас по уровням, ширина у земли и верх, через сколько секунд без ударов заряжается,
## какую долю запаса набирает в секунду и через сколько возвращается сбитое.
const SHIELD_POWER: Array[int] = [0, 80, 150, 240, 360]
const SHIELD_WIDTH: float = 9.5
const SHIELD_TOP: float = 7.0
const SHIELD_WAIT: float = 6.0
const SHIELD_CHARGE: float = 0.1
const SHIELD_RETURN: float = 18.0
## Лечение героев внутри поля: раз в столько секунд, доля здоровья по уровням.
const HEAL_TIME: float = 2.0
const HEAL_SHARE: Array[float] = [0.0, 0.0, 0.05, 0.08, 0.12]
## Импульс: урон по уровням, круг, пауза.
const PULSE_DAMAGE: Array[int] = [0, 0, 0, 18, 36]
const PULSE_RADIUS: float = 12.0
const PULSE_COOLDOWN: float = 8.0
const WAVE: PackedScene = preload("res://scenes/player/ability_wave.tscn")
## Вражеский аванпост обороны. Пушки без прямых лучей: герою с 10 здоровья мгновенный луч — верная смерть.
const ENEMY_GUNS: Array[Array] = [
	[[Turret.Kind.MORTAR, 1]],
	[[Turret.Kind.MORTAR, 1], [Turret.Kind.TESLA, 1]],
	[[Turret.Kind.MORTAR, 2], [Turret.Kind.TESLA, 2], [Turret.Kind.ROCKET, 1]],
	[[Turret.Kind.MORTAR, 2], [Turret.Kind.TESLA, 2], [Turret.Kind.ROCKET, 2], [Turret.Kind.MORTAR, 2]],
	[[Turret.Kind.MORTAR, 3], [Turret.Kind.TESLA, 3], [Turret.Kind.ROCKET, 2], [Turret.Kind.MORTAR, 3], [Turret.Kind.STORM, 1]],
]
## Во сколько раз медленнее наших стреляют пушки врага (Turret.rushes красных в обороне).
const ENEMY_RUSH: float = 0.5
## Охрана вражеского аванпоста по уровням: кто стоит, по порядку.
const GARRISON: Array[Array] = [
	["trooper", "shielder", "trooper"],
	["trooper", "shielder", "trooper", "grenadier"],
	["trooper", "shielder", "grenadier", "heavy", "trooper"],
	["trooper", "shielder", "grenadier", "heavy", "trooper", "heavy"],
	["shielder", "grenadier", "heavy", "trooper", "heavy", "bastion"],
]
## Сколько первых охранников элитные, по уровням.
const GARRISON_ELITE: Array[int] = [0, 0, 0, 1, 2]
## Враги занимают наш аванпост дольше, чем мы их.
const ENEMY_CAPTURE_TIME: float = 10.0
## Сбитое поле врага возвращается позже нашего: за это время надо выбить охрану и занять круг.
const ENEMY_SHIELD_RETURN: float = 40.0
## Вражеское поле жжёт героя внутри: раз в столько секунд, столько здоровья.
const BURN_TIME: float = 1.5
const BURN_DAMAGE: int = 1
## Штурм: столько запаса нашего поля в секунду снимает каждый живой боец отряда у его края.
const DRAIN: float = 4.0
const DRAIN_REACH: float = 4.0
const ENEMY_DOME := Color(1.0, 0.36, 0.24)
## Награда за захват вражеского аванпоста: за каждый его уровень. Опорная точка в первый раз — не меньше PRIZE.
const REWARD: int = 200
const PRIZE: int = 600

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
## С чем аванпост начинает бой. Опорные точки врага сразу красные.
var start_holder: int = -1
var start_level: int = 1
## Опорная точка: за первый захват особая награда.
var is_stronghold: bool = false
var is_prize_taken: bool = false
## Отряд, который штурмует наш аванпост, и охрана вражеского. Их заполняет DefenseWaves, только у ведущего бой.
var raiders: Array[Robot] = []
var guards: Array[Robot] = []
## Сколько охранников живо, считая тех, кого пока нет на карте: охрана появляется, когда герой рядом.
var garrison: int = 0
## О штурме объявлено или он идёт: это уходит игрокам по сети.
var is_raided: bool = false

var _glow := StandardMaterial3D.new()
var _light := OmniLight3D.new()
var _ring_paint: StandardMaterial3D
var _time: float = 0.0
var _guns: Array[Turret] = []
var _gun_state: int = -1
var _title: Label3D
var _dome: EnergyDome
## Держит ли поле удар: это и уходит игрокам по сети.
var is_shield_up: bool = true
var _shield_left: float = 0.0
var _shield_seen: int = 0
var _shield_quiet: float = 0.0
var _shield_down: float = 0.0
var _heal_time: float = 0.0
var _pulse_time: float = 0.0
var _burn_time: float = 0.0
var _drain: float = 0.0
var _drain_time: float = 0.0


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
	if is_field:
		return _advance_field(delta)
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


## Аванпост обороны. Всех врагов не перебираем: считаем только отряд, который пришёл его
## штурмовать, и охрану. Иначе каждая колонна по дороге отбирала бы его, а сервер считал бы лишнее.
func _advance_field(delta: float) -> bool:
	var heroes: int = 0
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.health.is_alive() and hero.global_position.distance_to(global_position) < RANGE:
			heroes += 1
	var foes: int = count_near(raiders, RANGE) + count_near(guards, RANGE)
	# И те и другие в круге: спор, захват стоит.
	if heroes > 0 and foes > 0:
		return false
	var team: int = Team.BLUE if heroes > 0 else Team.RED if foes > 0 else -1
	# Пока вражеское поле держит, герою его не занять: сначала сбей.
	if team == -1 or team == holder or (team == Team.BLUE and has_live_shield()):
		progress = maxf(progress - delta / CAPTURE_TIME, 0.0)
		return false
	if team != taker:
		taker = team
		progress = 0.0
	var time: float = CAPTURE_TIME if team == Team.BLUE else ENEMY_CAPTURE_TIME
	# Герои втроём занимают вдвое быстрее, врагам число не помогает.
	progress += delta / time * (1.0 + 0.5 * (mini(heroes, 3) - 1) if team == Team.BLUE else 1.0)
	if progress < 1.0:
		return false
	# Отбитый аванпост теряет уровень: всё построенное прежним хозяином — не наше.
	if holder >= 0:
		level = maxi(level - 1, 1)
	holder = team
	progress = 0.0
	_place_guns()
	return true


## Сколько живых бойцов из списка стоит ближе reach.
func count_near(troops: Array[Robot], reach: float) -> int:
	var count: int = 0
	# Удалённого бойца нельзя даже положить в переменную с типом: сначала проверяем по номеру.
	for i in troops.size():
		if is_instance_valid(troops[i]) and troops[i].health.is_alive() and troops[i].global_position.distance_to(global_position) < reach:
			count += 1
	return count


## Поле есть и держит.
func has_live_shield() -> bool:
	return _dome != null and is_shield_up


## Враги стали сильнее: вражеский аванпост поднял уровень.
func grow() -> void:
	level = mini(level + 1, MAX_LEVEL)
	_place_guns()


## Сколько охраны положено по уровню.
func get_garrison_size() -> int:
	return GARRISON[level - 1].size()


## Сколько кредитов дать героям за захват. level_was — уровень, с которым аванпост стоял у врага.
func take_reward(level_was: int) -> int:
	var reward: int = REWARD * level_was
	if is_stronghold and not is_prize_taken:
		is_prize_taken = true
		reward = maxi(reward, PRIZE)
	return reward


func reset() -> void:
	holder = start_holder if is_field else -1
	taker = -1
	progress = 0.0
	level = start_level if is_field else 1
	raiders.clear()
	guards.clear()
	garrison = get_garrison_size() if holder == Team.RED else 0
	is_raided = false
	is_prize_taken = false
	# Ставим заново, даже если хозяин и уровень прежние: поле должно вернуться целым.
	_gun_state = -1
	_place_guns()


## Кредитов в секунду с учётом уровня.
func get_income() -> float:
	return income * (LEVEL_INCOME[level - 1] if is_field else 1.0)


## Цена следующего уровня. Минус один — выше некуда.
func get_price() -> int:
	return PRICES[level - 1] if is_field and level < MAX_LEVEL else -1


## Пушки и поле аванпоста — того, кто его держит. Одинаково у всех игроков.
func _place_guns() -> void:
	if not is_field:
		return
	var state: int = (holder + 1) * 10 + level if holder >= 0 else 0
	if state == _gun_state:
		return
	_gun_state = state
	# Прежние узлы сразу вынимаем из дерева: их имена не должны достаться новым в этом же кадре.
	for gun: Turret in _guns:
		if is_instance_valid(gun):
			remove_child(gun)
			gun.queue_free()
	_guns.clear()
	if _dome:
		remove_child(_dome)
		_dome.queue_free()
		_dome = null
	if state > 0 and level >= 2:
		_dome = EnergyDome.new()
		# В имени и хозяин: по нему игрок шлёт серверу свои попадания по полю.
		_dome.name = "Dome%d_%d" % [holder, level]
		_dome.team = holder
		if holder != Team.BLUE:
			_dome.color = ENEMY_DOME
		_dome.max_power = SHIELD_POWER[level - 1]
		add_child(_dome)
		_dome.cover(SHIELD_WIDTH, SHIELD_TOP)
		_shield_left = SHIELD_POWER[level - 1]
		_shield_seen = _dome.max_power
		_shield_down = 0.0
		is_shield_up = true
		_dome.power = _dome.max_power
	if state == 0:
		return
	var wished: Array = GUNS[level - 1] if holder == Team.BLUE else ENEMY_GUNS[level - 1]
	for i in wished.size():
		var turret: Turret = load(TowerPad.TURRET).instantiate()
		turret.name = "Gun%d_%d_%d" % [holder, level, i]
		turret.kind = wished[i][0]
		turret.team = holder
		turret.is_fixed = true
		turret.position = GUN_POINTS[i]
		add_child(turret)
		if holder != Team.BLUE:
			Team.add_ring(turret, holder, 1.2)
		while turret.level < wished[i][1]:
			turret.upgrade()
		_guns.append(turret)


## Можно ли герою улучшить этот аванпост прямо сейчас. Клавишу E разбирает командир
## (commander.gd): раньше её перехватывали пушки самого аванпоста, и улучшить не выходило.
func can_upgrade(hero: Player) -> bool:
	return is_field and holder == hero.team and get_price() >= 0 and hero.health.is_alive() and hero.vehicle == null \
			and hero.global_position.distance_to(global_position) < RANGE * 1.5


## Для сохранения боя. Захват и штурм не запоминаем: бойцов отряда после загрузки уже нет.
func get_save() -> int:
	return int(is_prize_taken) * 100000000 + 1000000 + level * 100000 + (holder + 1) * 10000


func load_save(state: Variant) -> void:
	unpack(int(state))
	taker = -1
	progress = 0.0
	raiders.clear()
	guards.clear()
	garrison = get_garrison_size() if holder == Team.RED else 0


# --- Для сети: хозяин, захватчик и доля в одном числе ---

func pack() -> int:
	# Разряды: доля захвата (три), захватчик, хозяин, уровень, поле, штурм, награда опорной точки.
	return int(is_prize_taken) * 100000000 + int(is_raided) * 10000000 + int(is_shield_up) * 1000000 + level * 100000 + (holder + 1) * 10000 + (taker + 1) * 1000 + int(progress * 100.0)


func unpack(value: int) -> void:
	level = clampi(value / 100000 % 10, 1, MAX_LEVEL)
	holder = value / 10000 % 10 - 1
	taker = value / 1000 % 10 - 1
	progress = value % 1000 / 100.0
	is_prize_taken = value / 100000000 % 10 > 0
	_place_guns()
	if not Network.is_host():
		is_raided = value / 10000000 % 10 > 0
		is_shield_up = value / 1000000 % 10 > 0
		if _dome:
			_dome.power = _dome.max_power if is_shield_up else 0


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
			text += "\n" + tr("уровень %d · +%s в секунду") % [level, String.num(get_income(), 1)]
			if _dome:
				text += "\n" + (tr("поле держит") if is_shield_up else tr("поле сбито"))
			if get_price() >= 0:
				text += "\n" + (tr("E — улучшить: %d") if is_near else tr("улучшение: %d")) % get_price() + " · " + tr(NEXT[level])
			if progress > 0.0 and taker == Team.RED:
				text += "\n" + tr("враг захватывает: %d%%") % roundi(progress * 100.0)
			elif is_raided:
				text += "\n" + tr("ШТУРМ! Защити аванпост")
		elif holder == Team.RED:
			text = tr("АВАНПОСТ %s · враг · уровень %d") % [letter, level]
			if has_live_shield():
				text += "\n" + tr("сбей поле, чтобы захватить")
			elif progress > 0.0 and taker == Team.BLUE:
				text += "\n" + tr("захват %d%%") % roundi(progress * 100.0)
			else:
				text += "\n" + (tr("поле сбито") + " · " if _dome else "") + tr("выбей охрану и встань в круг")
		elif progress > 0.0 and taker == Team.BLUE:
			text += "\n" + tr("захват %d%%") % roundi(progress * 100.0)
		else:
			text += "\n" + tr("встань рядом, чтобы занять")
		_title.text = text
		_title.modulate = color.lerp(Color.WHITE, 0.4)


## Сервер: поле заряжается, герои внутри лечатся, импульс бьёт врагов.
## У вражеского аванпоста поле заряжается так же, а героя внутри жжёт.
func _guard(delta: float) -> void:
	_tend_shield(delta)
	if holder != Team.BLUE:
		_burn_time -= delta
		if _burn_time <= 0.0 and has_live_shield():
			_burn_time = BURN_TIME
			for hero: Player in get_tree().get_nodes_in_group("player"):
				if hero.team != holder and hero.health.is_alive() and hero.global_position.distance_to(global_position) < SHIELD_WIDTH:
					hero.take_damage(BURN_DAMAGE, Player.Source.OTHER, "Поле аванпоста")
		return
	_drain_shield(delta)
	_heal_time -= delta
	if _heal_time <= 0.0 and HEAL_SHARE[level - 1] > 0.0:
		_heal_time = HEAL_TIME
		for hero: Player in get_tree().get_nodes_in_group("player"):
			if hero.team == holder and hero.health.is_alive() and hero.health.current < hero.health.maximum and hero.global_position.distance_to(global_position) < SHIELD_WIDTH:
				hero.health.current = mini(hero.health.current + maxi(roundi(hero.health.maximum * HEAL_SHARE[level - 1]), 1), hero.health.maximum)
	_pulse_time -= delta
	if _pulse_time <= 0.0 and PULSE_DAMAGE[level - 1] > 0:
		_pulse_time = 0.5
		if not _find_foes(PULSE_RADIUS * 0.7).is_empty():
			_pulse_time = PULSE_COOLDOWN
			_strike.rpc()


## Штурмовой отряд разряжает наше поле: стрелки сами в купол не бьют, а внутрь он их не пускает.
func _drain_shield(delta: float) -> void:
	if raiders.is_empty() or not has_live_shield():
		return
	_drain_time -= delta
	_drain += count_near(raiders, SHIELD_WIDTH + DRAIN_REACH) * DRAIN * delta
	if _drain_time <= 0.0 and _drain >= 1.0:
		_drain_time = 0.5
		var whole: int = floori(_drain)
		_drain -= whole
		_dome.strike(whole, global_position + Vector3(randf_range(-1.0, 1.0), 0.4, randf_range(-1.0, 1.0)).normalized() * _dome.radius)


func _tend_shield(delta: float) -> void:
	if _dome:
		# Удары принимает сам купол: по убыли его запаса видно, что в него попали.
		if _dome.power < _shield_seen:
			_shield_quiet = 0.0
			_shield_left = _dome.power
		_shield_quiet += delta
		if not _dome.is_up():
			# Пока герой занимает круг, вражеское поле не вернётся: иначе захват срывался бы на последних секундах.
			if holder == Team.BLUE or not (progress > 0.0 and taker == Team.BLUE):
				_shield_down += delta
			if _shield_down >= (SHIELD_RETURN if holder == Team.BLUE else ENEMY_SHIELD_RETURN):
				_shield_down = 0.0
				_shield_left = _dome.max_power
		elif _shield_quiet > SHIELD_WAIT:
			_shield_left = minf(_shield_left + _dome.max_power * SHIELD_CHARGE * delta, _dome.max_power)
		_dome.power = floori(_shield_left)
		_shield_seen = _dome.power
		is_shield_up = _dome.is_up()


func _find_foes(reach: float) -> Array[Robot]:
	var foes: Array[Robot] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var robot := node as Robot
		if robot and robot.team != holder and robot.health.is_alive() and not robot.is_flying and robot.global_position.distance_to(global_position) < reach:
			foes.append(robot)
	return foes


@rpc("authority", "call_local", "reliable")
func _strike() -> void:
	if Network.mode != Network.Mode.SERVER:
		var wave: AbilityWave = WAVE.instantiate()
		add_child(wave)
		wave.play(global_position, Team.COLORS[Team.BLUE], PULSE_RADIUS)
	for robot: Robot in _find_foes(PULSE_RADIUS):
		robot.chill(0.5, 2.5)
		if Network.is_host():
			Robot.hurt_from(Robot.Hurt.BASE, robot, PULSE_DAMAGE[level - 1])


func _physics_process(delta: float) -> void:
	if is_field and holder >= 0 and Network.is_host():
		_guard(delta)
	_time -= delta
	if _time <= 0.0:
		_time = 0.12
		# Поле врага сбито — его пушки молчат. Так у всех: каждый игрок считает пушки сам.
		if is_field and holder != Team.BLUE and _dome and not is_shield_up:
			for gun: Turret in _guns:
				gun.stun(0.3)
		if Network.mode != Network.Mode.SERVER:
			_paint()
