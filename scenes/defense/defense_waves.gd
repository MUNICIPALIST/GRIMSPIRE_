class_name DefenseWaves
extends WaveManager
## Волны для режима «Оборона»: мобы выходят из ворот по одному и идут к базе.
## За каждого дают кредиты. Поражение — когда разрушена база, а не когда погиб герой.
##
## Здесь же решаются все покупки и постройки. Функции request_* вызывает игрок:
## в одиночной игре они срабатывают сразу, а по сети просьба уходит на сервер.
## Кредиты и башни у команды общие.

signal credits_changed(credits: int)
signal boss_appeared(boss: Boss)
## Наша покупка удалась: предмет и сколько ступеней теперь есть.
signal bought(item: String, count: int)
signal buy_refused
## Наш навык стал выше.
signal skill_learned(id: String)
## Башня, которую заказали мы сами, построена.
signal own_tower_built

const SCENES: Dictionary[String, PackedScene] = {
	"robot": preload("res://scenes/enemies/robot.tscn"),
	"spider": preload("res://scenes/enemies/spider.tscn"),
	"drone": preload("res://scenes/enemies/drone.tscn"),
	"strider": preload("res://scenes/enemies/strider.tscn"),
	"boss": preload("res://scenes/enemies/boss.tscn"),
	"bomber": preload("res://scenes/enemies/bomber.tscn"),
	"sniper": preload("res://scenes/enemies/sniper.tscn"),
	"charger": preload("res://scenes/enemies/charger.tscn"),
	"phantom": preload("res://scenes/enemies/phantom.tscn"),
	"oracle": preload("res://scenes/enemies/oracle.tscn"),
	"trooper": preload("res://scenes/enemies/trooper.tscn"),
	"grenadier": preload("res://scenes/enemies/grenadier.tscn"),
	"shielder": preload("res://scenes/enemies/shielder.tscn"),
	"heavy": preload("res://scenes/enemies/heavy.tscn"),
	"siege": preload("res://scenes/enemies/siege.tscn"),
	"jammer": preload("res://scenes/enemies/jammer.tscn"),
	"arachna": preload("res://scenes/enemies/arachna.tscn"),
	"dread": preload("res://scenes/enemies/dread.tscn"),
	"colossus": preload("res://scenes/enemies/colossus.tscn"),
	"broodmother": preload("res://scenes/enemies/broodmother.tscn"),
	"leviathan": preload("res://scenes/enemies/leviathan.tscn"),
	"ravager": preload("res://scenes/enemies/ravager.tscn"),
	"mender": preload("res://scenes/enemies/mender.tscn"),
	"reaper": preload("res://scenes/enemies/reaper.tscn"),
	"wartank": preload("res://scenes/enemies/wartank.tscn"),
	"carrier": preload("res://scenes/enemies/carrier.tscn"),
	"gunship": preload("res://scenes/enemies/gunship.tscn"),
	"wasp": preload("res://scenes/enemies/wasp.tscn"),
	"kite": preload("res://scenes/enemies/kite.tscn"),
	"manta": preload("res://scenes/enemies/manta.tscn"),
	"flak": preload("res://scenes/enemies/flak.tscn"),
	"raider": preload("res://scenes/enemies/raider.tscn"),
	"warjet": preload("res://scenes/enemies/warjet.tscn"),
	"swarmer": preload("res://scenes/enemies/swarmer.tscn"),
	"mirror": preload("res://scenes/enemies/mirror.tscn"),
	"bastion": preload("res://scenes/enemies/bastion.tscn"),
	"surgeon": preload("res://scenes/enemies/surgeon.tscn"),
	"breaker": preload("res://scenes/enemies/breaker.tscn"),
	"mole": preload("res://scenes/enemies/mole.tscn"),
	"siphon": preload("res://scenes/enemies/siphon.tscn"),
	"interceptor": preload("res://scenes/enemies/interceptor.tscn"),
	"nemesis": preload("res://scenes/enemies/nemesis.tscn"),
}
const PAD: PackedScene = preload("res://scenes/defense/tower_pad.tscn")
const STRIKE: PackedScene = preload("res://scenes/defense/orbital_strike.tscn")
const STRIKE_COST: int = 150
const STRIKE_COOLDOWN: float = 25.0
const MAX_TOWERS: int = 40
const SUPPLY_REWARD: int = 360
## Какую долю награды за босса дают его обломки.
const SALVAGE_SHARE: float = 0.4
## Аванпосты обороны: где стоят и сколько кредитов в секунду дают на первом уровне.
const FIELD_POSTS: Array[Vector3] = [Vector3(74, 0, 43), Vector3(-74, 0, 43), Vector3(0, 0, -86)]
const POST_INCOME: float = 1.0
## Опорные точки врага за кольцом поезда: с начала боя вражеские, их надо отбивать.
const STRONGHOLDS: Array[Vector3] = [Vector3(164, 0, -95), Vector3(0, 0, 190), Vector3(-164, 0, -95)]
const STRONGHOLD_LEVEL: int = 3
## Охрана вражеского аванпоста появляется, когда герой ближе WAKE, и уходит, когда все герои
## дальше SLEEP столько секунд подряд: иначе охрана шести аванпостов зря занимала бы сервер.
const GUARD_WAKE: float = 90.0
const GUARD_SLEEP: float = 110.0
const GUARD_SLEEP_TIME: float = 20.0
## Раз в столько секунд к охране приходит один боец, пока поле аванпоста держит.
const GUARD_REFILL: float = 25.0
const GUARD_RING: float = 5.8
## Штурм нашего аванпоста: с какой волны, раз во сколько волн, через сколько секунд после начала волны
## объявляем, за сколько до выхода отряда, сколько секунд отряд пытается.
const RAID_WAVE: int = 4
const RAID_EVERY: int = 2
const RAID_START: float = 12.0
const RAID_WARNING: float = 20.0
const RAID_LIMIT: float = 180.0
const RAID_MAX: int = 6
## Отряд штурма крепче обычных солдат: на столько за каждый уровень аванпоста. Иначе пушки аванпоста
## выбивали бы его раньше, чем он дойдёт до круга.
const RAID_TOUGH: float = 0.5
## Вражеские аванпосты поднимают уровень раз в столько волн, а подкрепление шлют с такой волны.
const POST_GROW_WAVES: int = 3
const POST_HELP_WAVE: int = 3
## Кого аванпост в подкрепление не шлёт.
const POST_HELP_SKIP: Array[String] = ["carrier", "siege", "jammer"]
## Задание в здании: через сколько секунд волны и сколько за него дают.
const MISSION_DELAY: float = 7.0
const MISSION_REWARD: int = 500
## Насколько сильнее и на сколько секунд помогают электростанция и склад.
const POWER_FACTOR: float = 1.5
const HELP_TIME: float = 60.0
## Ближе к порталу башню не поставить.
const PORTAL_GAP: float = 9.0
## Место вокруг базы, которое займёт крепость пятого уровня.
const CORE_GAP: float = 9.0
## Сколько места нужно башне: радиус основания.
const TOWER_RADIUS: float = 1.4
## Стены, роботы и герои мешают стройке.
const BLOCKING_LAYERS: int = 1 | 2 | 8 | ExactShapes.COARSE_LAYER
const NAMES: Dictionary[String, String] = {
	"robot": "Робот", "spider": "Паук", "drone": "Дрон", "strider": "Шагатель", "boss": "БОСС", "bomber": "Подрывник",
	"sniper": "Снайпер", "charger": "Таран", "phantom": "Фантом", "oracle": "Оракул",
	"squad": "Отряд", "trooper": "Солдат", "grenadier": "Гранатомётчик", "shielder": "Щитоносец", "heavy": "Пулемётчик",
	"colossus": "КОЛОСС", "broodmother": "МАТКА", "leviathan": "ЛЕВИАФАН", "siege": "Осадная пушка", "jammer": "Глушилка", "arachna": "БОСС АРАХНА", "dread": "БОСС ДРЕДНОУТ",
	"ravager": "Берсерк", "mender": "Ремонтник", "reaper": "Жнец",
	"mole": "Крот", "siphon": "Иссушитель", "interceptor": "Перехватчик", "nemesis": "НЕМЕЗИДА",
	"swarmer": "Скарабей", "mirror": "Зеркальщик", "bastion": "БАСТИОН", "surgeon": "ХИРУРГ", "breaker": "КРУШИТЕЛЬ",
	"wartank": "Вражеский танк", "carrier": "Носитель", "gunship": "Боевой вертолёт", "wasp": "Оса", "kite": "Коршун", "manta": "Скат", "flak": "Зенитка", "raider": "Налётчик", "warjet": "Бомбардировщик",
}
## Боссы всегда поодиночке и выходят первыми.
const BOSSES: Array[String] = ["boss", "arachna", "dread", "colossus", "broodmother", "leviathan"]
## Мини-боссы: приходят каждые три волны, от числа игроков их больше не становится.
const CHAMPIONS: Array[String] = ["surgeon", "bastion", "breaker", "nemesis"]
## Враги-ответы: редкие и опасные, поэтому за каждого товарища их только на одного больше.
const RARE: Array[String] = ["mole", "siphon", "interceptor"]
## Гиганты: в разы больше обычных боссов, выходят на поздних волнах.
const GIANTS: Array[String] = ["colossus", "broodmother", "leviathan"]
## Отряд солдат: кто за кем вступает. Чем дальше волна, тем отряд больше.
const SQUAD: Array[String] = ["trooper", "shielder", "trooper", "grenadier", "heavy", "trooper", "shielder"]
## Что подсказать, когда такой враг вышел впервые за бой.
const TIPS: Dictionary[String, String] = {
	"sniper": "СНАЙПЕР: увидел красный луч — прячься",
	"charger": "ТАРАН: уйди с красной дорожки, пусть врежется в стену",
	"phantom": "ФАНТОМ: невидим и нападает со спины",
	"oracle": "ОРАКУЛ: сбивай его шары, он прикрывает остальных",
	"trooper": "СОЛДАТЫ: охотятся на тебя и заходят с боков",
	"shielder": "ЩИТОНОСЕЦ: обойди сбоку или разбей щит",
	"grenadier": "ГРАНАТОМЁТЧИК: не сиди на одном месте",
	"siege": "ОСАДНАЯ ПУШКА: бьёт дальше башен, уничтожь её сам",
	"jammer": "ГЛУШИЛКА: рядом с ней супер-башни молчат. Сбей её",
	"swarmer": "СКАРАБЕИ: быстрый рой. Пулемёты, тесла и крио, редкий выстрел не успеет",
	"mirror": "ЗЕРКАЛЬЩИК: под его куполом супер-башни бессильны. Убей его сам",
	"bastion": "БАСТИОН: под куполом урон вдвое меньше. Сначала его",
	"surgeon": "ХИРУРГ: лечит всех вокруг. Сначала его",
	"mole": "КРОТ: роет к самой дорогой башне. Бей, когда вылезет",
	"siphon": "ИССУШИТЕЛЬ: выпивает щит лучом. Убей его первым",
	"interceptor": "ПЕРЕХВАТЧИК: сбивает всё, что летает. Сверни резко или сядь",
	"nemesis": "НЕМЕЗИДА: закрывается от того, чем её бьют. Меняй оружие",
	"breaker": "КРУШИТЕЛЬ: прыгает на башни. Красный круг — место удара",
	"ravager": "БЕРСЕРК: отбеги от круга и перепрыгни волну",
	"mender": "РЕМОНТНИК: лечит и собирает погибших. Стреляй в баллоны на спине",
	"reaper": "ЖНЕЦ: схватил лучом — перекат или за стену",
	"wartank": "ТАНК: уйди из красного круга и бей в двигатель сзади",
	"carrier": "НОСИТЕЛЬ: из него летят дроны. Бей в голову, пока не выпустил всех",
	"gunship": "ВЕРТОЛЁТ: целься в хвостовой винт",
	"wasp": "ОСЫ: быстрые и хрупкие, бей очередями",
	"kite": "КОРШУН: летающая бомба, сбей до пикирования",
	"manta": "СКАТ: бомбит сверху, прячься под крышу",
	"flak": "ЗЕНИТКА: не лети прямо, а на земле она слаба",
	"raider": "НАЛЁТЧИКИ: кружат на багги, стреляй на опережение",
	"warjet": "БОМБАРДИРОВЩИК: беги поперёк его пути",
}

