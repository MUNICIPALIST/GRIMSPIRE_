class_name FoeLab
extends Node
## Разведка врага: следит, чем команда убивает, и к следующей волне часть врагов
## получает броню против этого. Одна и та же оборона из волны в волну работает всё хуже,
## разная — сбивает разведку с толку, и за это платят. Против самого героя брони нет:
## за ним приходят охотники. Решает сервер, игрокам приходит только вывод.
## План и числа — docs/7_late_game.md.

## Названия и цвета колец по порядку Robot.Hurt.
const NAMES: Array[String] = ["Герой", "Техника", "Башни", "Супер-башни", "Пушки базы", "Бронепоезд", "Отряд", ""]
const COLORS: Array[Color] = [Color(1.0, 1.0, 1.0), Color(0.45, 1.0, 0.35), Color(1.0, 0.55, 0.15), Color(0.75, 0.35, 1.0), Color(0.25, 0.8, 1.0), Color(1.0, 0.9, 0.2), Color(0.2, 1.0, 0.75), Color(0.6, 0.6, 0.6)]
## Кого враг шлёт в ответ: за каждую ступень разведки.
const HUNTERS: Array[Dictionary] = [
	{"nemesis": 1, "phantom": 1, "sniper": 1}, {"interceptor": 1, "flak": 1}, {"mole": 1, "siege": 1}, {"mole": 1, "mirror": 1},
	{"siphon": 1, "siege": 1}, {"mole": 2}, {"interceptor": 2}, {},
]
## Первая волна с бронёй. До неё разведка только смотрит.
const FIRST_WAVE: int = 5
## Какую долю урона должен давать один источник, чтобы к нему готовились.
const SHARE: float = 0.4
## Башни, супер-башни и пушки базы вместе: всё это стреляет само. Доля, с которой враг готовится и к ним.
const AUTO_SHARE: float = 0.65
const AUTO: Array[int] = [Robot.Hurt.SUPER, Robot.Hurt.TURRET, Robot.Hurt.BASE, Robot.Hurt.TRAIN, Robot.Hurt.SQUAD]
const MAX_RANK: int = 3
## По ступеням: какая доля врагов в броне и какую долю урона она пропускает.
const PART: Array[float] = [0.0, 0.35, 0.5, 0.65]
const PASS: Array[float] = [1.0, 0.6, 0.45, 0.35]
## Награда за разнообразную оборону: сразу и за каждую волну.
const BONUS: int = 150
const BONUS_GROWTH: int = 20

## Сколько здоровья снял каждый источник за волну.
static var tally := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])

## К чему враг готов в ближайшей волне (Robot.Hurt), минус один — ни к чему.
var source: int = -1
var rank: int = 0

var _waves: DefenseWaves


func _init(waves: DefenseWaves) -> void:
	name = "FoeLab"
	_waves = waves
	tally.fill(0.0)


static func note(by: int, amount: int) -> void:
	tally[by] += amount


## Подводит итог волны. Зовёт DefenseWaves перед передышкой. number — волна, которая будет.
func study(number: int) -> void:
	var total: float = 0.0
	var best: int = 0
	for i in Robot.Hurt.OTHER:
		total += tally[i]
		if tally[i] > tally[best]:
			best = i
	var top: float = tally[best]
	# Кто купил всё, что стреляет само, и стоит в стороне, разведку не обманул.
	var auto: float = 0.0
	var best_auto: int = AUTO[0]
	for i: int in AUTO:
		auto += tally[i]
		if tally[i] > tally[best_auto]:
			best_auto = i
	if top / maxf(total, 1.0) < SHARE and auto / maxf(total, 1.0) > AUTO_SHARE:
		best = best_auto
		top = total
	tally.fill(0.0)
	if number < FIRST_WAVE or total < 1.0:
		return
	if top / total < SHARE:
		var bonus: int = BONUS + BONUS_GROWTH * number
		_waves.credits += bonus
		_waves.earned += bonus
		_tell.rpc(-1, 0, bonus)
		return
	var limit: int = 1 if Difficulty.level < Difficulty.NORMAL else MAX_RANK
	_tell.rpc(best, mini(rank + 1, limit) if best == source else 1, 0)


@rpc("authority", "call_local", "reliable")
func _tell(what: int, level: int, bonus: int) -> void:
	source = clampi(what, -1, Robot.Hurt.OTHER - 1)
	rank = clampi(level, 0, MAX_RANK)
	if Network.mode == Network.Mode.SERVER:
		return
	if source < 0:
		if bonus > 0:
			get_tree().call_group("hud", "show_news", tr("Разведка врага сбита с толку: +%d кредитов") % bonus, Color(0.5, 1.0, 0.6))
		return
	get_tree().call_group("hud", "show_news", get_text(), COLORS[source])


## Строка для экрана перед волной.
func get_text() -> String:
	if source < 0:
		return ""
	if source == Robot.Hurt.HERO:
		return tr("Разведка врага: за тобой идут охотники")
	return tr("Разведка врага: броня против «%s» у %d%% врагов. Бей и другим") % [tr(NAMES[source]), roundi(_get_part() * 100.0)]


## Кого добавить в волну: одинаково у сервера и игроков.
func get_hunters() -> Dictionary:
	var result: Dictionary = {}
	if source >= 0:
		for kind: String in HUNTERS[source]:
			result[kind] = HUNTERS[source][kind] * rank
		# Немезиду зовут, только если герой второй раз подряд сильнее всех, и всегда одну.
		if rank < 2:
			result.erase("nemesis")
		elif result.has("nemesis"):
			result["nemesis"] = 1
	return result


func _get_part() -> float:
	return maxf(PART[rank], WaveTwist.get_value(_waves.twist, "adapted", 0.0))


## Враг вышел из ворот: достанется ли ему броня.
func equip(robot: Robot) -> void:
	# Враги-ответы и купола сами по себе броня: вторая сделала бы их неуязвимыми.
	if source <= 0 or robot is Nemesis or robot is Bulwark or robot is Mole or robot is Siphon or randf() > _get_part():
		return
	# Великана и элитного в самой толстой броне было бы не убить: им хватит первой ступени.
	robot.adapt(source, PASS[1] if robot is Boss or robot.elite != Robot.Elite.NONE else PASS[maxi(rank, 1)])


func describe() -> Array:
	return [source, rank]


func restore(state: Array) -> void:
	source = clampi(int(state[0]), -1, Robot.Hurt.OTHER - 1)
	rank = clampi(int(state[1]), 0, MAX_RANK)


func reset() -> void:
	tally.fill(0.0)
	_tell.rpc(-1, 0, 0)
