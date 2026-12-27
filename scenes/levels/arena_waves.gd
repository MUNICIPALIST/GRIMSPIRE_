class_name ArenaWaves
extends WaveManager
## Арена: десять волн разных врагов без строительства и покупок.
## Каждая новая волна открывает герою ещё одно оружие, клавиши 1–0 его меняют.
## Числа и состав волн предложил агент.

## Кто идёт в каждой волне, как в обороне: «вид число».
const WAVES: Array[String] = [
	"robot 2",
	"robot 2, spider 3",
	"robot 3, drone 2",
	"spider 4, bomber 2, robot 1",
	"charger 1, robot 3, drone 2",
	"sniper 2, spider 5, robot 2",
	"phantom 2, robot 4, bomber 2",
	"ravager 2, drone 3, robot 3",
	"oracle 1, charger 2, robot 4, spider 3",
	"strider 1, sniper 2, robot 4, spider 4",
]
## В каком порядке открывается оружие: номера из HeroGear.WEAPONS.
const ARMS: Array[int] = [0, 4, 1, 2, 3, 5, 6, 7, 8, 9]
## С этой волны часть врагов элитные.
## С какой волны герой получает каждую ступень снаряжения.
const GEAR: Dictionary[String, Array] = {"armor": [3, 5, 7], "regen": [4], "speed": [6, 8], "jetpack": [9]}
const ELITE_WAVE: int = 5
## Числа для шейдеров укрытий, смысл описан в map_style.gdshaderinc.
const LOOK: Dictionary[String, Vector4] = {
	"cover": Vector4(0.3, 0.33, 0.42, 0.7), "stone": Vector4(0.5, 0.5, 0.55, 0), "ground": Vector4(0.1, 0.1, 0.12, 0),
	"paint": Vector4(0.17, 0.19, 0.26, 0.9), "glow": Vector4(1, 0.55, 0.12, 0), "extra": Vector4(0.7, 0, 0.7, 0),
}
const ELITE_CHANCE: float = 0.2
const COVER_TINT := Color(0.36, 0.39, 0.5)

## Сколько волн этот игрок уже видел: по нему выдаётся оружие.
var _seen_wave: int = 0


func _ready() -> void:
	robots_per_wave.resize(WAVES.size())
	# Сервер и игроки должны знать одни и те же сцены врагов.
	var spawner: MultiplayerSpawner = get_node_or_null("../RobotSpawner")
	for kind: String in _get_kinds():
		var path: String = DefenseWaves.SCENES[kind].resource_path
		if spawner and path not in spawner._spawnable_scenes:
			spawner.add_spawnable_scene(path)
	if Network.mode != Network.Mode.SERVER:
		_paint_props()
	super()


## Укрытия и бочки красятся общими числами вида карты. Здесь вида нет,
## поэтому задаём свой: тёмный металл и оранжевый свет космопорта.
func _paint_props() -> void:
	for half: String in ["a", "b"]:
		for id: String in LOOK:
			RenderingServer.global_shader_parameter_set("style_%s_%s" % [id, half], LOOK[id])
		RenderingServer.global_shader_parameter_set("style_soil_" + half, RID())
		RenderingServer.global_shader_parameter_set("style_relief_" + half, RID())
	for id: String in ["front", "wet", "rain"]:
		RenderingServer.global_shader_parameter_set("style_" + id, 0.0)
	# Светлые панели укрытий на ночной площадке слепят: делаем их тёмным металлом.
	var dark: Dictionary[Material, Material] = {}
	for mesh: MeshInstance3D in get_node("../Covers").find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var paint: StandardMaterial3D = mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if paint == null or paint.emission_enabled:
				continue
			if not dark.has(paint):
				var copy: StandardMaterial3D = paint.duplicate()
				copy.albedo_color = paint.albedo_color * COVER_TINT
				dark[paint] = copy
			mesh.set_surface_override_material(i, dark[paint])


func _get_kinds() -> Array[String]:
	var kinds: Array[String] = []
	for text: String in WAVES:
		for part: String in text.split(", "):
			if part.get_slice(" ", 0) not in kinds:
				kinds.append(part.get_slice(" ", 0))
	return kinds


func _start_next_wave() -> void:
	if outcome != Outcome.NONE:
		return
	var heroes: Array[Node] = get_tree().get_nodes_in_group("player")
	for hero: Player in heroes:
		# Броня по волнам прибавляет здоровье, как покупная в обороне.
		if not hero.has_meta(&"arena_health"):
			hero.set_meta(&"arena_health", hero.health.maximum)
		var armor: int = 0
		for from: int in GEAR.armor:
			armor += int(wave + 1 >= from)
		hero.health.maximum = int(hero.get_meta(&"arena_health")) + HeroGear.ARMOR_STEP * armor
		hero.health.restore()
	var kinds: Array[String] = []
	for part: String in WAVES[wave].split(", "):
		var kind: String = part.get_slice(" ", 0)
		var count: int = part.get_slice(" ", 1).to_int()
		# Великан один на всех, остальных больше с каждым товарищем.
		if count > 1:
			count += extra_robots_per_teammate * maxi(heroes.size() - 1, 0)
		for i in count:
			kinds.append(kind)
	_robots_left = kinds.size()
	var points: Array[Vector3] = _pick_spawn_points(kinds.size())
	for i in kinds.size():
		var robot: Robot = _spawn_robot(points[i] + Vector3.UP * (4.0 if kinds[i] == "drone" else 0.0), DefenseWaves.SCENES[kinds[i]])
		if wave + 1 >= ELITE_WAVE and robot.is_head_deadly and randf() < ELITE_CHANCE:
			robot.make_elite(randi_range(1, 3) as Robot.Elite)
	wave += 1


func get_progress_text() -> String:
	return "Волна %d из %d\nОчки: %d" % [wave, WAVES.size(), score]


func _process(_delta: float) -> void:
	if wave == _seen_wave or Network.mode == Network.Mode.SERVER:
		return
	var is_new: bool = wave > _seen_wave
	_seen_wave = wave
	var hero: Player = Player.find_local(get_tree())
	if hero == null:
		return
	var weapon: WeaponData = HeroGear.WEAPONS[ARMS[clampi(wave - 1, 0, ARMS.size() - 1)]]
	hero.set_weapon(weapon)
	# Вместе с оружием растёт и снаряжение: иначе поздние волны не пережить.
	var levels: Dictionary[String, int] = hero.get_gear_levels()
	for item: String in GEAR:
		levels[item] = 0
		for from: int in GEAR[item]:
			levels[item] += int(wave >= from)
	hero.set_gear_levels(levels)
	if is_new and wave > 1:
		get_tree().call_group("player_ui", "show_big", tr("Новое оружие: %s") % tr(weapon.title))


## Клавиши 1–0 берут открытое оружие.
func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var number: int = event.physical_keycode - KEY_1 if event.physical_keycode != KEY_0 else 9
	if number < 0 or number > 9 or number >= maxi(wave, 1):
		return
	var hero: Player = Player.find_local(get_tree())
	if hero and hero.health.is_alive():
		hero.set_weapon(HeroGear.WEAPONS[ARMS[number]])