@export var core: Structure
## Узел, в который складываем башни.
@export var towers: Node3D
## Земля карты: левый верхний угол и размер (x и z).
@export var area := Rect2(-36, -50, 72, 100)
## Состав волн: «кто сколько» через запятую. Можно добавить свою строку.
@export var waves: Array[String] = [
	"spider 4, robot 2",
	"robot 4, spider 6, raider 2, squad 1",
	"drone 5, robot 5, bomber 2, sniper 1, raider 2, squad 1, breaker 1",
	"arachna 1, spider 8, robot 4, bomber 2, charger 1, wasp 4",
	"drone 8, robot 8, strider 2, bomber 3, sniper 2, oracle 1, mender 1, gunship 1, squad 1, siege 1, wasp 4, kite 2, swarmer 10",
	"spider 14, robot 8, strider 3, drone 6, bomber 4, charger 2, phantom 2, jammer 1, ravager 1, wartank 1, raider 3, squad 1, wasp 6, kite 3, bastion 1, swarmer 12, mole 1",
	"dread 1, robot 8, drone 6, bomber 4, sniper 2, phantom 2, reaper 1, gunship 1, flak 1, squad 1, wasp 6, kite 3, manta 1, swarmer 12, interceptor 1, siphon 1",
	"spider 12, robot 10, strider 3, charger 3, oracle 2, jammer 2, siege 1, wartank 2, warjet 1, flak 1, ravager 1, mender 1, reaper 1, squad 2, wasp 8, kite 4, manta 1, swarmer 16, mole 1, siphon 1",
	"drone 12, robot 10, strider 4, phantom 3, sniper 3, bomber 6, jammer 2, siege 2, wartank 2, gunship 2, warjet 1, raider 4, ravager 2, mender 1, reaper 2, squad 2, carrier 2, wasp 8, kite 4, manta 1, surgeon 1, swarmer 16, nemesis 1, interceptor 1",
	"boss 1, strider 3, robot 10, spider 10, drone 8, bomber 5, sniper 2, charger 3, phantom 3, oracle 2, jammer 1, siege 1, wartank 3, gunship 2, warjet 2, flak 2, ravager 1, mender 2, reaper 1, squad 2, wasp 8, kite 5, manta 2, mirror 1, swarmer 16, mole 2",
	# Вторая половина боя: боссов больше с каждой волной, в конце — по боссу на портал.
	"spider 16, robot 12, drone 10, strider 4, bomber 6, charger 3, phantom 3, sniper 3, oracle 2, siege 2, wartank 3, gunship 2, flak 2, ravager 2, reaper 2, mender 2, squad 2, wasp 10, kite 5, manta 2, mirror 1, swarmer 20, siphon 1, interceptor 2, mole 1",
	"arachna 2, spider 16, robot 10, drone 8, strider 4, bomber 6, charger 4, phantom 4, jammer 2, wartank 3, warjet 2, ravager 2, reaper 2, squad 2, carrier 2, wasp 10, kite 6, manta 2, breaker 1, bastion 1, mirror 1, swarmer 20, nemesis 1, mole 2",
	"leviathan 1, drone 14, robot 14, strider 5, sniper 4, phantom 4, oracle 3, siege 3, jammer 2, wartank 4, gunship 3, warjet 2, flak 2, raider 5, ravager 3, mender 2, reaper 3, squad 3, wasp 10, kite 6, manta 2, mirror 2, swarmer 20, interceptor 2, siphon 2, mole 2",
	"dread 2, boss 1, robot 12, spider 12, drone 10, strider 4, bomber 6, charger 4, sniper 3, wartank 3, gunship 2, flak 2, reaper 2, squad 2, carrier 2, wasp 12, kite 6, manta 3, mirror 2, swarmer 24, mole 2, siphon 1, interceptor 2",
	"colossus 1, spider 20, robot 14, drone 12, strider 6, bomber 8, charger 5, phantom 5, sniper 4, oracle 3, jammer 3, siege 3, wartank 4, gunship 3, warjet 3, flak 3, ravager 3, mender 3, reaper 3, squad 3, wasp 12, kite 7, manta 3, surgeon 1, breaker 1, mirror 2, swarmer 24, nemesis 1, mole 3, siphon 2, interceptor 2",
	"broodmother 1, boss 2, arachna 2, robot 14, drone 12, strider 5, bomber 6, phantom 4, sniper 4, siege 2, wartank 4, gunship 3, warjet 2, ravager 3, reaper 3, squad 3, carrier 3, wasp 12, kite 8, manta 3, mirror 2, swarmer 24, mole 3, interceptor 3, siphon 2",
	"leviathan 1, colossus 1, drone 16, robot 16, spider 16, strider 6, charger 6, phantom 5, oracle 4, jammer 3, siege 4, wartank 5, gunship 4, warjet 3, flak 3, raider 6, ravager 4, mender 3, reaper 4, squad 3, wasp 14, kite 8, manta 3, mirror 3, swarmer 28, nemesis 1, mole 3, siphon 2, interceptor 3",
	"broodmother 1, colossus 1, dread 2, boss 2, arachna 2, robot 14, spider 14, drone 12, strider 6, bomber 8, sniper 4, phantom 4, wartank 4, gunship 3, flak 3, ravager 3, reaper 3, squad 3, carrier 3, wasp 14, kite 8, manta 4, surgeon 1, bastion 1, breaker 1, mirror 3, swarmer 28, nemesis 1, mole 3, interceptor 3, siphon 2",
	"colossus 1, leviathan 1, broodmother 1, spider 22, robot 18, drone 16, strider 8, bomber 10, charger 6, phantom 6, sniper 5, oracle 4, jammer 3, siege 4, wartank 6, gunship 4, warjet 4, flak 3, raider 6, ravager 4, mender 3, reaper 4, squad 4, wasp 16, kite 10, manta 4, mirror 3, swarmer 30, mole 4, siphon 3, interceptor 3, nemesis 1",
	"colossus 2, leviathan 2, broodmother 2, boss 4, arachna 4, dread 4, strider 8, robot 16, spider 16, drone 14, bomber 8, charger 5, phantom 5, sniper 4, oracle 3, siege 3, wartank 5, gunship 4, warjet 3, flak 3, ravager 4, mender 3, reaper 4, squad 4, carrier 3, wasp 16, kite 10, manta 5, surgeon 1, bastion 1, breaker 2, mirror 3, swarmer 30, nemesis 2, mole 4, siphon 3, interceptor 4",
]
## Сколько врагов может быть на карте сразу. Остальные ждут в порталах:
## без этого на поздних волнах сервер не успевал считать бой.
const LIVE_LIMIT: int = 200
## Выделенный сервер следит за собой: если шаг боя занимает больше BUSY_HIGH
## миллисекунд (из 16,6), новые враги ждут в воротах, пока не станет легче BUSY_LOW.
## Так бой не превращается в замедленное кино на слабом процессоре.
const BUSY_HIGH: float = 13.5
const BUSY_LOW: float = 11.0
const LIVE_FLOOR: int = 60
const SPEED_TOP: float = 1.2
const VETERAN_WAVE: int = 10
const VETERAN_HEALTH: float = 1.5
## С этой волны враги выходят валами: плотной толпой, потом передышка, потом следующая толпа.
## Поодиночке сильная оборона успевала убить каждого ещё у ворот.
const SURGE_FROM: int = 5
## Сколько групп в одном валу на волне SURGE_FROM и прибавка за волну. Валов не больше SURGE_COUNT:
## большую волну команды делим на валы крупнее.
const SURGE_SIZE: int = 24
const SURGE_GROWTH: int = 3
const SURGE_COUNT: int = 5
## За сколько секунд выходит вал, самый частый выход, через сколько после медленных идут быстрые
## и самая долгая передышка перед следующим валом.
const SURGE_TIME: float = 9.0
const SURGE_STEP: float = 0.12
const SURGE_GAP: float = 6.0
const SURGE_PAUSE: float = 10.0
## Медленные выходят первыми, быстрые последними: так вал подходит к базе вместе.
const SLOW: Array[String] = ["strider", "siege", "bastion", "wartank", "mirror", "carrier", "jammer", "charger", "oracle", "siphon", "surgeon", "mender"]
const QUICK: Array[String] = ["swarmer", "spider", "drone", "wasp", "kite", "raider", "warjet", "interceptor", "gunship", "bomber", "phantom"]
@export var start_credits: int = 250
@export var credits_per_wave: int = 140
## Пауза между мобами, выходящими из ворот.
@export var spawn_interval: float = 0.8
## На какую долю мобы крепче с каждой новой волной.
@export var health_growth: float = 0.2
## На сколько растёт урон моба с каждой волной.
@export var damage_growth: float = 0.06
## Сколько порталов открыто в каждой волне. Сначала шесть на дорогах, потом шесть за зданиями. Последнее число — для всех дальше.
@export var portals_per_wave: Array[int] = [1, 2, 3, 4, 5, 6, 8, 10, 12]
## На какую долю больше мобов за каждого товарища и сколько кредитов он приносит.
## На сколько больше врагов с каждой волной и на сколько они быстрее (скорость — не больше SPEED_TOP).
@export var count_growth: float = 0.04
@export var speed_growth: float = 0.012
@export var mobs_per_teammate: float = 1.5
## И на столько же крепче каждый враг за каждого товарища.
@export var health_per_teammate: float = 0.25
@export var credits_per_teammate: int = 150
## Через сколько секунд погибший герой возвращается.
@export var hero_respawn_delay: float = 12.0
## Перед первой волной времени больше: нужно успеть построиться.
@export var first_delay: float = 25.0

var credits: int = 0:
	set(value):
		credits = value
		credits_changed.emit(credits)

## Сколько мобов уничтожил герой за этим компьютером: выстрелами, без башен.
var hero_kills: int = 0

# Эти числа сервер рассылает игрокам, список в scenes/net/net_defense.tres.
var kills: int = 0
var earned: int = 0
## «Угроза»: во сколько раз враги сильнее обычного. Сервер подстраивает её перед каждой волной
## под то, сколько команда вложила и как прошла прошлая волна. Числа предложил агент.
const THREAT_LOW: float = 0.9
const THREAT_HIGH: float = 1.6
## С волны THREAT_LATE потолок поднимается каждую волну: к концу боя враг не отстаёт от богатой базы.
const THREAT_LATE: int = 6
const THREAT_GROWTH: float = 0.09
const THREAT_HIGH_EASY: float = 1.2
## На сколько угроза меняется за одну волну, не больше.
const THREAT_STEP: float = 0.08
const THREAT_STEP_LATE: float = 0.14
## Сколько угрозы даёт доход сверх убийств (аванпосты, задания, обломки, грузы), если он равен доходу с убийств.
const THREAT_WEALTH: float = 0.35
var threat: float = 1.0
var _kill_income: int = 0
var _form: float = 0.0
## Базу никто не царапает несколько волн подряд — «Угроза» разгоняется: шаг растёт, потолок поднимается
## на ROOM_STEP за волну. Тяжёлая волна опускает его обратно. На «Лёгкой» этого нет.
const ROOM_STEP: float = 0.2
const ROOM_TOP: float = 1.0
const CLEAN_STEP: float = 0.05
const CLEAN_STEP_TOP: float = 0.3
## Вниз «Угроза» идёт быстрее: команде, которую продавили, нужна помощь сразу.
const EASE_STEP: float = 0.4
## Боссы и гиганты растут только до этой «Угрозы», дальше прибывает толпа: иначе первый же
## гигант сносил базу, которую до него никто не поцарапал.
const THREAT_BOSS: float = 1.4
var _clean: int = 0
var _room: float = 0.0
## Меряем ли эту волну и сколько здоровья база потеряла с её начала. Считаем сам урон:
## ремонт посреди волны не должен выдавать тяжёлую волну за чистую.
var _is_measured: bool = false
var _core_seen: int = -1
var _core_hurt: int = 0
var _wave_deaths: int = 0
## Доля здоровья базы, потерянная за волну: меряем в её конце, до починки и улучшений.
var _wave_lost: float = 0.0
var fight_time: float = 0.0
var next_wave_time: float = 0.0
## Особые условия ближайшей волны, см. WaveTwist.
var twist: int = WaveTwist.Kind.NONE:
	set(value):
		twist = value
		Turret.range_factor = WaveTwist.get_value(twist, "tower_range", 1.0)
## Какие порталы открыты: по одному биту на портал.
var open_portals: int = 0:
	set(value):
		_announce_portals(value & ~open_portals)
		open_portals = value
		var portals: Array[Marker3D] = get_portals()
		for i in portals.size():
			if portals[i] is EnemyPortal:
				portals[i].is_open = value >> i & 1

## Сколько секунд ещё действует помощь из зданий.
var power_time: float = 0.0
var ammo_time: float = 0.0

## Через сколько секунд каждая команда снова может ударить с орбиты.
var strike_times: Array[float] = [0.0, 0.0]

var _first_waves: Array[String] = []
## Сколько мобов волны ещё не вышло из порталов.
var _unsent: int = 0
## Те же мобы по порядку: [вид, доля здоровья]. Нужны сохранению.
var _queue: Array = []
## Группы, которым пора выйти, но на карте пока тесно: [группа, точка портала].
var _waiting: Array = []
## Сглаженное время шага боя на выделенном сервере, мс.
var busy: float = 0.0
var _live_limit: int = LIVE_LIMIT
var _live_grow: int = 0
var _step_start: int = 0
var _load_note: int = 0
## Кто остался от волны, прерванной сохранением: придут только они.
var _rest: Array = []
var _check_time: float = 0.0
var _wrong_time: float = 0.0
## Дробная часть починки базы, по команде.
var _repair: Array[float] = [0.0, 0.0]
var _towers: Dictionary[int, TowerPad] = {}
var _last_tower_id: int = 0
var _supplies_sent: int = 0
var _salvages_sent: int = 0
var _missions_sent: int = 0
## Здания, где задания ещё не было: повторяемся, когда обойдём все.
var _sites: Array[String] = []
## Где мы сами попросили построить башни: ждём ответа сервера.
var _wished_towers: Array[Vector3] = []
var _portal_order: Array = []
## Налёты между волнами. В «Двух базах» их нет.
var _raids: Raids
var lab: FoeLab
var _disasters: Disasters
var field_posts: Array[Outpost] = []
var _post_money: float = 0.0
var _post_time: float = 0.0
var _post_quiet: int = 0
var _post_states := PackedInt32Array()
## Охрана вражеских аванпостов: отряды солдат, сколько ждём нового бойца, сколько героев нет рядом.
var _post_squads: Dictionary[int, Squad] = {}
var _guard_wait := PackedFloat32Array()
var _guard_far := PackedFloat32Array()
## Штурм: какой аванпост (минус один — штурма нет), откуда выйдет отряд, сколько до выхода и до отбоя.
var _raid_post: int = -1
var _raid_from := Vector3.ZERO
var _raid_time: float = 0.0
var _raid_left: float = 0.0
var _raid_ring: float = -1.0
var _raid_squad: Squad
## Сохранение боя: только в одиночной обороне.
var saver: BattleSave
## Кого уже встретили в этом бою: подсказку показываем один раз.
var _met: PackedStringArray = []
## Что купил каждый игрок: номер игрока -> предмет -> сколько ступеней.
var _purchases: Dictionary[int, Dictionary] = {}


## Кого сервер умеет показывать игрокам. Список собираем сами: забытый в сцене
## моб у вошедших по сети не появлялся бы вовсе.
func _allow_mobs() -> void:
	var spawner: MultiplayerSpawner = get_parent().get_node_or_null("RobotSpawner")
	if spawner == null:
		return
	var known: Array[String] = []
	for i in spawner.get_spawnable_scene_count():
		known.append(spawner.get_spawnable_scene(i))
	for scene: PackedScene in SCENES.values():
		if scene.resource_path not in known:
			spawner.add_spawnable_scene(scene.resource_path)


func _ready() -> void:
	_allow_mobs()
	_watch_load()
	start_credits = roundi(start_credits * Network.money_factor)
	credits = start_credits
	_first_waves = waves.duplicate()
	_count_waves()
	for home: Structure in get_cores():
		home.add_guard()
		home.add_town(self)
	enemies.child_entered_tree.connect(_on_robot_entered)
	if Network.is_host() and not SpaceBlocks.get_spots().is_empty():
		get_parent().add_child.call_deferred(SpaceBlocks.new())
	if not Network.is_bases:
		_raids = Raids.new(self)
		add_child(_raids)
		lab = FoeLab.new(self)
		add_child(lab)
		_disasters = Disasters.new(self)
		add_child(_disasters)
		_add_field_posts()
		add_child(Allies.new(core))
		if not Network.is_dam:
			var train := ArmoredTrain.new()
			train.name = "ArmoredTrain"
			add_child(train)
		if not Network.is_online():
			saver = BattleSave.new(self)
			add_child(saver)
	core.health.died.connect(_blow_up_core.bind(core))
	if Network.is_host():
		core.health.died.connect(func() -> void: _finish(Outcome.DEFEAT))
		core.health.changed.connect(_send_health.bind(0))
		core.health.changed.connect(_note_core)
		# Пока держится аварийный купол, башни стреляют быстрее: это шанс отбиться.
		core.guard.stood.connect(func() -> void: power_time = maxf(power_time, CoreGuard.STAND_TIME))
	var hero: Player = Player.find_local(get_tree())
	if hero:
		watch(hero)
		hero_joined(hero)
	super()


