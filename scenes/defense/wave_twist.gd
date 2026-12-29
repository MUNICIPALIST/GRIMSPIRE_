class_name WaveTwist
extends RefCounted
## Особые условия волны. Каждая волна просит играть немного иначе:
## в метель не видно врагов издалека, рой требует взрывов, броня — точности.
## Условие выбирает сервер, номер приходит всем в DefenseWaves.twist.

enum Kind { NONE, BLIZZARD, SWARM, ARMOR, RUSH, NIGHT, TREASURE, AIR, GIANTS, PINCER, TUNNEL, EVOLUTION, ASSAULT }

## Название, подсказка игроку и числа. Чего нет в списке — то обычное.
## count, health, speed — множители; tower_range — дальность башен;
## reward — на сколько больше кредитов за врагов; only — кто остаётся в волне;
## extra — кого добавить; adapted — у какой доли броня разведки (FoeLab);
## from — с какой волны; with_boss — годится для волны с боссом; rear — открыты все ворота.
const KINDS: Dictionary[Kind, Dictionary] = {
	Kind.NONE: {"title": "", "hint": ""},
	Kind.BLIZZARD: {
		"title": "Метель", "hint": "Видно плохо, башни стреляют ближе. За врагов +40%",
		"tower_range": 0.7, "reward": 0.4, "color": Color(0.75, 0.9, 1.0),
	},
	Kind.SWARM: {
		"title": "Рой", "hint": "Врагов почти вдвое больше, но они слабые. Бей взрывами",
		"count": 1.8, "health": 0.5, "reward": -0.3, "color": Color(0.7, 1.0, 0.45),
	},
	Kind.ARMOR: {
		"title": "Тяжёлая броня", "hint": "Враги крепкие и медленные. Целься в голову. За врагов +30%",
		"health": 1.5, "speed": 0.82, "reward": 0.3, "color": Color(0.8, 0.7, 1.0),
	},
	Kind.RUSH: {
		"title": "Рывок", "hint": "Враги бегут! Замедляй их и держи базу",
		"health": 0.85, "speed": 1.4, "reward": 0.2, "color": Color(1.0, 0.6, 0.3),
	},
	Kind.NIGHT: {
		"title": "Затмение", "hint": "Темно: башни видят вдвое ближе. Элитные чаще, за врагов +40%",
		"elite": 0.2, "reward": 0.4, "tower_range": 0.5, "with_boss": true, "color": Color(0.55, 0.6, 1.0),
	},
	Kind.TREASURE: {
		"title": "Караван", "hint": "За врагов платят вдвое, и упадут два груза",
		"reward": 1.0, "supplies": 2, "color": Color(1.0, 0.85, 0.3),
	},
	Kind.AIR: {
		"title": "Воздушный налёт", "hint": "Только летающие, и их вдвое больше. Мортира не достанет: нужны пулемёты, лазеры и ракеты",
		"only": ["drone", "wasp", "kite", "manta", "gunship", "warjet", "oracle", "carrier"],
		"count": 2.0, "reward": 0.3, "from": 5, "color": Color(0.5, 0.85, 1.0),
	},
	Kind.GIANTS: {
		"title": "Парад великанов", "hint": "Только тяжёлые машины, и их больше. Бей в слабые места. За врагов +30%",
		"only": ["strider", "wartank", "siege", "ravager", "reaper", "carrier", "surgeon", "bastion", "breaker", "mirror", "boss", "arachna", "dread", "colossus", "broodmother", "leviathan"],
		"count": 1.7, "reward": 0.3, "from": 8, "with_boss": true, "color": Color(1.0, 0.5, 0.4),
	},
	Kind.PINCER: {
		"title": "Клещи", "hint": "Враги идут со всех сторон: открыты все ворота, и ближние тоже",
		"rear": true, "reward": 0.2, "from": 4, "with_boss": true, "color": Color(1.0, 0.4, 0.7),
	},
	Kind.TUNNEL: {
		"title": "Подкоп", "hint": "Кроты роют к твоим лучшим башням. Встречай их там, где вылезут. За врагов +20%",
		"extra": {"mole": 4}, "reward": 0.2, "from": 7, "with_boss": true, "color": Color(0.85, 0.65, 0.35),
	},
	Kind.EVOLUTION: {
		"title": "Эволюция", "hint": "Броня против главного оружия прошлой волны почти у всех. Бей другим! За врагов +40%",
		"adapted": 0.9, "reward": 0.4, "from": 8, "with_boss": true, "color": Color(0.8, 0.45, 1.0),
	},
	Kind.ASSAULT: {
		"title": "Штурм", "hint": "Со всех сторон, быстро и с элитой. Готовь всё, что есть. За врагов +30%",
		"rear": true, "count": 1.25, "speed": 1.12, "elite": 0.15, "extra": {"siphon": 1, "interceptor": 1}, "reward": 0.3, "from": 10, "with_boss": true, "color": Color(1.0, 0.35, 0.25),
	},
}


## Как часто волна с боссом получает условие.
const BOSS_CHANCE: float = 0.4


static func get_value(kind: int, id: String, normal: Variant) -> Variant:
	return KINDS[kind].get(id, normal)


## Выбирает условие для волны. Первая волна — без сюрпризов,
## и дважды подряд одно и то же не выпадает.
static func pick(number: int, has_boss: bool, last: int) -> Kind:
	if number < 2:
		return Kind.NONE
	# С боссом особая волна бывает реже и только та, что его не отменяет.
	if has_boss and randf() > BOSS_CHANCE:
		return Kind.NONE
	# Каждая четвёртая волна обычная, чтобы особые не приелись.
	if not has_boss and randf() < 0.25 and last != Kind.NONE:
		return Kind.NONE
	var kinds: Array = KINDS.keys().filter(func(kind: Kind) -> bool:
		return kind != Kind.NONE and kind != last and number >= KINDS[kind].get("from", 2) and (not has_boss or KINDS[kind].get("with_boss", false)))
	return kinds.pick_random() if not kinds.is_empty() else Kind.NONE