## Помощь зданий общая для всех пушек: в следующий бой она не переходит.
func _exit_tree() -> void:
	Turret.rushes[Team.RED] = 1.0
	Turret.speed_factor = 1.0
	Blaster.team_bonus = 1.0


## Герой за этим компьютером.
func watch(hero: Player) -> void:
	hero.hit_confirmed.connect(func(is_kill: bool, _is_head: bool) -> void: hero_kills += int(is_kill))


## Любой герой вошёл в бой. Вызывается там, где решается игра.
func hero_joined(hero: Player) -> void:
	hero.health.died.connect(_return_hero.bind(hero))
	hero.health.changed.connect(func(_current: int, _maximum: int) -> void: hero.regen_wait = Player.REGEN_DELAY)
	if Network.is_online():
		_receive_state.rpc_id(hero.peer_id, _describe_cores(), _describe_towers(), _describe_extra())
		for cover: Node in get_tree().get_nodes_in_group("navigation_source"):
			if cover is Cover and cover.stage > 0:
				cover.set_stage.rpc_id(hero.peer_id, cover.stage)
		get_tree().call_group("rovers", "tell", hero.peer_id)
		if get_tree().get_nodes_in_group("player").size() > 1:
			credits += credits_per_teammate


## Товарищ вышел: башня, за которой он сидел, снова стреляет сама.
func hero_left(peer: int) -> void:
	for home: Structure in get_cores():
		home.town.bridge.release(peer)
	_purchases.erase(peer)
	for id: int in _towers:
		if _towers[id].turret.driver == peer:
			_set_driver.rpc(id, 0)


func _physics_process(delta: float) -> void:
	for team in strike_times.size():
		strike_times[team] = maxf(strike_times[team] - delta, 0.0)
	power_time = maxf(power_time - delta, 0.0)
	ammo_time = maxf(ammo_time - delta, 0.0)
	Turret.speed_factor = POWER_FACTOR if power_time > 0.0 else 1.0
	Blaster.team_bonus = POWER_FACTOR if ammo_time > 0.0 else 1.0
	if not Network.is_host() or not _is_running:
		return
	next_wave_time = maxf(next_wave_time - delta, 0.0)
	if outcome == Outcome.NONE:
		fight_time += delta
		_repair_cores(delta)
		if not Network.is_bases:
			_check_wave(delta)
			_send_waiting()
			_watch_field_posts(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("start_wave") and is_preparing():
		request_start()


## Бой идёт: база приносит доход и стреляет.
func is_fighting() -> bool:
	return _is_running and outcome == Outcome.NONE


## Сейчас передышка: можно строить и начать волну раньше.
func is_preparing() -> bool:
	return outcome == Outcome.NONE and next_wave_time > 0.0


func get_seconds_to_wave() -> int:
	return ceili(next_wave_time)


func get_portals() -> Array[Marker3D]:
	var portals: Array[Marker3D] = []
	for node: Node in get_children():
		if node is Marker3D:
			portals.append(node)
	return portals


## Крупно пишет, откуда теперь тоже пойдут враги. На первой волне и так всё ясно.
func _announce_portals(bits: int) -> void:
	if bits == 0 or wave == 0 or not is_inside_tree() or Network.mode == Network.Mode.SERVER:
		return
	var names: PackedStringArray = []
	var portals: Array[Marker3D] = get_portals()
	for i in portals.size():
		if bits >> i & 1 and portals[i] is EnemyPortal:
			names.append(tr(portals[i].title))
	if names:
		get_tree().call_group("player_ui", "show_big", tr("ОТКРЫЛСЯ ПОРТАЛ: %s") % ", ".join(names))


func get_open_portals() -> Array[Marker3D]:
	var portals: Array[Marker3D] = get_portals()
	var result: Array[Marker3D] = []
	for i in portals.size():
		if open_portals >> i & 1:
			result.append(portals[i])
	return result if result else portals


## Откуда ждать врагов, например «север, юг».
func get_portals_text() -> String:
	var names: PackedStringArray = []
	for portal: Marker3D in get_open_portals():
		if portal is EnemyPortal:
			names.append(portal.title)
	return "со всех сторон" if names.size() > 4 else ", ".join(names)


## Кто придёт в следующей волне, например «Паук ×4, Робот ×2».
func get_next_wave_text() -> String:
	var parts: PackedStringArray = []
	# Бесконечные волны сервер придумывает по ходу, у нас они получаются такими же.
	while waves.size() <= wave:
		_add_endless_wave()
	for part: String in _get_parts(wave):
		var kind: String = part.get_slice(" ", 0)
		parts.append("%s ×%d" % [NAMES[kind], _scale_count(kind, part.get_slice(" ", 1).to_int(), wave + 1)])
	return ", ".join(parts)


## База этой команды. В обороне она одна.
func get_core(_team: int) -> Structure:
	return core


func get_cores() -> Array[Structure]:
	return [core]


## Навык «База чинится сама».
func _repair_cores(delta: float) -> void:
	for home: Structure in get_cores():
		_repair[home.team] += _get_team_bonus("repair", home.team) * 0.1 * delta
		if _repair[home.team] >= 1.0:
			_repair[home.team] -= 1.0
			if home.health.is_alive():
				home.health.current = mini(home.health.current + 1, home.health.maximum)


## Наша команда, наша база и наш удар с орбиты: для экрана.
func get_team() -> int:
	return Team.get_local(get_tree())


func get_own_core() -> Structure:
	return get_core(get_team())


func get_strike_time() -> float:
	return strike_times[get_team()]


## Возвращает кредиты команде: например, за проданную башню.
func refund(amount: int, _team: int) -> void:
	credits += amount


## Тратит кредиты, если их хватает.
func pay(cost: int, _team: int = Team.BLUE) -> bool:
	if credits < cost:
		return false
	credits -= cost
	return true


## Итоги боя: звёзды за целую базу и немного чисел.
func get_summary() -> String:
	var part: float = float(core.health.current) / core.health.maximum
	var stars: int = 0
	if outcome == Outcome.VICTORY:
		stars = 3 if part >= 0.9 else (2 if part >= 0.5 else 1)
	var text: String = "%s%s\n" % ["★".repeat(stars), "☆".repeat(3 - stars)] if outcome != Outcome.NONE and not is_endless else ""
	return text + "Уничтожено: %d, из них тобой: %d\nЗаработано кредитов: %d\nВремя: %d:%02d" % [kills, hero_kills, earned, int(fight_time) / 60, int(fight_time) % 60]


## После победы волны продолжаются, пока база не падёт.
func continue_endless() -> void:
	if outcome != Outcome.VICTORY:
		return
	_timer.kill()
	is_endless = true
	_add_endless_wave()
	outcome = Outcome.NONE
	# Кто погиб перед самой победой, тот иначе остался бы лежать.
	if Network.is_host():
		for hero: Player in get_tree().get_nodes_in_group("player"):
			_revive(hero)
	_schedule_next_wave()


## Чем дальше, тем больше мобов. Каждая третья волна — с боссом, а потом и с двумя.
func _add_endless_wave() -> void:
	var extra: int = waves.size() - 8
	var text: String = "spider %d, robot %d, drone %d, strider %d, bomber %d" % [mini(8 + extra * 2, 24), mini(6 + extra, 16), mini(4 + extra, 14), mini(1 + extra / 2, 6), mini(4 + extra, 12)]
	text += ", sniper %d, charger %d, phantom %d, oracle %d" % [mini(1 + extra / 2, 5), mini(1 + extra / 2, 5), mini(1 + extra / 2, 6), mini(1 + extra / 3, 3)]
	text += ", swarmer %d, mirror %d, %s 1" % [mini(16 + extra * 2, 36), mini(1 + extra / 3, 4), CHAMPIONS[waves.size() % CHAMPIONS.size()]]
	text += ", mole %d, siphon %d, interceptor %d" % [mini(2 + extra / 3, 6), mini(1 + extra / 4, 4), mini(2 + extra / 3, 6)]
	text += ", squad %d, siege %d, jammer %d" % [mini(2 + extra / 3, 4), mini(1 + extra / 2, 5), mini(1 + extra / 3, 3)]
	text += ", ravager %d, mender %d, reaper %d" % [mini(1 + extra / 2, 5), mini(1 + extra / 3, 3), mini(1 + extra / 2, 5)]
	text += ", wartank %d, gunship %d, flak %d, raider %d, warjet %d" % [mini(2 + extra / 3, 5), mini(1 + extra / 3, 4), mini(1 + extra / 4, 3), mini(3 + extra / 2, 8), mini(1 + extra / 4, 3)]
	if waves.size() % 3 == 0:
		var first: int = waves.size() / 3
		text = "%s 1, " % BOSSES[first % 3] + text
		if waves.size() >= 14:
			text = "%s 1, " % BOSSES[(first + 1) % 3] + text
	waves.append(text)
	robots_per_wave.append(_count_robots(_read_wave(text, waves.size()), waves.size()))


## База взрывается несколько раз подряд.
func _blow_up_core(core: Structure) -> void:
	for i in 5:
		Blast.burst(core, core.global_position + Vector3(randf_range(-2, 2), 0.5 + i * 0.7, randf_range(-2, 2)), 1.2 + i * 0.35)
		await get_tree().create_timer(0.22, false).timeout


## Чем больше героев, тем больше мобов. Босс всегда один.
func _scale_count(kind: String, count: int, number: int = 1) -> int:
	# Носителей больше не становится: каждый и так приводит своё звено.
	if kind in BOSSES or kind in CHAMPIONS or kind == "carrier":
		return count
	if kind in RARE:
		return count + maxi(get_tree().get_nodes_in_group("player").size() - 1, 0)
	# Отрядов за каждого товарища на один больше, зато они не раздуваются.
	if kind == "squad":
		return count + maxi(get_tree().get_nodes_in_group("player").size() - 1, 0)
	var teammates: int = maxi(get_tree().get_nodes_in_group("player").size() - 1, 0)
	# С каждой волной толпа больше: к 20-й волне — вдвое с лишним.
	count = roundi(count * WaveTwist.get_value(twist, "count", 1.0) * (1.0 + count_growth * (number - 1)) * pow(threat, 0.6))
	return maxi(roundi(count * Difficulty.get_value("count") * (1.0 + mobs_per_teammate * teammates)), 1)


func _count_waves() -> void:
	robots_per_wave.clear()
	for i in waves.size():
		robots_per_wave.append(_count_robots(_read_wave(waves[i], i + 1), i + 1))


## Сколько солдат в отряде волны с этим номером.
func _get_squad_size(number: int) -> int:
	return clampi(2 + number / 2, 3, SQUAD.size())


## Сколько мобов выйдет: отряд — это сразу несколько.
func _count_robots(kinds: Array[String], number: int) -> int:
	return kinds.size() + kinds.count("squad") * (_get_squad_size(number) - 1)


## Кто выйдет в этой волне. Особая волна оставляет только своих: одних летающих или одних великанов.
func _get_parts(index: int) -> PackedStringArray:
	var parts: PackedStringArray = waves[index].split(", ")
	var only: Array = WaveTwist.get_value(twist, "only", []) if index == wave else []
	if only.is_empty():
		return _add_hunters(parts, index)
	var kept: PackedStringArray = []
	for part: String in parts:
		if part.get_slice(" ", 0) in only:
			kept.append(part)
	return _add_hunters(kept if not kept.is_empty() else parts, index)


## Кого враг добавил сам: ответ разведки (FoeLab) и особой волны.
func _add_hunters(parts: PackedStringArray, index: int) -> PackedStringArray:
	if index != wave or lab == null:
		return parts
	var more: Dictionary = lab.get_hunters()
	var from_twist: Dictionary = WaveTwist.get_value(twist, "extra", {})
	for kind: String in from_twist:
		more[kind] = more.get(kind, 0) + from_twist[kind]
	for i in parts.size():
		var kind: String = parts[i].get_slice(" ", 0)
		if more.has(kind):
			parts[i] = "%s %d" % [kind, parts[i].get_slice(" ", 1).to_int() + more[kind]]
			more.erase(kind)
	for kind: String in more:
		parts.append("%s %d" % [kind, more[kind]])
	return parts


## Превращает строку в список видов: босс первым, остальные вперемешку.
func _read_wave(text: String, number: int = 1) -> Array[String]:
	var kinds: Array[String] = []
	for part: String in text.split(", "):
		var kind: String = part.get_slice(" ", 0)
		for i in _scale_count(kind, part.get_slice(" ", 1).to_int(), number):
			kinds.append(kind)
	kinds.shuffle()
	# Все боссы идут первыми: каждому достанется свой портал.
	var bosses: Array[String] = kinds.filter(func(each: String) -> bool: return each in BOSSES)
	var others: Array[String] = kinds.filter(func(each: String) -> bool: return each not in BOSSES)
	kinds = bosses + others
	return kinds


func _schedule_next_wave() -> void:
	_wait_for_wave(first_delay if wave == 0 else wave_delay)
	if lab and wave > 0:
		lab.study(wave + 1)
	twist = _pick_twist()
	_open_next_portals()
	_raids.plan(wave)
	if saver and wave > 0:
		saver.save_checkpoint()


func _wait_for_wave(time: float) -> void:
	next_wave_time = time
	_timer = create_tween()
	_timer.tween_interval(time)
	_timer.tween_callback(_start_next_wave)


## В «Двух базах» волн нет, поэтому и условий нет.
func _pick_twist() -> int:
	var kind: int = WaveTwist.pick(wave + 1, _has_boss(waves[wave]), twist)
	# «Эволюция» без вывода разведки ничего не меняет, а награду платит.
	if kind == WaveTwist.Kind.EVOLUTION and (lab == null or lab.source <= 0):
		return WaveTwist.Kind.ASSAULT if twist != WaveTwist.Kind.ASSAULT and wave + 1 >= WaveTwist.KINDS[WaveTwist.Kind.ASSAULT].from else WaveTwist.Kind.NONE
	return kind


func _has_boss(text: String) -> bool:
	return BOSSES.any(func(kind: String) -> bool: return kind + " " in text)


## Порталы открываются по одному, и открытые уже не закрываются:
## можно строить оборону там, где она нужна.
func _open_next_portals() -> void:
	var portals: Array[Marker3D] = get_portals()
	if _portal_order.is_empty():
		_portal_order = range(portals.size())
		_portal_order.shuffle()
		# Порталы за зданиями просыпаются последними.
		var rear: Array = _portal_order.filter(func(i: int) -> bool: return portals[i] is EnemyPortal and portals[i].is_rear)
		_portal_order = _portal_order.filter(func(i: int) -> bool: return i not in rear) + rear
	var count: int = mini(portals_per_wave[mini(wave, portals_per_wave.size() - 1)], portals.size())
	var bits: int = 0
	for i in count:
		bits |= 1 << _portal_order[i]
	# «Клещи»: на одну волну открыты и ближние ворота, а где их нет — все.
	if WaveTwist.get_value(twist, "rear", false):
		var before: int = bits
		for i in portals.size():
			if portals[i] is EnemyPortal and portals[i].is_rear:
				bits |= 1 << i
		if bits == before:
			bits = (1 << portals.size()) - 1
	open_portals = bits


## Новая волна сама вернёт базе купол: в передышке его не продаём.
func will_refill_stand() -> bool:
	return is_preparing() and _rest.is_empty()


func _note_core(current: int, _maximum: int) -> void:
	if _core_seen > current:
		_core_hurt += _core_seen - current
	_core_seen = current


## Считает угрозу на новую волну. Вложенное видно по доходу сверх убийств: от него же считаются
## очки прокачки, на него куплены башни, база и поезд. Прошлая волна без потерь добавляет, тяжёлая — снимает.
func _update_threat() -> void:
	if Network.is_bases or core == null:
		return
	var heroes: int = maxi(get_tree().get_nodes_in_group("player").size(), 1)
	var is_easy: bool = Difficulty.level < Difficulty.NORMAL
	if _is_measured and wave > 0:
		var lost: float = _wave_lost
		if lost <= 0.02 and _wave_deaths == 0:
			# Разгон начинается с поздних волн, а на «Лёгкой» его нет совсем.
			_clean = 0 if is_easy or wave < THREAT_LATE - 1 else _clean + 1
			_form += 0.1 * clampi(_clean, 1, 4)
			if _clean > 1:
				_room = minf(_room + ROOM_STEP, ROOM_TOP)
		elif lost > 0.12 or _wave_deaths >= heroes * 2:
			_form -= 0.15 + minf(_room, ROOM_STEP)
			_clean = 0
			_room = maxf(_room - ROOM_STEP, 0.0)
		else:
			_clean = 0
		_form = clampf(_form, -0.2, 0.2 if is_easy else 0.3 + THREAT_GROWTH * maxi(wave - THREAT_LATE, 0) + _room)
	_is_measured = true
	_core_seen = core.health.current
	_core_hurt = 0
	_wave_deaths = 0
	_wave_lost = 0.0
	# Вложенное — это потраченное: сколько пришло минус сколько лежит. Сравниваем с тем, что дают
	# одни убийства и награда за волну: кто тратит ровно столько, получает обычных врагов.
	# Надбавка за награду — тоже сила: без неё богатая команда выглядела бы обычной.
	var plain: float = maxf(_kill_income / (1.0 + _get_team_bonus("bounty", Team.BLUE)) + credits_per_wave * wave, 300.0)
	var spent: float = maxf(start_credits + earned - credits, 0.0)
	var extra: float = clampf(spent / plain - 1.0, 0.0, 1.5)
	var top: float = THREAT_HIGH_EASY if is_easy else THREAT_HIGH + THREAT_GROWTH * maxi(wave - THREAT_LATE, 0) + _room
	var before: float = threat
	var step: float = THREAT_STEP
	if wave >= THREAT_LATE:
		step = minf(THREAT_STEP_LATE + CLEAN_STEP * _clean * float(_room > 0.0), CLEAN_STEP_TOP)
	var goal: float = clampf(1.0 + THREAT_WEALTH * extra + _form, THREAT_LOW, top)
	threat = move_toward(threat, goal, step if goal > threat else EASE_STEP)
	if wave > 0 and absf(threat - before) > 0.005:
		_tell_threat.rpc(roundi(threat * 100.0), threat > before)


## Проиграли волну и пробуем снова: враг слабеет с каждой попыткой.
func ease_threat(state: Dictionary) -> void:
	state.threat = maxf(state.get("threat", 1.0) * 0.8, THREAT_LOW)
	state.form = maxf(minf(state.get("form", 0.0), state.threat - 1.0) - 0.3, -0.2)
	state.room = maxf(state.get("room", 0.0) - ROOM_STEP, 0.0)
	state.clean = 0
	state.erase("lost")


@rpc("authority", "call_local", "reliable")
func _tell_threat(percent: int, is_up: bool) -> void:
	threat = percent / 100.0
	if Network.mode == Network.Mode.SERVER:
		return
	var text: String = tr("Угроза ×%s: враги усилены под вашу силу") if is_up else tr("Угроза ×%s: враги ослаблены")
	get_tree().call_group("hud", "show_news", text % String.num(threat, 2), Color(1.0, 0.55, 0.3) if is_up else Color(0.6, 0.85, 1.0))


func _start_next_wave() -> void:
	next_wave_time = 0.0
	if outcome != Outcome.NONE:
		return
	var is_resumed: bool = not _rest.is_empty()
	if not is_resumed:
		_update_threat()
		core.guard.refill_stand.rpc()
	var groups: Array = _group_rest() if is_resumed else _group_wave(_read_wave(", ".join(_get_parts(wave)), wave + 1), wave + 1)
	wave += 1
	var surges: Array[Array] = _split_surges(groups)
	groups = []
	for surge: Array in surges:
		groups.append_array(surge)
	# Подкрепление вражеских аванпостов: строки [группа, место]. Выходит первым и входит в счёт волны.
	var help: Array = _stir_posts(groups) if not is_resumed else []
	_queue.clear()
	for row: Array in help:
		_queue.append_array(row[0])
	for group: Array in groups:
		_queue.append_array(group)
	_robots_left = _queue.size()
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.health.is_alive():
			hero.health.restore()
	# За передышку башни чинятся сами.
	for turret: Turret in get_tree().get_nodes_in_group("turrets"):
		turret.health.restore()
	MapRuin.heal(get_tree())
	var gates: Array[Marker3D] = get_open_portals()
	if wave > 1 and not is_resumed:
		for i in WaveTwist.get_value(twist, "supplies", 1):
			_send_supply(8.0 + i * 14.0, wave)
	# Груз и задание этой волны уже были до сохранения.
	if not is_resumed:
		_send_mission(wave)
	_unsent = _robots_left
	_timer = create_tween()
	_waiting.clear()
	for row: Array in help:
		_timer.tween_callback(_waiting.append.bind(row))
		_timer.tween_interval(spawn_interval)
	var boss_gate: int = 0
	# Конец каждого вала, считая с начала волны.
	var ends: Array[int] = []
	for surge: Array in surges:
		ends.append(surge.size() + (ends.back() if not ends.is_empty() else 0))
	var step: float = spawn_interval
	var pause: float = 0.0
	if wave >= SURGE_FROM and not Network.is_bases:
		var size: int = maxi(surges[0].size(), 1)
		step = clampf(SURGE_TIME / size, SURGE_STEP, spawn_interval)
		# Волна не должна тянуться дольше, чем если бы враги шли ровной цепочкой.
		pause = clampf(size * (spawn_interval - step) - SURGE_GAP, 3.0, SURGE_PAUSE)
	var last_gate: Marker3D = null
	for i in groups.size():
		var group: Array = groups[i]
		var gate: Marker3D = gates.pick_random()
		# Соседи по толпе не выходят из одних ворот подряд: иначе появятся друг в друге.
		if gate == last_gate and gates.size() > 1:
			gate = gates[(gates.find(gate) + 1) % gates.size()]
		last_gate = gate
		# Боссы расходятся по разным порталам: каждому свой.
		if group[0][0] in BOSSES:
			gate = gates[boss_gate % gates.size()]
			boss_gate += 1
		# Гиганты выходят только из больших дальних ворот.
		if group[0][0] in GIANTS:
			var far: Array = gates.filter(func(each: Marker3D) -> bool: return (each.global_position * Vector3(1, 0, 1)).length() > EnemyPortal.GRAND_RANGE)
			if not far.is_empty():
				gate = far[boss_gate % far.size()]
		_timer.tween_callback(_waiting.append.bind([group, gate.global_position]))
		_timer.tween_interval(step)
		if pause <= 0.0 or i + 1 == groups.size():
			continue
		var number: int = ends.find(i + 1) + 2
		if number > 1:
			_timer.tween_interval(pause)
			# Пустая группа — знак начала вала: новость выйдет, когда до него дойдёт очередь.
			_timer.tween_callback(_waiting.append.bind([[], number, surges.size()]))
		elif _get_turn(groups[i + 1][0][0]) == 3 and _get_turn(group[0][0]) < 3:
			_timer.tween_interval(SURGE_GAP)


## Делит волну на валы. Боссы расходятся по валам поровну: все разом они сносили базу за секунды.
## Внутри вала босс идёт первым, за ним медленные, быстрые последними.
func _split_surges(groups: Array) -> Array[Array]:
	if Network.is_bases or wave < SURGE_FROM or groups.is_empty():
		return [groups]
	var size: int = SURGE_SIZE + SURGE_GROWTH * (wave - SURGE_FROM)
	var count: int = mini(ceili(float(groups.size()) / size), SURGE_COUNT)
	var bosses: Array = groups.filter(func(group: Array) -> bool: return group[0][0] in BOSSES)
	var others: Array = groups.filter(func(group: Array) -> bool: return group[0][0] not in BOSSES)
	size = ceili(float(others.size()) / count)
	var surges: Array[Array] = []
	for i in count:
		var surge: Array = []
		for number in range(i, bosses.size(), count):
			surge.append(bosses[number])
		var part: Array = others.slice(i * size, (i + 1) * size)
		for turn in [1, 2, 3]:
			surge.append_array(part.filter(func(group: Array) -> bool: return _get_turn(group[0][0]) == turn))
		if not surge.is_empty():
			surges.append(surge)
	return surges


func _get_turn(kind: String) -> int:
	return 0 if kind in BOSSES else 1 if kind in SLOW else 3 if kind in QUICK else 2


func _tell_surge(number: int, count: int) -> void:
	if outcome == Outcome.NONE:
		_show_surge.rpc(number, count)


@rpc("authority", "call_local", "reliable")
func _show_surge(number: int, count: int) -> void:
	get_tree().call_group("hud", "show_news", tr("Вал %d из %d: враги идут толпой") % [number, count], Color(1.0, 0.55, 0.3))


## Кто с кем выходит: солдаты отрядом, остальные по одному.
func _group_wave(kinds: Array[String], number: int) -> Array:
	var groups: Array = []
	for kind: String in kinds:
		if kind == "squad":
			groups.append(_make_squad(_get_squad_size(number)))
		else:
			groups.append([[kind, 1.0]])
	return groups


func _make_squad(size: int) -> Array:
	return SQUAD.slice(0, size).map(func(kind: String) -> Array: return [kind, 1.0])


## То же для врагов, которые остались от прерванной волны.
func _group_rest() -> Array:
	var groups: Array = []
	var soldiers: Array = _rest.filter(func(row: Array) -> bool: return row[0] in SQUAD)
	for row: Array in _rest:
		if row[0] not in SQUAD:
			groups.append([row])
	for i in range(0, soldiers.size(), SQUAD.size()):
		groups.append(soldiers.slice(i, i + SQUAD.size()))
	_rest = []
	return groups


## Выпускает по одной группе за шаг, пока на карте есть место. Босс выходит всегда.
func _send_waiting() -> void:
	if _waiting.is_empty() or not Network.is_host():
		return
	var group: Array = _waiting[0][0]
	if group.is_empty():
		_tell_surge(_waiting[0][1], _waiting[0][2])
		_waiting.remove_at(0)
		return
	if group[0][0] not in BOSSES and get_tree().get_nodes_in_group("enemies").size() >= _live_limit:
		return
	_send_group(group, _waiting[0][1])
	_waiting.remove_at(0)


## Сколько врагов сейчас можно держать на карте.
func get_live_limit() -> int:
	return _live_limit


## Замеряет, сколько времени сервер тратит на шаг боя: от начала шага физики
## до начала кадра (скрипты врагов и сама физика).
func _watch_load() -> void:
	if Network.mode != Network.Mode.SERVER:
		return
	get_tree().physics_frame.connect(func() -> void: _step_start = Time.get_ticks_usec())
	get_tree().process_frame.connect(_note_load)


func _note_load() -> void:
	if _step_start == 0:
		return
	var took: float = (Time.get_ticks_usec() - _step_start) / 1000.0
	_step_start = 0
	# Сглаживаем примерно за секунду: один долгий шаг ничего не решает.
	busy = lerpf(busy, took, 0.03)
	_load_note += 1
	if _load_note >= 1800:
		# Раз в полминуты пишем в журнал сервера, чтобы потом видеть запас мощности.
		_load_note = 0
		var count: int = get_tree().get_nodes_in_group("enemies").size()
		if count > 0:
			print("Нагрузка: шаг %.1f мс из 16.6, врагов %d, предел %d, волна %d" % [busy, count, _live_limit, wave])
	if busy > BUSY_HIGH:
		_live_limit = clampi(get_tree().get_nodes_in_group("enemies").size(), LIVE_FLOOR, LIVE_LIMIT)
	elif busy < BUSY_LOW and _live_limit < LIVE_LIMIT:
		_live_grow += 1
		# Прибавляем понемногу: по врагу раз в четверть секунды.
		if _live_grow >= 15:
			_live_grow = 0
			_live_limit += 1


func _send_group(group: Array, point: Vector3) -> void:
	if group[0][0] in SQUAD:
		_send_squad(point, group)
	else:
		_wound(_send_robot(group[0][0], point), group[0][1])
	# Десант Дредноута выходит сверх волны, поэтому вычитаем здесь, а не в _send_squad.
	_unsent -= group.size()
	_queue = _queue.slice(group.size())


func _wound(robot: Robot, share: float) -> void:
	if share < 1.0:
		robot.health.current = maxi(roundi(robot.health.maximum * share), 1)


## Сверяет счёт с теми, кто на самом деле жив. Если моб пропал без следа или
## провалился под карту, бой всё равно пойдёт дальше.
func _check_wave(delta: float) -> void:
	_check_time -= delta
	if _check_time > 0.0 or _robots_left <= 0 or is_preparing():
		return
	_check_time = 1.0
	var alive: int = 0
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if not robot.health.is_alive() or not robot.health.died.is_connected(_on_robot_died):
			continue
		alive += 1
		if robot.global_position.y < -8.0:
			robot.global_position = get_open_portals()[0].global_position + Vector3.UP
			robot.velocity = Vector3.ZERO
	_wrong_time = _wrong_time + 1.0 if alive + _unsent != _robots_left else 0.0
	if _wrong_time < 4.0:
		return
	_wrong_time = 0.0
	push_warning("Счёт волны разошёлся: ждём %d, живы %d" % [_robots_left, alive + _unsent])
	_unsent = maxi(_unsent, 0)
	_robots_left = alive + _unsent
	if _robots_left <= 0:
		_robots_left = 1
		_on_robot_died()


## Отряд выходит весь сразу, тесной группой, и дальше действует сообща.
func _send_squad(point: Vector3, group: Array) -> void:
	var squad := Squad.new()
	for i in group.size():
		var place: Vector3 = point + Vector3(1.3 * (i % 3 - 1), 0.0, 1.3 * (i / 3 - 0.5))
		var trooper: Robot = _send_robot(group[i][0], place)
		_wound(trooper, group[i][1])
		if trooper is Trooper:
			squad.add(trooper)


## Дредноут высадил десант: солдаты сверх волны, но дождаться их надо.
func _drop_squad(point: Vector3) -> void:
	if outcome != Outcome.NONE or get_tree().get_nodes_in_group("enemies").size() > 60:
		return
	_robots_left += 3
	_send_squad(NavigationServer3D.map_get_closest_point(get_viewport().find_world_3d().navigation_map, point * Vector3(1, 0, 1)), _make_squad(3))


func _send_robot(kind: String, point: Vector3) -> Robot:
	var robot: Robot = _spawn_robot(point, SCENES[kind])
	robot.goal = core
	var crowd: float = 1.0 + health_per_teammate * maxi(get_tree().get_nodes_in_group("player").size() - 1, 0)
	robot.health.maximum = maxi(roundi(robot.health.maximum * (1.0 + health_growth * (wave - 1)) * WaveTwist.get_value(twist, "health", 1.0) * crowd * (pow(minf(threat, THREAT_BOSS), 0.6) if kind in BOSSES else pow(threat, 0.5))), 1)
	robot.walk_speed *= WaveTwist.get_value(twist, "speed", 1.0) * minf(1.0 + speed_growth * maxi(wave - 1, 0), SPEED_TOP)
	robot.damage = maxi(roundi(robot.damage * (1.0 + damage_growth * (wave - 1))), 1)
	Difficulty.apply(robot)
	# Элитные появляются со второй волны, и чем дальше, тем чаще.
	var chance: float = minf(0.04 * (wave - 1) * Difficulty.get_value("elite"), 0.65) + WaveTwist.get_value(twist, "elite", 0.0)
	if kind not in BOSSES and kind not in CHAMPIONS and kind != "bomber" and kind != "swarmer" and randf() < chance:
		robot.make_elite(randi_range(1, 3) as Robot.Elite)
		# С 10-й волны элитные ещё и крепче.
		if wave >= VETERAN_WAVE:
			robot.health.maximum = roundi(robot.health.maximum * VETERAN_HEALTH)
	if lab:
		lab.equip(robot)
	robot.health.restore()
	robot.health.died.connect(_pay_bounty.bind(robot))
	if kind in BOSSES:
		robot.called_help.connect(_send_help)
	if robot is Dreadnought:
		robot.dropped_squad.connect(_drop_squad)
	if robot is Boss:
		robot.called_escort.connect(_send_escort)
	return robot


## Моб появился: у всех игроков вешаем полоску здоровья и готовим надпись с наградой.
func _on_robot_entered(node: Node) -> void:
	if not node is Robot or Network.mode == Network.Mode.SERVER:
		return
	if not node.is_node_ready():
		await node.ready
	var robot: Robot = node
	robot.health.died.connect(_show_bounty.bind(robot))
	var kind: String = robot.scene_file_path.get_file().get_basename()
	if TIPS.has(kind) and not _met.has(kind):
		_met.append(kind)
		get_tree().call_group("player_ui", "show_big", TIPS[kind])
	# У босса своя большая полоска наверху экрана.
	if robot is Boss:
		boss_appeared.emit(robot)
	else:
		HealthBar.attach(robot, robot.health, robot.aim_height * 1.35 + 0.9, 1.1 if robot.aim_height < 1.6 else 2.2, Color(1.0, 0.32, 0.22))


## Игрок сбил шар оракула: пусть он исчезнет и у остальных.
func tell_orb_popped(orb: String) -> void:
	_pop_orb.rpc(orb)


@rpc("any_peer", "call_remote", "reliable")
func _pop_orb(orb: String) -> void:
	# Символы из чужого имени в путь не пускаем.
	var node: Node = enemies.get_node_or_null(NodePath(orb.validate_node_name()))
	if node and node.has_method("pop"):
		node.call("pop")


## Босс вызвал пауков: выпускаем их из ворот сверх волны.
func _send_help(count: int) -> void:
	if outcome != Outcome.NONE:
		return
	var gates: Array[Marker3D] = get_open_portals()
	# На карте и так тесно: подмога не придёт.
	count = mini(count, maxi(_live_limit + 10 - get_tree().get_nodes_in_group("enemies").size(), 0))
	_robots_left += count
	for i in count:
		_send_robot("spider", gates[i % gates.size()].global_position + Vector3(i, 0.0, 0.0))


func _pay_bounty(robot: Robot) -> void:
	var reward: int = _get_reward(robot, _get_team_bonus("bounty", Team.BLUE))
	credits += reward
	kills += 1
	earned += reward
	_kill_income += reward


func _get_reward(robot: Robot, bonus: float = 0.0) -> int:
	return maxi(roundi(robot.bounty * Difficulty.get_value("bounty") * (1.0 + bonus) * (1.0 + WaveTwist.get_value(twist, "reward", 0.0))), 1)


## Через несколько секунд после начала волны с неба падает груз.
## Он далеко от базы: сходить за ним или остаться — решать игроку.
func _send_supply(delay: float, number: int) -> void:
	await get_tree().create_timer(delay, false).timeout
	if not is_inside_tree() or outcome != Outcome.NONE or wave != number:
		return
	for i in 40:
		var point := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * (randf_range(17.0, 33.0) if randf() < 0.4 else randf_range(58.0, 78.0))
		if not Canyon.is_open(point, 3.0):
			continue
		if get_place_problem(point).is_empty() or _towers.size() >= MAX_TOWERS:
			_supplies_sent += 1
			_drop_supply.rpc(_supplies_sent, point, SUPPLY_REWARD + 60 * number)
			return


@rpc("authority", "call_local", "reliable")
func _drop_supply(id: int, point: Vector3, reward: int) -> void:
	SupplyDrop.launch(self, id, point, reward)


## Груз открыт: кредиты команде. Зовёт сам груз, и только на сервере.
# --- Аванпосты ---

## Ставит аванпосты обороны. Места одни и те же у всех, поэтому по сети идут только их состояния.
## Ближние три — ничьи, дальние (STRONGHOLDS) с начала боя держит враг.
func _add_field_posts() -> void:
	if Network.is_dam or not has_node("../Pads"):
		return
	# Пушки вражеских аванпостов стреляют реже наших: герою хватает и этого.
	Turret.rushes[Team.RED] = Outpost.ENEMY_RUSH
	var places: Array[Vector3] = FIELD_POSTS + STRONGHOLDS
	for i in places.size():
		var post: Outpost = load("res://scenes/defense/outpost.tscn").instantiate()
		post.name = "FieldPost%d" % i
		post.is_field = true
		post.index = i
		post.letter = Outpost.LETTERS[i]
		post.income = POST_INCOME
		post.position = places[i]
		if i >= FIELD_POSTS.size():
			post.is_stronghold = true
			post.start_holder = Team.RED
			post.start_level = STRONGHOLD_LEVEL
		post.add_to_group(BattleSave.GROUP)
		get_node("../Pads").add_child(post)
		field_posts.append(post)
		post.reset()
	_guard_wait.resize(places.size())
	_guard_far.resize(places.size())


## Сервер: кто стоит у аванпостов, доход, охрана, штурм, рассылка состояний.
func _watch_field_posts(delta: float) -> void:
	if field_posts.is_empty():
		return
	for post: Outpost in field_posts:
		var before: int = post.holder
		var level_was: int = post.level
		if post.advance(delta):
			_on_post_taken(post, before, level_was)
		if post.holder == Team.BLUE:
			_post_money += post.get_income() * delta
	if _post_money >= 1.0:
		var whole: int = floori(_post_money)
		_post_money -= whole
		# Доход аванпостов не идёт в счёт очков прокачки.
		refund(whole, Team.BLUE)
	_post_time -= delta
	if _post_time <= 0.0:
		_post_time = 0.25
		_tend_posts(0.25)
		var states := PackedInt32Array()
		for post: Outpost in field_posts:
			states.append(post.pack())
		if states != _post_states:
			_post_states = states
			_post_quiet = 0
		# Изредка шлём и без перемен: так состояние узнаёт тот, кто только вошёл.
		_post_quiet += 1
		if Network.is_online() and (_post_quiet == 1 or _post_quiet % 8 == 0):
			_show_posts.rpc(states)


## Аванпост сменил хозяина. Наш захват вражеского — награда, вражеский — отряд остаётся охраной.
func _on_post_taken(post: Outpost, before: int, level_was: int) -> void:
	var reward: int = 0
	var index: int = post.index
	if post.holder == Team.BLUE:
		if before == Team.RED:
			reward = post.take_reward(level_was)
			take_supply(reward)
		# Уцелевшая охрана стояла вне круга: место ей держать больше незачем.
		_release(post.guards, _post_squads.get(index))
		post.garrison = 0
	else:
		_drop_dead(post.raiders)
		post.guards.assign(post.raiders)
		post.raiders.clear()
		post.garrison = post.guards.size()
		for i in post.guards.size():
			post.guards[i].take_post(_get_ring_place(post, i, GUARD_RING))
		if _raid_post == index:
			if _raid_squad:
				_post_squads[index] = _raid_squad
			_end_raid()
	_guard_wait[index] = 0.0
	_guard_far[index] = 0.0
	_post_time = 0.0
	_tell_post.rpc(index, post.holder, before, reward)


## Бойцы больше не держат место: идут на базу, как все.
func _release(troops: Array[Robot], squad: Squad) -> void:
	for i in troops.size():
		if is_instance_valid(troops[i]) and troops[i].health.is_alive():
			troops[i].take_post(Vector3.INF)
	troops.clear()
	if squad:
		squad.objective = Vector3.INF


## Убирает из списка погибших и удалённых. Возвращает, сколько убрал.
func _drop_dead(troops: Array[Robot]) -> int:
	var gone: int = 0
	for i in range(troops.size() - 1, -1, -1):
		# Удалённого бойца нельзя класть в переменную с типом: проверяем по номеру.
		if not is_instance_valid(troops[i]) or not troops[i].health.is_alive():
			troops.remove_at(i)
			gone += 1
	return gone


## Место в кругу у аванпоста, куда можно встать.
func _get_ring_place(post: Outpost, number: int, ring: float) -> Vector3:
	var angle: float = TAU * number / 6.0 + 0.35
	var place: Vector3 = post.global_position * Vector3(1, 0, 1) + Vector3(cos(angle), 0.0, sin(angle)) * ring
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, place)


## Раз в четверть секунды: охрана вражеских аванпостов и штурм нашего.
func _tend_posts(step: float) -> void:
	var heroes: Array[Vector3] = []
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.health.is_alive():
			heroes.append(hero.global_position)
	for post: Outpost in field_posts:
		_drop_dead(post.raiders)
		post.garrison = maxi(post.garrison - _drop_dead(post.guards), 0)
		if post.holder == Team.RED:
			_tend_guards(post, heroes, step)
	_tend_raid(step)


func _tend_guards(post: Outpost, heroes: Array[Vector3], step: float) -> void:
	var index: int = post.index
	# Пока герои сбили поле и штурмуют, новые бойцы не приходят.
	if post.garrison < post.get_garrison_size() and (post.level < 2 or post.has_live_shield()):
		_guard_wait[index] += step
		if _guard_wait[index] >= GUARD_REFILL:
			_guard_wait[index] = 0.0
			post.garrison += 1
	# Под живым полем охрана прикрыта и от того, что бьёт мимо купола (супер-башни, поезд): урон вдвое меньше.
	if post.has_live_shield():
		for guard: Variant in post.guards:
			if is_instance_valid(guard) and guard.health.is_alive():
				guard.ward(0.6)
	var nearest: float = INF
	for point: Vector3 in heroes:
		nearest = minf(nearest, point.distance_to(post.global_position))
	if nearest < GUARD_WAKE:
		_guard_far[index] = 0.0
		# По одному за раз: шесть появлений в один шаг — рывок.
		if post.guards.size() < post.garrison and get_tree().get_nodes_in_group("enemies").size() < _live_limit + 12:
			_send_guard(post)
	elif nearest > GUARD_SLEEP and not post.guards.is_empty():
		_guard_far[index] += step
		if _guard_far[index] >= GUARD_SLEEP_TIME:
			_guard_far[index] = 0.0
			# Героев рядом давно нет: охрана уходит с карты, но числится за аванпостом.
			for i in post.guards.size():
				post.guards[i].queue_free()
			post.guards.clear()


func _send_guard(post: Outpost) -> void:
	var number: int = post.guards.size()
	var kinds: Array = Outpost.GARRISON[post.level - 1]
	var kind: String = kinds[number % kinds.size()]
	var place: Vector3 = _get_ring_place(post, number, GUARD_RING)
	# Сверх волны: чтобы она закончилась, охрану выбивать не обязательно. Цель остаётся базой, место держит пост.
	var robot: Robot = send_extra(kind, place)
	robot.take_post(place)
	# За охрану не платят: она возвращается каждые 25 с, и это была бы бесконечная добыча.
	# Награда — за сам захват аванпоста.
	robot.bounty = 0
	if number < Outpost.GARRISON_ELITE[post.level - 1] and robot.elite == Robot.Elite.NONE and kind not in CHAMPIONS:
		robot.make_elite(randi_range(1, 3) as Robot.Elite)
	post.guards.append(robot)
	if robot is Trooper:
		var squad: Squad = _post_squads.get(post.index)
		if squad == null or squad.is_gone():
			squad = Squad.new()
			_post_squads[post.index] = squad
		squad.objective = post.global_position
		squad.add(robot)


## Начало волны: вражеские аванпосты растут, готовят штурм и шлют подкрепление.
## Возвращает подкрепление строками [группа, место]: оно выходит из аванпоста, а не из ворот.
func _stir_posts(groups: Array) -> Array:
	var help: Array = []
	if field_posts.is_empty():
		return help
	var pool: Array[String] = []
	for group: Array in groups:
		var kind: String = group[0][0]
		if group.size() == 1 and kind not in BOSSES and kind not in CHAMPIONS and kind not in POST_HELP_SKIP:
			pool.append(kind)
	var grown := PackedStringArray()
	var map: RID = get_world_3d().navigation_map
	for post: Outpost in field_posts:
		if post.holder != Team.RED:
			continue
		var strength: int = post.level
		# Пока герои сбили поле или занимают круг, аванпост не растёт: иначе рост возвращал поле и срывал штурм.
		var is_under_siege: bool = post.progress > 0.0 or (post.level >= 2 and not post.has_live_shield())
		if wave % POST_GROW_WAVES == 0 and post.level < Outpost.MAX_LEVEL and not is_under_siege:
			post.grow()
			grown.append(post.letter)
		if wave < POST_HELP_WAVE:
			continue
		var flat: Vector3 = post.global_position * Vector3(1, 0, 1)
		var way: Vector3 = flat.direction_to(core.global_position * Vector3(1, 0, 1))
		# Подкрепление считаем по уровню до роста: иначе на волнах роста приходил бы двойной скачок.
		for i in strength:
			var place: Vector3 = flat + way * 12.0 + way.cross(Vector3.UP) * (i - (strength - 1) * 0.5) * 1.6
			help.append([[[pool.pick_random() if pool else "robot", 1.0]], NavigationServer3D.map_get_closest_point(map, place)])
	if not grown.is_empty() or not help.is_empty():
		_tell_stir.rpc(", ".join(grown), help.size())
	_plan_raid()
	_post_time = 0.0
	return help


## Выбирает наш аванпост для штурма: тот, что ближе всех к вражескому аванпосту или к открытым воротам.
func _plan_raid() -> void:
	if _raid_post >= 0 or wave < RAID_WAVE or (wave - RAID_WAVE) % RAID_EVERY != 0:
		return
	var sources: Array[Vector3] = []
	for post: Outpost in field_posts:
		if post.holder == Team.RED:
			sources.append(post.global_position)
	for gate: Marker3D in get_open_portals():
		sources.append(gate.global_position)
	var best_distance: float = INF
	for post: Outpost in field_posts:
		if post.holder != Team.BLUE:
			continue
		for point: Vector3 in sources:
			if point.distance_to(post.global_position) < best_distance:
				best_distance = point.distance_to(post.global_position)
				_raid_post = post.index
				_raid_from = point
	_raid_time = RAID_START + RAID_WARNING
	_raid_left = 0.0


func _tend_raid(step: float) -> void:
	if _raid_post < 0:
		return
	var post: Outpost = field_posts[_raid_post]
	if _raid_time > 0.0:
		# Отряд ещё не вышел.
		_raid_time -= step
		if post.holder != Team.BLUE:
			_end_raid()
		elif not post.is_raided and _raid_time <= RAID_WARNING:
			post.is_raided = true
			_tell_raid.rpc(post.index, roundi(RAID_WARNING))
		elif _raid_time <= 0.0:
			_send_raid(post)
		return
	_raid_left -= step
	if post.raiders.is_empty():
		if post.holder == Team.BLUE:
			_tell_raid.rpc(post.index, -1)
		_end_raid()
		return
	if _raid_left <= 0.0 or post.holder != Team.BLUE:
		# Не дошли или аванпост уже не наш: бросают штурм и идут на базу.
		_release(post.raiders, _raid_squad)
		_end_raid()
		return
	# Пока наше поле держит, внутрь оно не пускает: отряд встаёт у края и разряжает его.
	var ring: float = Outpost.SHIELD_WIDTH + 2.5 if post.has_live_shield() else 4.2
	if not is_equal_approx(ring, _raid_ring):
		_raid_ring = ring
		for i in post.raiders.size():
			post.raiders[i].take_post(_get_ring_place(post, i, ring))


func _send_raid(post: Outpost) -> void:
	var map: RID = get_world_3d().navigation_map
	var flat: Vector3 = _raid_from * Vector3(1, 0, 1)
	var start: Vector3 = NavigationServer3D.map_get_closest_point(map, flat + flat.direction_to(post.global_position * Vector3(1, 0, 1)) * 12.0)
	_raid_squad = Squad.new()
	_raid_squad.objective = post.global_position
	# Отряд сверх волны: иначе волна не кончилась бы, пока он стоит у аванпоста.
	for i in clampi(2 + wave / 3 + post.level, 3, RAID_MAX):
		var robot: Robot = send_extra(SQUAD[i], start + Vector3(1.3 * (i % 3 - 1), 0.0, 1.3 * (i / 3 - 0.5)))
		robot.health.maximum = roundi(robot.health.maximum * (1.0 + RAID_TOUGH * post.level))
		robot.health.restore()
		post.raiders.append(robot)
		if robot is Trooper:
			_raid_squad.add(robot)
	_raid_ring = -1.0
	_raid_left = RAID_LIMIT
	_tell_raid.rpc(post.index, 0)


func _end_raid() -> void:
	if _raid_post >= 0 and _raid_post < field_posts.size():
		field_posts[_raid_post].is_raided = false
	_raid_post = -1
	_raid_time = 0.0
	_raid_squad = null
	_post_time = 0.0


## Новый бой: охраны и штурма нет, враги уже удаляются вместе со всеми.
func _reset_posts() -> void:
	_end_raid()
	_post_squads.clear()
	_guard_wait.fill(0.0)
	_guard_far.fill(0.0)
	for post: Outpost in field_posts:
		post.reset()
	_post_time = 0.0


@rpc("authority", "call_remote", "unreliable_ordered")
func _show_posts(states: PackedInt32Array) -> void:
	for i in mini(states.size(), field_posts.size()):
		field_posts[i].unpack(states[i])


@rpc("authority", "call_local", "reliable")
func _tell_post(index: int, holder: int, before: int, reward: int) -> void:
	if Network.mode == Network.Mode.SERVER or index < 0 or index >= field_posts.size():
		return
	var post: Outpost = field_posts[index]
	if holder == Team.BLUE and before == Team.RED:
		get_tree().call_group("hud", "show_news", tr("Аванпост %s отбит у врага: +%d кредитов") % [post.letter, reward], Color(0.45, 0.9, 1.0))
	elif holder == Team.BLUE:
		get_tree().call_group("hud", "show_news", tr("Аванпост %s наш: +%d кредитов в секунду") % [post.letter, floori(post.get_income())], Color(0.45, 0.9, 1.0))
	elif before == Team.BLUE:
		get_tree().call_group("hud", "show_news", tr("Аванпост %s потерян!") % post.letter, Color(1.0, 0.4, 0.3))


## Штурм аванпоста. seconds больше нуля — объявление заранее, ноль — отряд вышел, минус один — отбит.
@rpc("authority", "call_local", "reliable")
func _tell_raid(index: int, seconds: int) -> void:
	if Network.mode == Network.Mode.SERVER or index < 0 or index >= field_posts.size():
		return
	var post: Outpost = field_posts[index]
	if seconds < 0:
		get_tree().call_group("hud", "show_news", tr("Штурм аванпоста %s отбит") % post.letter, Color(0.45, 0.9, 1.0))
		return
	if seconds == 0:
		get_tree().call_group("player_ui", "show_big", tr("АВАНПОСТ %s ШТУРМУЮТ") % post.letter)
		return
	get_tree().call_group("player_ui", "show_big", tr("АВАНПОСТ %s: ШТУРМ ЧЕРЕЗ %d с") % [post.letter, seconds])
	get_tree().call_group("hud", "show_news", tr("Враг идёт отбивать аванпост %s") % post.letter, Color(1.0, 0.4, 0.3))
	var horn := AudioStreamPlayer.new()
	horn.stream = load("res://assets/audio/alarm.wav")
	horn.bus = &"SFX"
	horn.volume_db = -6.0
	add_child(horn)
	horn.play()
	horn.finished.connect(horn.queue_free)


## Начало волны: какие аванпосты враг укрепил и сколько врагов из них вышло.
@rpc("authority", "call_local", "reliable")
func _tell_stir(letters: String, help: int) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	if not letters.is_empty():
		get_tree().call_group("hud", "show_news", tr("Враг укрепил аванпост %s") % letters.left(24), Color(1.0, 0.4, 0.3))
	elif help > 0:
		get_tree().call_group("hud", "show_news", tr("Аванпосты врага прислали подкрепление: %d") % help, Color(1.0, 0.4, 0.3))


func request_post(index: int) -> void:
	_ask_post.rpc_id(1, index)


@rpc("any_peer", "call_local", "reliable")
func _ask_post(index: int) -> void:
	var peer: int = _get_asker()
	if peer == 0 or index < 0 or index >= field_posts.size() or outcome != Outcome.NONE:
		return
	var post: Outpost = field_posts[index]
	var price: int = post.get_price()
	if post.holder == _get_team_of(peer) and price >= 0 and pay(price, post.holder):
		post.level += 1
		post.unpack(post.pack())
		_post_time = 0.0


func take_supply(reward: int) -> void:
	credits += reward
	earned += reward


## Босс погиб: его обломки можно собрать за кредиты. Зовёт тот, кто ведёт бой.
func leave_salvage(point: Vector3, bounty: int) -> void:
	if not Network.is_host() or Network.is_bases or outcome != Outcome.NONE:
		return
	_salvages_sent += 1
	_drop_salvage.rpc(_salvages_sent, point, roundi(bounty * SALVAGE_SHARE / 10.0) * 10)


@rpc("authority", "call_local", "reliable")
func _drop_salvage(id: int, point: Vector3, reward: int) -> void:
	Salvage.create(self, id, point, reward)
	var timer: SceneTreeTimer = get_tree().create_timer(BossHusk.LIFE, false)
	timer.timeout.connect(func() -> void:
		var salvage: Node = get_node_or_null("Salvage%d" % id)
		if salvage:
			salvage.queue_free())


func request_salvage(id: int) -> void:
	_ask_salvage.rpc_id(1, id)


@rpc("any_peer", "call_local", "reliable")
func _ask_salvage(id: int) -> void:
	var peer: int = _get_asker()
	var salvage := get_node_or_null("Salvage%d" % id) as Salvage
	if peer == 0 or salvage == null or salvage.is_queued_for_deletion():
		return
	var hero: Player = _find_hero(peer)
	if hero.health.is_alive() and salvage.is_near(hero.global_position):
		take_supply(salvage.reward)
		_take_salvage.rpc(id, salvage.reward)


@rpc("authority", "call_local", "reliable")
func _take_salvage(id: int, reward: int) -> void:
	var salvage := get_node_or_null("Salvage%d" % id) as Salvage
	if salvage:
		salvage.take()
	get_tree().call_group("hud", "show_news", tr("Обломки собраны: +%d кредитов") % reward, Salvage.COLOR)


## Волна началась, и в одном из зданий появляется задание.
func _send_mission(number: int) -> void:
	await get_tree().create_timer(MISSION_DELAY, false).timeout
	if not is_inside_tree() or outcome != Outcome.NONE or wave != number or get_mission():
		return
	if _sites.is_empty():
		# На «Плотине» зданий нет: там остаются задания под открытым небом.
		_sites.assign(Mission.SITES.keys().filter(func(each: String) -> bool: return has_node("../Field/" + Mission.SITES[each].place) if Mission.SITES[each].has("place") else Mission.FIELD_RANGES.has(Mission.SITES[each].kind) or has_node("../Buildings/" + each)))
		if _sites.is_empty():
			return
		_sites.shuffle()
	var site: String = _sites.pop_back()
	var kind: Mission.Kind = Mission.SITES[site].kind
	if Mission.SITES[site].has("place"):
		var spot: Vector3 = _find_landmark_place(get_node("../Field/" + Mission.SITES[site].place))
		if spot.is_finite():
			_missions_sent += 1
			# Ориентиры далеко от базы: награда выше.
			_start_mission.rpc(_missions_sent, site, spot, roundi((MISSION_REWARD + 90 * number) * 1.5))
		return
	if Mission.FIELD_RANGES.has(kind):
		var place: Vector3 = find_field_place(Mission.FIELD_RANGES[kind])
		if place.is_finite():
			_missions_sent += 1
			_start_mission.rpc(_missions_sent, site, place, MISSION_REWARD + 90 * number)
		return
	var house: Building = get_node_or_null("../Buildings/" + site)
	if house == null:
		return
	var point: Vector3 = house.global_position
	# Пульт и груз ставим там, куда можно дойти, и не вплотную к тайнику.
	if Mission.SITES[site].kind != Mission.Kind.CLEAR:
		for i in 10:
			point = Mission.find_floor(house)
			if point.is_finite() and point.distance_to(house.get_node("Cache").global_position) > 3.5:
				break
		if not point.is_finite():
			return
	_missions_sent += 1
	# До больших зданий внешнего кольца далеко: награда выше, как у ориентиров.
	_start_mission.rpc(_missions_sent, site, point, roundi((MISSION_REWARD + 90 * number) * (1.5 if Mission.SITES[site].has("far") else 1.0)))


## Свободное место под открытым небом: от базы не ближе range.x и не дальше range.y.
## Место у большого ориентира карты, со стороны базы, куда можно дойти.
func _find_landmark_place(mark: Node3D) -> Vector3:
	var map: RID = get_world_3d().navigation_map
	var home: Vector3 = core.global_position
	var flat: Vector3 = mark.global_position * Vector3(1, 0, 1) + Vector3.UP * home.y
	var back: Vector3 = (home - flat).normalized()
	for i in 24:
		var want: Vector3 = flat + back.rotated(Vector3.UP, randf_range(-1.2, 1.2)) * randf_range(10.0, 34.0)
		var point: Vector3 = NavigationServer3D.map_get_closest_point(map, want)
		if absf(point.y - home.y) > 0.6 or point.distance_to(want) > 3.0:
			continue
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, point, home, true)
		# Дорога должна доходить до базы, а не обрываться на крыше или помосте.
		if path.size() > 1 and path[-1].distance_to(home) < 8.0:
			return point
	return Vector3.INF


func find_field_place(reach: Vector2) -> Vector3:
	var map: RID = get_world_3d().navigation_map
	var houses: Array = get_node("../Buildings").get_children() if has_node("../Buildings") else []
	for i in 30:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(reach.x, reach.y)
		var point: Vector3 = NavigationServer3D.map_get_closest_point(map, core.global_position + way)
		if absf(point.y - core.global_position.y) > 1.5 or point.distance_to(core.global_position + way) > 3.0:
			continue
		if houses.any(func(house: Node) -> bool: return house is Building and house.has_inside(point, 2.0)):
			continue
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, point, core.global_position, true)
		if path.size() > 1:
			return point
	return Vector3.INF


## Кто командует засадой в задании «Убей командира».
func pick_leader() -> String:
	return "reaper" if wave >= 6 else "ravager" if wave >= 4 else "charger"


## Задание, которое сейчас идёт, или null.
func get_mission() -> Mission:
	for mission: Mission in get_tree().get_nodes_in_group("missions"):
		if mission.is_active() and not mission.is_queued_for_deletion():
			return mission
	return null


@rpc("authority", "call_local", "reliable")
func _start_mission(id: int, site: String, point: Vector3, reward: int) -> void:
	Mission.launch(self, id, site, point, reward)


## Кто сидит в засаде. Чем дальше бой, тем больше и опаснее.
func pick_ambush(squad: int) -> Array[String]:
	var pool: Array[String] = ["spider", "spider", "robot"]
	if wave >= 3:
		pool.append_array(["robot", "bomber", "trooper", "trooper"])
	if wave >= 4:
		pool.append_array(["phantom", "phantom", "trooper", "grenadier", "shielder"])
	var kinds: Array[String] = []
	for i in mini(_scale_count("spider", mini(1 + squad + wave / 3, 6)), 10):
		kinds.append(pool.pick_random())
	return kinds


## Враг из засады: охотится на героев.
func send_ambusher(kind: String, point: Vector3) -> Robot:
	var robot: Robot = send_extra(kind, point)
	robot.goal = null
	return robot


## Враг сверх волны: чтобы она закончилась, добивать его не обязательно.
## Охрана босса: выходит рядом с ним, в счёт волны не идёт.
func _send_escort(kinds: Array[String], point: Vector3) -> void:
	if Network.is_bases:
		return
	var map: RID = get_world_3d().navigation_map
	for i in kinds.size():
		if not SCENES.has(kinds[i]) or get_tree().get_nodes_in_group("enemies").size() >= _live_limit:
			continue
		var angle: float = TAU * i / kinds.size()
		var place: Vector3 = NavigationServer3D.map_get_closest_point(map, point + Vector3(cos(angle), 0, sin(angle)) * 6.0)
		var guard: Robot = send_extra(kinds[i], place)
		guard.goal = core


func send_extra(kind: String, point: Vector3) -> Robot:
	var robot: Robot = _send_robot(kind, point)
	robot.health.died.disconnect(_on_robot_died)
	robot.health.died.connect(func() -> void: score += points_per_robot)
	return robot


## Задание выполнено: награда и помощь, которую даёт здание. Только на сервере.
func take_mission(bonus: String, reward: int) -> void:
	take_supply(reward * (2 if bonus == "credits" else 1))
	match bonus:
		"power":
			power_time = HELP_TIME
		"ammo":
			ammo_time = HELP_TIME
		"skill":
			# Очки прокачки считаются от заработанного.
			earned += HeroSkills.POINT_PRICE
		"repair":
			for structure: Structure in get_cores() + get_tree().get_nodes_in_group("turrets"):
				if structure.health.is_alive():
					structure.health.current = mini(structure.health.current + ceili(structure.health.maximum * 0.3), structure.health.maximum)
		"strikes":
			var tween: Tween = create_tween()
			for i in 4:
				tween.tween_callback(_strike_crowd)
				tween.tween_interval(1.2)


## Бьёт с орбиты туда, где врагов больше всего.
func _strike_crowd() -> void:
	var mobs: Array[Node] = get_tree().get_nodes_in_group("enemies").filter(func(robot: Robot) -> bool: return robot.health.is_alive())
	var best: Robot = null
	var most: int = 0
	for robot: Robot in mobs:
		var count: int = mobs.filter(func(other: Robot) -> bool: return other.global_position.distance_to(robot.global_position) < 6.0).size()
		if count > most:
			most = count
			best = robot
	if best and outcome == Outcome.NONE:
		_launch_strike.rpc(best.global_position * Vector3(1, 0, 1), Team.BLUE, true)


## Навыки, которые помогают всей команде: берём лучший у товарищей.
func _get_team_bonus(id: String, team: int) -> float:
	var best: float = 0.0
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.team == team:
			best = maxf(best, HeroSkills.get_bonus(hero.skills, id))
	return best


func _show_bounty(robot: Robot) -> void:
	var label := Label3D.new()
	label.text = "+%d" % _get_reward(robot)
	label.modulate = Color(1.0, 0.85, 0.3)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 40
	label.outline_size = 12
	label.no_depth_test = true
	add_child(label)
	label.global_position = robot.get_aim_point() + Vector3.UP
	label.reset_physics_interpolation()
	var tween: Tween = label.create_tween()
	tween.tween_property(label, "position:y", label.position.y + 1.8, 0.9)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.4).set_delay(0.5)
	tween.tween_callback(label.queue_free)


func _on_robot_died() -> void:
	# Волна уже закончена: лишняя смерть не должна запускать следующую ещё раз.
	if _robots_left <= 0:
		return
	if _robots_left == 1:
		if core and _is_measured:
			_wave_lost = float(_core_hurt) / maxf(core.health.maximum, 1.0)
		credits += credits_per_wave
		earned += credits_per_wave
		while is_endless and waves.size() <= wave:
			_add_endless_wave()
	super()
	if _raids and outcome == Outcome.NONE:
		_raids.on_wave_thinned(_robots_left)


## Сколько секунд этот герой ждёт возвращения.
func get_respawn_time(hero: Player) -> float:
	return maxf(hero_respawn_delay - HeroSkills.get_bonus(hero.skills, "revive"), 1.0)


func _return_hero(hero: Player) -> void:
	_wave_deaths += 1
	await get_tree().create_timer(get_respawn_time(hero), false).timeout
	if is_instance_valid(hero):
		_revive(hero)


func _revive(hero: Player) -> void:
	if outcome != Outcome.NONE or hero.health.is_alive():
		return
	hero.health.restore()
	if hero.is_local:
		hero.respawn()
	else:
		hero.respawn.rpc_id(hero.peer_id)


## Новый сетевой бой: всё с начала, башни и покупки тоже.
func stop_match() -> void:
	_waiting.clear()
	_clear_towers.rpc()
	_purchases.clear()
	_portal_order.clear()
	is_endless = false
	waves = _first_waves.duplicate()
	threat = 1.0
	_count_waves()
	var heroes: Array[Node] = get_tree().get_nodes_in_group("player")
	credits = start_credits + credits_per_teammate * maxi(heroes.size() - 1, 0)
	for hero: Player in heroes:
		hero.health.maximum = Player.BASE_HEALTH
		hero.has_regen = false
		hero.skills.clear()
		hero.abilities.reset()
	kills = 0
	earned = 0
	threat = 1.0
	_kill_income = 0
	_form = 0.0
	_clean = 0
	_room = 0.0
	_is_measured = false
	_core_hurt = 0
	_wave_deaths = 0
	fight_time = 0.0
	next_wave_time = 0.0
	twist = WaveTwist.Kind.NONE
	power_time = 0.0
	ammo_time = 0.0
	_sites.clear()
	# Башни и враги уходят в конце кадра: чиним после них.
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "map_ruin", "reset")
	if _raids:
		_raids.reset()
	if _disasters and Network.is_host():
		_disasters.reset()
	if lab and Network.is_host():
		lab.reset()
	_reset_posts()
	get_tree().call_group("rovers", "reset")
	get_tree().call_group("supplies", "queue_free")
	get_tree().call_group("salvages", "queue_free")
	get_tree().call_group("missions", "queue_free")
	get_tree().call_group("boss_husks", "queue_free")
	for home: Structure in get_cores():
		home.guard.reset()
		home.town.reset()
		home.health.restore()
	super()


# --- Сохранение боя ---

## Всё, что нужно, чтобы продолжить бой с этого места.
func describe_battle() -> Dictionary:
	var hero: Player = Player.find_local(get_tree())
	var rest: Array = _rest if is_preparing() else _find_rest()
	# Волну, которую не добили, играем ещё раз, но только с оставшимися.
	var passed: int = wave if is_preparing() else wave - 1
	return {
		"kind": Network.get_kind(), "difficulty": Difficulty.level, "wave": passed, "rest": rest, "is_endless": is_endless,
		"score": score, "credits": credits, "kills": kills, "hero_kills": hero_kills, "earned": earned, "fight_time": fight_time, "threat": threat, "kill_income": _kill_income, "form": _form, "clean": _clean, "room": _room, "lost": _wave_lost, "deaths": _wave_deaths, "hurt": _core_hurt, "lab": lab.describe() if lab else [-1, 0],
		"twist": twist, "portals": open_portals, "portal_order": _portal_order, "sites": _sites, "met": _met,
		"strike_time": strike_times[0], "power_time": power_time, "ammo_time": ammo_time,
		"core": [core.health.current, core.health.maximum], "guard": core.guard.describe(), "town": core.town.describe(),
		"towers": _describe_towers(), "purchases": _purchases.get(hero.peer_id, {}),
		"rovers": get_tree().get_nodes_in_group("rovers").filter(func(rover: Node) -> bool: return rover.is_owned).map(func(rover: Node) -> String: return rover.name),
		"skills": hero.skills, "health": hero.health.maximum, "has_regen": hero.has_regen, "ability": hero.abilities.selected,
	}


func get_towers() -> Dictionary[int, TowerPad]:
	return _towers


## Живые враги волны и те, кто ещё не вышел. Засады и налёты не считаем.
func _find_rest() -> Array:
	var rest: Array = _queue.duplicate()
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if robot.health.is_alive() and robot.health.died.is_connected(_on_robot_died):
			rest.append([robot.scene_file_path.get_file().get_basename(), float(robot.health.current) / robot.health.maximum])
	# Боссы, как всегда, первыми.
	return rest.filter(func(row: Array) -> bool: return row[0] in BOSSES) + rest.filter(func(row: Array) -> bool: return row[0] not in BOSSES)


## Продолжает сохранённый бой. Перед волной есть время осмотреться.
func resume_battle(state: Dictionary) -> void:
	_timer.kill()
	_waiting.clear()
	is_endless = state.is_endless
	_count_waves()
	while waves.size() <= state.wave:
		_add_endless_wave()
	twist = state.twist
	_portal_order = state.portal_order
	open_portals = state.portals
	_rest = state.rest.filter(func(row: Array) -> bool: return SCENES.has(row[0]))
	_sites.assign(state.sites)
	_met = state.met
	core.guard.restore(state.guard)
	# За мостиком пока никого нет.
	core.town.restore([state.town[0], state.town[1], 0])
	core.health.current = clampi(state.core[0], 1, core.health.maximum)
	for row: Array in state.towers:
		row[6] = 0
		_last_tower_id = maxi(_last_tower_id, row[0])
		if Turret.COSTS.has(row[1]):
			_add_tower.callv(row)
	for rover: Node in get_tree().get_nodes_in_group("rovers"):
		rover.is_owned = rover.is_owned or str(rover.name) in state.rovers
		rover._stock()
	var hero: Player = Player.find_local(get_tree())
	_purchases[hero.peer_id] = state.purchases
	for id: String in state.skills:
		if HeroSkills.SKILLS.has(id):
			hero.skills[id] = state.skills[id]
	hero.apply_skills()
	hero.abilities.selected = state.ability
	hero.has_regen = state.has_regen
	hero.health.maximum = state.health
	hero.health.restore()
	strike_times[0] = state.strike_time
	power_time = state.power_time
	ammo_time = state.ammo_time
	kills = state.kills
	hero_kills = state.hero_kills
	earned = state.earned
	threat = state.get("threat", 1.0)
	_kill_income = state.get("kill_income", earned)
	_form = state.get("form", 0.0)
	_clean = state.get("clean", 0)
	_room = state.get("room", 0.0)
	if lab:
		lab.restore(state.get("lab", [-1, 0]))
	_is_measured = state.has("lost")
	_wave_lost = state.get("lost", 0.0)
	_wave_deaths = state.get("deaths", 0)
	_core_seen = core.health.current
	_core_hurt = state.get("hurt", 0)
	fight_time = state.fight_time
	score = state.score
	credits = state.credits
	# Сначала опыт: иначе за прошлую волну заплатили бы ещё раз.
	get_tree().call_group("progress", "skip_to", state.wave)
	_wait_for_wave(first_delay)
	# Молча: эта волна уже была, объявлять её не нужно.
	set_block_signals(true)
	wave = state.wave
	set_block_signals(false)
	get_tree().call_group("hud", "show_resumed", wave + 1)


# --- Просьбы игроков ---

func request_start() -> void:
	_ask_start.rpc_id(1)


func request_endless() -> void:
	_ask_endless.rpc_id(1)


func request_tower(kind: Turret.Kind, point: Vector3) -> void:
	_wished_towers.append(point)
	_ask_tower.rpc_id(1, kind, point)


## path — какой из двух путей выбран на третьем уровне, см. TurretPaths.
func request_upgrade(id: int, path: int = -1) -> void:
	_ask_upgrade.rpc_id(1, id, path)


func request_reach(id: int) -> void:
	_ask_reach.rpc_id(1, id)


func request_sell(id: int) -> void:
	_ask_sell.rpc_id(1, id)


## Сесть за башню или, если id = 0, выйти из неё.
func request_drive(id: int) -> void:
	_ask_drive.rpc_id(1, id)


func request_strike(point: Vector3) -> void:
	_ask_strike.rpc_id(1, point)


func request_buy(item: String) -> void:
	_ask_buy.rpc_id(1, item)


## Уровень базы («level») или исследование, см. CoreTown.
func request_base(item: String) -> void:
	_ask_base.rpc_id(1, item)


func request_skill(id: String) -> void:
	_ask_skill.rpc_id(1, id)


## Потратить все очки сразу.
## Поднять до максимума эти навыки: один или целую вкладку.
func request_skills_max(ids: Array) -> void:
	_ask_skills_max.rpc_id(1, ids)


func request_all_skills() -> void:
	_ask_all_skills.rpc_id(1)


## Сколько очков прокачки у героя ещё не потрачено.
func get_free_points(hero: Player) -> int:
	return HeroSkills.get_total_points(earned) - HeroSkills.get_spent(hero.skills)


# --- Решает сервер (или сама игра, если игрок один) ---

## Кто просит. Ноль — тот, кто не участвует в бою: его не слушаем.
func _get_asker() -> int:
	if not Network.is_host():
		return 0
	var id: int = multiplayer.get_remote_sender_id() if Network.is_online() else 1
	return id if _find_hero(id) else 0


## За кого играет тот, кто просит.
func _get_team_of(peer: int) -> int:
	return _find_hero(peer).team


## Есть ли такая башня и своя ли она для этого игрока.
func _is_own_tower(id: int, peer: int) -> bool:
	return _towers.has(id) and _towers[id].turret.team == _get_team_of(peer)


func _find_hero(peer: int) -> Player:
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.peer_id == peer:
			return hero
	return null


@rpc("any_peer", "call_local", "reliable")
func _ask_start() -> void:
	if _get_asker() and is_preparing():
		_timer.kill()
		_start_next_wave()


@rpc("any_peer", "call_local", "reliable")
func _ask_endless() -> void:
	if _get_asker():
		continue_endless()


@rpc("any_peer", "call_local", "reliable")
func _ask_tower(kind: int, point: Vector3) -> void:
	var peer: int = _get_asker()
	if peer and Turret.COSTS.has(kind) and point.is_finite():
		_build_tower(kind, point, _get_team_of(peer))


## Строит, если место хорошее и хватает кредитов.
func _build_tower(kind: int, point: Vector3, team: int) -> bool:
	if not is_tower_open(kind, team):
		return false
	if outcome != Outcome.NONE or get_place_problem(point, team) or not pay(Turret.COSTS[kind], team):
		return false
	_last_tower_id += 1
	_add_tower.rpc(_last_tower_id, kind, point, 1, Turret.COSTS[kind], -1, 0, team, -1)
	return true


## Новые башни открывает уровень базы.
func is_tower_open(kind: int, team: int) -> bool:
	return get_core(team).town.level >= Turret.BASE_LEVELS.get(kind, 1)


@rpc("any_peer", "call_local", "reliable")
func _ask_upgrade(id: int, path: int) -> void:
	var peer: int = _get_asker()
	if peer and _is_own_tower(id, peer):
		_improve_tower(id, path)


func _improve_tower(id: int, path: int = -1) -> void:
	var turret: Turret = _towers[id].turret
	if not turret.needs_path():
		path = -1
	elif path not in [0, 1]:
		# Компьютеру всё равно, какой путь.
		path = randi() % 2
	if turret.can_upgrade() and pay(turret.get_upgrade_cost(), turret.team):
		_upgrade_tower.rpc(id, path)


@rpc("any_peer", "call_local", "reliable")
func _ask_sell(id: int) -> void:
	var peer: int = _get_asker()
	if peer and _is_own_tower(id, peer):
		refund(_towers[id].turret.get_refund(), _towers[id].turret.team)
		_remove_tower.rpc(id, false)


@rpc("any_peer", "call_local", "reliable")
func _ask_drive(id: int) -> void:
	var peer: int = _get_asker()
	if peer == 0:
		return
	for other: int in _towers:
		if _towers[other].turret.driver == peer:
			_set_driver.rpc(other, 0)
	if _is_own_tower(id, peer) and _towers[id].turret.driver == 0:
		_set_driver.rpc(id, peer)


@rpc("any_peer", "call_local", "reliable")
func _ask_strike(point: Vector3) -> void:
	var peer: int = _get_asker()
	if peer == 0 or not point.is_finite() or outcome != Outcome.NONE:
		return
	var team: int = _get_team_of(peer)
	if strike_times[team] <= 0.0 and pay(STRIKE_COST, team):
		_launch_strike.rpc(point, team)


@rpc("any_peer", "call_local", "reliable")
func _ask_buy(item: String) -> void:
	var peer: int = _get_asker()
	if peer == 0:
		return
	var owned: Dictionary = _purchases.get_or_add(peer, {})
	var count: int = owned.get(item, 0)
	var team: int = _get_team_of(peer)
	var home: Structure = get_core(team)
	# Защита базы общая на команду, остальное у каждого своё.
	var is_guard: bool = CoreGuard.PRICES.has(item)
	if is_guard:
		count = home.guard.levels[item]
	var price: int = HeroGear.get_price(item, count)
	var is_useless: bool = item == "core" and home.health.current >= home.health.maximum
	if item == "stand":
		is_useless = home.guard.stand_ready or not CoreGuard.has_stand() or will_refill_stand()
	# Бронепоезд есть только там, где есть эстакада и одна команда.
	if item.begins_with("train") and ArmoredTrain.find(get_tree()) == null:
		price = -1
	# Отряд есть только в обороне, а учить можно лишь того, кто уже куплен.
	if item.begins_with("ally_"):
		var squad: Allies = Allies.find(get_tree())
		if squad == null or (item == "ally_power" and squad.units.is_empty()):
			price = -1
	# Модули ставят на купленный поезд.
	if item.begins_with("train_") and home.guard.levels.train == 0:
		price = -1
	if price < 0 or is_useless or outcome != Outcome.NONE or not pay(price, team):
		_answer_buy.rpc_id(peer, item, -1)
		return
	if is_guard:
		home.guard.set_level.rpc(item, count + 1)
		_answer_buy.rpc_id(peer, item, count + 1)
		return
	owned[item] = count + 1
	var hero: Player = _find_hero(peer)
	match item:
		"core":
			home.health.current = mini(home.health.current + maxi(HeroGear.CORE_REPAIR, ceili(home.health.maximum * HeroGear.CORE_REPAIR_SHARE)), home.health.maximum)
		"stand":
			home.guard.refill_stand.rpc()
		"armor":
			hero.health.maximum += HeroGear.ARMOR_STEP
			if hero.health.is_alive():
				hero.health.restore()
		"regen":
			hero.has_regen = true
	_answer_buy.rpc_id(peer, item, count + 1)


@rpc("any_peer", "call_local", "reliable")
func _ask_base(item: String) -> void:
	var peer: int = _get_asker()
	if peer == 0 or not (item == "level" or CoreTown.RESEARCH.has(item)):
		return
	if not buy_base(item, _get_team_of(peer)):
		_answer_buy.rpc_id(peer, item, -1)


## Прокачка базы за кредиты команды.
func buy_base(item: String, team: int) -> bool:
	var town: CoreTown = get_core(team).town
	if outcome != Outcome.NONE or town.get_problem(item) or not pay(town.get_price(item), team):
		return false
	town.set_rank.rpc(item, (town.level if item == "level" else town.ranks[item]) + 1)
	return true


@rpc("any_peer", "call_local", "reliable")
func _ask_skill(id: String) -> void:
	var hero: Player = _find_hero(_get_asker())
	if hero == null or not HeroSkills.SKILLS.has(id) or get_free_points(hero) <= 0:
		return
	var rank: int = hero.skills.get(id, 0)
	if rank < HeroSkills.get_max(id):
		_give_skills(hero, {id: rank + 1})


@rpc("any_peer", "call_local", "reliable")
func _ask_all_skills() -> void:
	var hero: Player = _find_hero(_get_asker())
	if hero:
		_give_skills(hero, HeroSkills.spread_points(hero.skills, get_free_points(hero)))


@rpc("any_peer", "call_local", "reliable")
func _ask_skills_max(ids: Array) -> void:
	var hero: Player = _find_hero(_get_asker())
	if hero:
		_give_skills(hero, HeroSkills.fill_skills(hero.skills, ids, get_free_points(hero)))


func _give_skills(hero: Player, ranks: Dictionary[String, int]) -> void:
	if ranks.is_empty():
		return
	var health: int = roundi((ranks.get("health", hero.skills.get("health", 0)) - hero.skills.get("health", 0)) * HeroSkills.SKILLS.health[2])
	_answer_skills.rpc_id(hero.peer_id, ranks)
	hero.skills.merge(ranks, true)
	hero.health.maximum += health
	if hero.health.is_alive():
		hero.health.current += health


## Почему здесь нельзя строить. Пустая строка — можно.
func get_place_problem(point: Vector3, team: int = Team.BLUE) -> String:
	if _towers.size() >= MAX_TOWERS:
		return "Больше башен не поставить"
	if get_core(team).town.find_mount(point).is_finite():
		for id: int in _towers:
			if _towers[id].global_position.distance_to(point) < 1.0:
				return "Место занято"
		return ""
	for post: Outpost in field_posts:
		if post.global_position.distance_to(point) < Outpost.RANGE:
			return "Место занято"
	if not area.has_point(Vector2(point.x, point.z)) or point.y > 9.0 or not Canyon.is_open(point, 0.5):
		return "За краем карты"
	for portal: Marker3D in get_portals():
		if portal.global_position.distance_to(point) < PORTAL_GAP:
			return "Слишком близко к порталу"
	for home: Structure in get_cores():
		if home.global_position.distance_to(point) < CORE_GAP * home.town.get_scale_factor():
			return "Здесь вырастет база"
	for gadget: Node3D in get_tree().get_nodes_in_group("gadgets"):
		if gadget.global_position.distance_to(point) < TOWER_RADIUS + 1.2:
			return "Место занято"
	# Внутри здания башня перекрыла бы проход.
	if Building.covers(get_tree(), point, 1.2):
		return "В здании башню не поставить"
	# Под основанием должно быть ровно: проверяем середину и четыре края.
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for side: Vector3 in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var top: Vector3 = point + side * TOWER_RADIUS * 0.85 + Vector3.UP * 0.3
		var ground: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 0.5, 1))
		if ground.is_empty() or ground.normal.y < 0.97:
			return "Здесь неровно"
	var shape := CylinderShape3D.new()
	shape.radius = TOWER_RADIUS
	shape.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = point + Vector3.UP * 1.05
	query.collision_mask = BLOCKING_LAYERS
	# Свой танк подвинется.
	var movers: Array[RID] = []
	for unit: CollisionObject3D in get_tree().get_nodes_in_group("allies"):
		movers.append(unit.get_rid())
	query.exclude = movers
	return "Место занято" if space.intersect_shape(query, 1) else ""


# --- Происходит у всех ---

@rpc("authority", "call_local", "reliable")
func _add_tower(id: int, kind: int, point: Vector3, level: int, spent: int, health: int, driver: int, team: int, path: int, reach: int = 0) -> void:
	var pad: TowerPad = PAD.instantiate()
	pad.id = id
	pad.name = "Tower%d" % id
	pad.position = towers.to_local(point)
	towers.add_child(pad)
	_towers[id] = pad
	var wish: int = _wished_towers.find_custom(func(place: Vector3) -> bool: return place.distance_to(point) < 0.1)
	if wish >= 0:
		_wished_towers.clear()
		own_tower_built.emit()
	var home: CoreTown = get_core(team).town
	if home.find_mount(point).is_finite():
		pad.scale = Vector3.ONE * home.get_scale_factor()
	var turret: Turret = pad.build(kind, team)
	turret.is_mounted = home.find_mount(point).is_finite()
	turret.driver = driver
	for i in level - 1:
		turret.upgrade(path if turret.needs_path() else -1)
	turret.reach_rank = reach
	turret.spent = spent
	if health > 0:
		turret.health.current = health
	if Network.is_host():
		turret.health.changed.connect(_send_health.bind(id))
		turret.health.died.connect(func() -> void: _remove_tower.rpc(id, true))
		_rebuild_paths()


@rpc("any_peer", "call_local", "reliable")
func _ask_reach(id: int) -> void:
	var peer: int = _get_asker()
	if peer == 0 or not _is_own_tower(id, peer):
		return
	var turret: Turret = _towers[id].turret
	var price: int = turret.get_reach_price()
	if price >= 0 and pay(price, turret.team):
		_set_reach.rpc(id, turret.reach_rank + 1)


@rpc("authority", "call_local", "reliable")
func _set_reach(id: int, rank: int) -> void:
	if _towers.has(id):
		while _towers[id].turret.reach_rank < rank:
			_towers[id].turret.add_reach()


@rpc("authority", "call_local", "reliable")
func _upgrade_tower(id: int, path: int) -> void:
	if _towers.has(id):
		_towers[id].turret.upgrade(path)


@rpc("authority", "call_local", "reliable")
func _remove_tower(id: int, is_destroyed: bool) -> void:
	if not _towers.has(id):
		return
	_towers[id].remove(is_destroyed)
	_towers.erase(id)
	_rebuild_paths()


@rpc("authority", "call_local", "reliable")
func _clear_towers() -> void:
	# Задания прошлого боя убираем у всех: иначе у игрока оставался груз, который нельзя взять.
	get_tree().call_group("missions", "queue_free")
	for id: int in _towers.keys():
		_remove_tower(id, false)


@rpc("authority", "call_local", "reliable")
func _set_driver(id: int, peer: int) -> void:
	if _towers.has(id):
		_towers[id].turret.driver = peer


@rpc("authority", "call_local", "reliable")
func _launch_strike(point: Vector3, team: int, is_free: bool = false) -> void:
	if not is_free:
		strike_times[team] = STRIKE_COOLDOWN
	var strike: OrbitalStrike = STRIKE.instantiate()
	strike.position = point
	strike.team = team
	get_parent().add_child(strike)


## Ответ на покупку приходит только тому, кто покупал.
@rpc("authority", "call_local", "reliable")
func _answer_buy(item: String, count: int) -> void:
	if count < 0:
		buy_refused.emit()
	else:
		bought.emit(item, count)


@rpc("authority", "call_local", "reliable")
func _answer_skills(ranks: Dictionary) -> void:
	var hero: Player = Player.find_local(get_tree())
	for id: String in ranks:
		for i in ranks[id] - hero.skills.get(id, 0):
			skill_learned.emit(id)
		hero.skills[id] = ranks[id]
	hero.apply_skills()


## Новичку рассказываем, что уже построено.
@rpc("authority", "call_remote", "reliable")
func _receive_state(cores: Array, list: Array, extra: Dictionary) -> void:
	Difficulty.level = clampi(extra.difficulty, 0, Difficulty.LEVELS.size() - 1)
	_count_waves()
	for home: Structure in get_cores():
		home.guard.restore(extra.guards[home.team])
		home.town.restore(extra.towns[home.team])
	for team in cores.size():
		get_core(team).health.current = cores[team]
	for tower: Array in list:
		_add_tower.callv(tower)
	MapRuin.restore(get_tree(), extra.ruin)
	if lab:
		lab.restore(extra.get("lab", [-1, 0]))
	# Вошли посреди задания: ставим его сразу, остальное пришлёт сервер.
	if extra.mission:
		_start_mission.callv(extra.mission)


func _describe_cores() -> Array:
	return [core.health.current]


## Сложность и защита баз.
func _describe_extra() -> Dictionary:
	var guards: Dictionary = {}
	var towns: Dictionary = {}
	for home: Structure in get_cores():
		guards[home.team] = home.guard.describe()
		towns[home.team] = home.town.describe()
	var mission: Mission = get_mission()
	return {"difficulty": Difficulty.level, "guards": guards, "towns": towns, "ruin": MapRuin.describe(get_tree()), "mission": mission.describe() if mission else [], "lab": lab.describe() if lab else [-1, 0]}


func get_progress_text() -> String:
	return super() + "\nСложность: " + str(Difficulty.get_value("title"))


func _describe_towers() -> Array:
	var list: Array = []
	for id: int in _towers:
		var turret: Turret = _towers[id].turret
		list.append([id, turret.kind, _towers[id].global_position, turret.level, turret.spent, turret.health.current, turret.driver, turret.team, turret.path, turret.reach_rank])
	return list


## Номер 0 — база синих, −1 — база красных, остальные — башни.
func _send_health(current: int, _maximum: int, id: int) -> void:
	if Network.is_online():
		_set_health.rpc(id, current)


@rpc("authority", "call_remote", "reliable")
func _set_health(id: int, current: int) -> void:
	if id <= 0:
		get_core(-id).health.current = current
	elif _towers.has(id):
		_towers[id].turret.health.current = current


func _rebuild_paths() -> void:
	# Старая башня исчезает только в конце кадра.
	await get_tree().physics_frame
	await get_tree().physics_frame
	get_tree().call_group("navigation_area", "rebuild")
