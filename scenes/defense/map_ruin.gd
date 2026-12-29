class_name MapRuin
extends Node3D
## Разрушение карты. Стены зданий ломаются по кускам (BuildingRuin), а скалы,
## контейнеры, баррикады, вышки и машины — целиком. Что сломалось, решает сервер.
## Перед каждой волной часть обломков восстанавливается: полностью — за 3–4 волны.

const RUBBLE: PackedScene = preload("res://assets/models/ruins/rubble.glb")
const FALL_SOUND: AudioStream = preload("res://assets/audio/collapse.wav")
const BREAK_SOUND: AudioStream = preload("res://assets/audio/cover_break.wav")
const PUFF: Shader = preload("res://scenes/defense/fx_puff.gdshader")
const PUFFS: Texture2D = preload("res://assets/textures/fx/puffs.png")
## Прочность вещей: по слову в названии.
const TOUGHNESS: Dictionary[String, float] = {
	"Ridge": 80.0, "Ice": 40.0, "Crystal": 40.0, "Container": 30.0, "Barricade": 20.0, "Habitat": 45.0, "Drill": 60.0,
	"Watch": 35.0, "Dish": 40.0, "Train": 80.0, "Truck": 35.0, "Boxes": 16.0, "Barrel": 12.0, "House": 65.0,
	"TerraceWall": 24.0, "Crates": 16.0, "Cover": 26.0,
}
## Камень крошится, остальное превращается в железный лом.
const STONES: Array[String] = ["Ridge", "Ice", "Crystal"]
## Валуны, на которые рассыпается скала, и их материалы.
const STONE_MODELS: Array[String] = ["res://assets/models/snow_base/stone_a.glb", "res://assets/models/snow_base/stone_b.glb", "res://assets/models/snow_base/stone_c.glb"]
const STONE_LOOKS: Array[String] = ["res://scenes/defense/rock_stone_a.tres", "res://scenes/defense/rock_stone_b.tres", "res://scenes/defense/rock_stone_c.tres"]
## Какую часть сломанного чинит новая волна.
const HEAL_SHARE: float = 0.34
## Чинит всё, что пролежало столько волн.
const HEAL_WAVES: int = 3
## В «Двух базах» волн нет: чинится по времени.
const HEAL_TIME: float = 60.0
## Карту проходов пересчитываем не чаще.
const NAVIGATION_DELAY: float = 2.5
## Обвал ранит тех, кто внутри.
const COLLAPSE_DAMAGE: int = 60
const MAX_DUST: int = 10
## Ядерный заряд: в этом круге не остаётся ни стен, ни вещей, ни укрытий.
const NUKE_RADIUS: float = 18.0
## Здание, которого круг коснулся ближе этого от стен, рушится целиком.
const NUKE_FLATTEN: float = 9.0
const NUKE_POWER: float = 5000.0
## Снесённое ядерным зарядом не чинится столько волн (в «базах» — минут).
const NUKE_REST: int = 3
## Один игрок просит о ядерном взрыве не чаще, мс.
const NUKE_GAP: int = 15000


class Prop:
	var body: CSGBox3D
	var left: float
	var full: float
	var is_broken: bool = false
	var age: int = 0
	var is_stone: bool = false
	var hidden: Array = []
	var rubble: Node3D


var _props: Array[Prop] = []
## Чья модель: точная деталь → вещь. Собирается при первой поломке.
var _owners: Dictionary = {}
var _has_owners: bool = false
var _buildings: Array[Node] = []
var _ruins: Dictionary[int, BuildingRuin] = {}
var _ages: Dictionary[int, int] = {}
var _nuke_times: Dictionary[int, int] = {}
var _heaps: Dictionary[int, Array] = {}
var _navigation_wait: float = 0.0
var _heal_time: float = 0.0
var _dust: Array[GPUParticles3D] = []

static var _rubble_meshes: Array[Mesh] = []
static var _stone_meshes: Array[Mesh] = []
static var _stone_looks: Array[Material] = []


static func find(tree: SceneTree) -> MapRuin:
	return tree.get_first_node_in_group("map_ruin") as MapRuin


## Для проверок и для кода, которому карта уже знакома.
static func hurt(tree: SceneTree, point: Vector3, radius: float, damage: float) -> void:
	tree.call_group("map_ruin", "hurt_at", point, radius, damage)


static func chip(tree: SceneTree, point: Vector3, radius: float, damage: int) -> void:
	tree.call_group("map_ruin", "chip_at", point, radius, damage)


## Взрыв рядом. Работает только там, где решается игра. Пушки и снаряды зовут
## это через группу map_ruin: прямая ссылка замкнула бы скрипты в круг.
func hurt_at(point: Vector3, radius: float, damage: float) -> void:
	if Network.is_host():
		_hurt(point, radius, damage)


## Выстрел героя: игрок сообщает серверу, куда попал.
func chip_at(point: Vector3, radius: float, damage: int) -> void:
	if Network.is_host():
		_hurt(point, radius, damage)
	else:
		_ask_chip.rpc_id(1, point, radius, damage)


@rpc("any_peer", "call_remote", "reliable")
func _ask_chip(point: Vector3, radius: float, damage: int) -> void:
	if Network.is_host() and point.is_finite() and is_finite(radius) and HitGuard.find_shooter(self):
		_hurt(point, clampf(radius, 0.1, 12.0), clampi(damage, 0, 300))


## Ядерный заряд: сносит всё в круге. Игрок по сети просит об этом сервер.
func nuke_at(point: Vector3) -> void:
	if Network.is_host():
		_nuke(point)
	else:
		_ask_nuke.rpc_id(1, point)


@rpc("any_peer", "call_remote", "reliable")
func _ask_nuke(point: Vector3) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	var now: int = Time.get_ticks_msec()
	# Чаще перезарядки ядерный заряд не бросить: лишние просьбы не слушаем.
	if Network.is_host() and point.is_finite() and now - _nuke_times.get(peer, -NUKE_GAP) >= NUKE_GAP and HitGuard.find_shooter(self):
		_nuke_times[peer] = now
		_nuke(point)


func _nuke(point: Vector3) -> void:
	_hurt(point, NUKE_RADIUS, NUKE_POWER)
	for i in _buildings.size():
		var building: Building = _buildings[i]
		# Заряд мог упасть на крышу: сравниваем на высоте пола здания.
		var floor_y: float = building.global_position.y
		var is_level: bool = point.y > floor_y - 1.0 and point.y < floor_y + building.size.y + NUKE_FLATTEN
		var low := Vector3(point.x, floor_y + 0.5, point.z) if is_level else point
		if not building.has_inside(low, NUKE_RADIUS + 0.5):
			continue
		if building.has_inside(low, NUKE_FLATTEN) and not _get_ruin(i).is_collapsed:
			_collapse.rpc(i)
			_crush(building)
			_navigation_wait = NAVIGATION_DELAY
		_ages[i] = -NUKE_REST
	for prop: Prop in _props:
		if prop.is_broken and prop.age == 0 and prop.body.global_position.distance_to(point) < NUKE_RADIUS + prop.body.size.length() * 0.5:
			prop.age = -NUKE_REST
	for cover: Node in get_tree().get_nodes_in_group("covers"):
		if cover is Cover and cover.global_position.distance_to(point) < NUKE_RADIUS + 1.2:
			cover.take_damage(int(NUKE_POWER))


static func heal(tree: SceneTree) -> void:
	var ruin: MapRuin = find(tree)
	if ruin and Network.is_host():
		ruin._heal()


## Всё сломанное: для того, кто вошёл посреди боя.
static func describe(tree: SceneTree) -> Array:
	var ruin: MapRuin = find(tree)
	if ruin == null:
		return []
	var props: PackedInt32Array = []
	for i in ruin._props.size():
		if ruin._props[i].is_broken:
			props.append(i)
	var houses: Dictionary = {}
	for i: int in ruin._ruins:
		houses[i] = ruin._ruins[i].describe()
	return [props, houses]


static func restore(tree: SceneTree, state: Array) -> void:
	var ruin: MapRuin = find(tree)
	if ruin == null or state.is_empty():
		return
	ruin._show_props(state[0], true, true)
	ruin._hide_again()
	for i: int in state[1]:
		var house: BuildingRuin = ruin._get_ruin(i)
		var row: Array = state[1][i]
		if row[0]:
			house.collapse(true)
			ruin._add_heap(i)
		else:
			house.set_stage(row[1], 1)
			house.set_stage(row[2], 2)


func _ready() -> void:
	_buildings = get_tree().get_nodes_in_group("buildings")
	var geometry: Node = get_parent().get_node("Geometry")
	for body: Node in geometry.get_children():
		if not body is CSGBox3D or ("Terrace" in body.name and not "TerraceWall" in body.name) or "Portal" in body.name:
			continue
		for word: String in TOUGHNESS:
			if word in body.name:
				var prop := Prop.new()
				prop.body = body
				prop.full = TOUGHNESS[word]
				prop.left = prop.full
				prop.is_stone = word in STONES
				_props.append(prop)
				break
	ExactShapes.fit(get_parent())
	if Network.mode != Network.Mode.SERVER:
		_warm_up()
	# Здания делим на куски по одному, чтобы бой не дёрнулся при первом взрыве.
	for i in _buildings.size():
		await get_tree().create_timer(0.1).timeout
		_get_ruin(i)


## Видеокарта собирает шейдеры дыр заранее, а не посреди боя.
func _warm_up() -> void:
	var blank := ImageTexture3D.new()
	blank.create(Image.FORMAT_R8, 1, 1, 1, false, [Image.create_empty(1, 1, false, Image.FORMAT_R8)])
	for shader: Shader in [BuildingRuin.SHADER, BuildingRuin.GLOW]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.02
		mesh.mesh = box
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("ruin_map", blank)
		mesh.material_override = material
		mesh.position = Vector3(0, 0.5, 0)
		add_child(mesh)
		get_tree().create_timer(4.0).timeout.connect(mesh.queue_free)


func _physics_process(delta: float) -> void:
	if not Network.is_host():
		return
	if _navigation_wait > 0.0:
		_navigation_wait -= delta
		if _navigation_wait <= 0.0:
			get_tree().call_group("navigation_area", "rebuild_later")
	if Network.is_bases:
		_heal_time += delta
		if _heal_time > HEAL_TIME:
			_heal_time = 0.0
			_heal()


## Игрок сменил качество прямо в бою.
func redress() -> void:
	for house: BuildingRuin in _ruins.values():
		house.redress()


func _get_ruin(index: int) -> BuildingRuin:
	if not _ruins.has(index):
		_ruins[index] = BuildingRuin.new(_buildings[index])
	return _ruins[index]


# --- Сервер ---

func _hurt(point: Vector3, radius: float, damage: float) -> void:
	for i in _buildings.size():
		var building: Building = _buildings[i]
		if not building.has_inside(point, radius + 0.5) and not (building.has_inside(point - Vector3.UP * 1.5, radius)):
			continue
		var house: BuildingRuin = _get_ruin(i)
		if house.is_collapsed:
			continue
		var changed: Array[PackedInt32Array] = house.hurt(point, radius, damage)
		if changed[0]:
			_break.rpc(i, changed[0], 1)
		if changed[1]:
			_ages[i] = mini(_ages.get(i, 0), 0)
			_break.rpc(i, changed[1], 2)
			_navigation_wait = NAVIGATION_DELAY
			if house.is_too_weak():
				_collapse.rpc(i)
				_crush(building)
	var broken: PackedInt32Array = []
	for i in _props.size():
		var prop: Prop = _props[i]
		if prop.is_broken or prop.body.global_position.distance_to(point) > radius + prop.body.size.length() * 0.5:
			continue
		var own: Vector3 = prop.body.to_local(point)
		var half: Vector3 = prop.body.size * 0.5
		if own.distance_to(own.clamp(-half, half)) > radius:
			continue
		prop.left -= damage
		if prop.left <= 0.0:
			prop.age = 0
			broken.append(i)
	if broken:
		_drop_stacked(broken)
		_show_props.rpc(broken, true)
		_navigation_wait = NAVIGATION_DELAY


## То, что стояло на сломанном, рушится следом: иначе верхний контейнер оставался висеть в воздухе.
## Идём вверх по стопке, пока есть что ронять.
func _drop_stacked(broken: PackedInt32Array) -> void:
	var checked: int = 0
	while checked < broken.size():
		var low: Prop = _props[broken[checked]]
		checked += 1
		var top: float = low.body.global_position.y + low.body.size.y * 0.5
		var half: Vector3 = low.body.size * 0.5 + Vector3(0.3, 0.0, 0.3)
		for i in _props.size():
			var prop: Prop = _props[i]
			if prop.is_broken or broken.has(i):
				continue
			var foot: float = prop.body.global_position.y - prop.body.size.y * 0.5
			if absf(foot - top) > 0.6:
				continue
			var own: Vector3 = low.body.to_local(prop.body.global_position)
			if absf(own.x) < half.x and absf(own.z) < half.z:
				prop.left = 0.0
				prop.age = low.age
				broken.append(i)


## Крыша падает на головы: достаётся и врагам, и героям.
func _crush(building: Building) -> void:
	for robot: Robot in get_tree().get_nodes_in_group("enemies"):
		if robot.health.is_alive() and not robot.is_flying and building.has_inside(robot.global_position):
			robot.take_damage(COLLAPSE_DAMAGE)
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.health.is_alive() and building.has_inside(hero.global_position):
			hero.take_damage(4, Player.Source.OTHER, "Обвал здания")


func _get_bodies() -> Array[Vector3]:
	var bodies: Array[Vector3] = []
	for node: Node3D in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("enemies"):
		bodies.append(node.global_position)
	return bodies


## Новый бой начинается с целой карты: чиним всё, что не занято.
func reset() -> void:
	if not Network.is_host():
		return
	for i: int in _ruins:
		_ages[i] = HEAL_WAVES + 1
	for prop: Prop in _props:
		if prop.is_broken:
			prop.age = HEAL_WAVES + 1
	_heal()


func _heal() -> void:
	var bodies: Array[Vector3] = _get_bodies()
	for i: int in _ruins:
		var house: BuildingRuin = _ruins[i]
		_ages[i] = _ages.get(i, 0) + 1
		if _ages[i] <= 0:
			continue
		var repairs: PackedInt32Array = house.pick_repairs(1.0 if _ages[i] > HEAL_WAVES else HEAL_SHARE, bodies)
		if repairs.is_empty():
			continue
		if house.is_collapsed:
			_rebuild_house.rpc(i)
		_break.rpc(i, repairs, 0)
		_navigation_wait = 1.0
	var fixed: PackedInt32Array = []
	for i in _props.size():
		var prop: Prop = _props[i]
		if not prop.is_broken:
			prop.left = prop.full
			continue
		prop.age += 1
		if prop.age <= 0 or (prop.age <= HEAL_WAVES and randf() > HEAL_SHARE):
			continue
		var room := AABB(-prop.body.size * 0.5, prop.body.size).grow(1.2)
		if not bodies.any(func(point: Vector3) -> bool: return room.has_point(prop.body.to_local(point))) and not _has_tower(prop):
			fixed.append(i)
	# Верхний не чиним раньше нижнего: иначе он появится в воздухе.
	var is_settled: bool = false
	while not is_settled:
		is_settled = true
		for i: int in fixed.duplicate():
			var under: int = _find_support(i)
			if under >= 0 and _props[under].is_broken and not fixed.has(under):
				fixed.remove_at(fixed.find(i))
				is_settled = false
	if fixed:
		_show_props.rpc(fixed, false)
		_navigation_wait = 1.0


## На чём стоит вещь: номер вещи под ней или минус один, если она на земле.
func _find_support(index: int) -> int:
	var prop: Prop = _props[index]
	var foot: float = prop.body.global_position.y - prop.body.size.y * 0.5
	for i in _props.size():
		var low: Prop = _props[i]
		if i == index or absf(foot - (low.body.global_position.y + low.body.size.y * 0.5)) > 0.6:
			continue
		var own: Vector3 = low.body.to_local(prop.body.global_position)
		if absf(own.x) < low.body.size.x * 0.5 + 0.3 and absf(own.z) < low.body.size.z * 0.5 + 0.3:
			return i
	return -1


## На освободившемся месте могли построить башню.
func _has_tower(prop: Prop) -> bool:
	var room := AABB(-prop.body.size * 0.5, prop.body.size).grow(1.6)
	return get_tree().get_nodes_in_group("turrets").any(func(turret: Turret) -> bool: return room.has_point(prop.body.to_local(turret.global_position)))


# --- У всех ---

@rpc("authority", "call_local", "reliable")
func _break(index: int, items: PackedInt32Array, stage: int) -> void:
	var house: BuildingRuin = _get_ruin(index)
	house.set_stage(items, stage)
	if Network.mode == Network.Mode.SERVER:
		return
	if stage == 0:
		for i in mini(items.size(), 4):
			_puff(house.get_center(items[i * items.size() / 4]), 1.4)
		_thin_heap(index)
		return
	if stage == 1:
		Debris.throw_plates(self, house.get_center(items[0]), 3, 1.0, Color(0.55, 0.54, 0.52))
		return
	for i in mini(items.size(), 5):
		var point: Vector3 = house.get_center(items[i])
		Debris.throw_plates(self, point, 8, 2.4, Color(0.55, 0.54, 0.52), Vector3.UP * 5.0)
		if i < 2:
			_puff(point, 1.5)
	for item: int in items:
		if house.pieces[item].is_base and _heaps.get(index, []).size() < 26:
			var place: Vector3 = house.get_center(item)
			place.y = _buildings[index].global_position.y
			_heaps.get_or_add(index, []).append(_add_rubble(place, Vector3(2.6, 2.4, 2.6), item % 2))
	_play(BREAK_SOUND, house.get_center(items[0]), 0.0, 0.7)


@rpc("authority", "call_local", "reliable")
func _collapse(index: int) -> void:
	_get_ruin(index).collapse(true)
	if Network.mode == Network.Mode.SERVER:
		return
	var building: Building = _buildings[index]
	_add_heap(index)
	var middle: Vector3 = building.global_position
	for i in 5:
		var point: Vector3 = building.to_global(Vector3(randf_range(-0.4, 0.4) * building.size.x, 1.0, randf_range(-0.4, 0.4) * building.size.z))
		_puff(point, 4.5)
		Debris.throw_plates(self, point + Vector3.UP * 2.0, 5, 3.6, Color(0.5, 0.5, 0.5), Vector3.UP * 4.0)
	_play(FALL_SOUND, middle, 4.0, 1.0)
	CameraShake.add(get_viewport().get_camera_3d(), middle, 1.0)
	get_tree().call_group("player_ui", "show_big", "ЗДАНИЕ РУХНУЛО")


@rpc("authority", "call_local", "reliable")
func _rebuild_house(index: int) -> void:
	_get_ruin(index).collapse(false)


@rpc("authority", "call_local", "reliable")
func _show_props(items: PackedInt32Array, is_broken: bool, is_quiet: bool = false) -> void:
	# Сначала убираем столкновения у всех: иначе куча верхней вещи ляжет на короб нижней и повиснет.
	var changed: Array[int] = []
	for i: int in items:
		var prop: Prop = _props[i]
		if prop.is_broken == is_broken:
			continue
		changed.append(i)
		prop.is_broken = is_broken
		prop.body.use_collision = not is_broken
		ExactShapes.switch(prop.body, not is_broken)
		if not is_broken:
			prop.left = prop.full
	if Network.mode == Network.Mode.SERVER:
		return
	# Вспышки, обломки и звук — только у первых: ядерный заряд ломает десяток вещей за кадр.
	var loud: int = 0 if is_quiet else 4
	for i: int in changed:
		var prop: Prop = _props[i]
		var center: Vector3 = prop.body.global_position
		if is_broken:
			_hide_prop(prop)
			var size: Vector3 = prop.body.size
			prop.rubble = Node3D.new()
			add_child(prop.rubble)
			# Длинную вещь засыпаем несколькими кучами, иначе камни вытянутся.
			var count := Vector2i(maxi(roundi(size.x / 4.0), 1), maxi(roundi(size.z / 4.0), 1))
			for x in count.x:
				for z in count.y:
					var spot := Vector3(((x + 0.5) / count.x - 0.5) * size.x, -size.y * 0.5, ((z + 0.5) / count.y - 0.5) * size.z)
					# Камни встают горой, а железо ложится низкой кучей листов: высокая торчала чёрными шипами.
					var tall: float = clampf(size.y * randf_range(1.2, 1.9), 1.6, 5.5) if prop.is_stone else clampf(size.y * randf_range(0.3, 0.45), 0.7, 1.7)
					var ground: Vector3 = _drop(prop.body.to_global(spot))
					var heap: Node3D
					if prop.is_stone:
						# Скала рассыпается на валуны. Бетонные плиты с арматурой — только для зданий.
						heap = _add_stones(ground, Vector3(size.x / count.x, size.y, size.z / count.y), prop.body.global_basis)
					else:
						heap = _add_rubble(ground, Vector3(size.x / count.x * 1.35, tall, size.z / count.y * 1.35), 2, prop.body.global_basis)
					heap.reparent(prop.rubble)
			loud -= 1
			if loud < 0:
				if not is_quiet:
					_puff(center, clampf(size.length() * 0.28, 1.4, 3.5))
				continue
			for k in clampi(int(size.length() / 5.0), 1, 4):
				var point: Vector3 = prop.body.to_global(Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4)) * size)
				_puff(point, clampf(size.length() * 0.28, 1.4, 3.5))
				Debris.throw_plates(self, point, 9, clampf(size.y * 0.8, 1.4, 3.6), Color(0.45, 0.42, 0.4), Vector3.UP * 6.0)
			# Вещь не оседает, а рвётся: вспышка и клуб огня по её размеру.
			Blast.burst(self, center, clampf(size.length() * 0.16, 0.7, 2.2))
			_play(FALL_SOUND if prop.full > 60.0 else BREAK_SOUND, center, 0.0, 1.25)
			CameraShake.add(get_viewport().get_camera_3d(), center, 0.5)
		else:
			_puff(center, 2.0)
			for row: Array in prop.hidden:
				if is_instance_valid(row[0]):
					row[0].set(row[1], row[2])
			prop.hidden.clear()
			if is_instance_valid(prop.rubble):
				prop.rubble.queue_free()
	# После починки заново прячем то, что всё ещё сломано: соседи делят место.
	if not is_broken:
		for prop: Prop in _props:
			if prop.is_broken:
				_hide_prop(prop)


## Прячет всё, что видно на месте вещи: и снежный вид, и вид других стилей.
## Видимость занята сменой стиля, поэтому убираем вещи из слоёв рисования.
## Вошедший посреди боя получает список сломанного раньше, чем карта достроена:
## вид вещи для его стиля карты появлялся позже и оставался на экране, хотя пройти
## сквозь него уже можно. Когда карта готова, прячем сломанное ещё раз.
func _hide_again() -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	while is_inside_tree() and not get_tree().get_nodes_in_group(LoadingScreen.PART).is_empty():
		await get_tree().create_timer(0.5).timeout
	if not is_inside_tree():
		return
	await get_tree().create_timer(1.0).timeout
	# Карта достроена: точные детали теперь у всех вещей, список владельцев собираем заново.
	_has_owners = false
	for prop: Prop in _props:
		if prop.is_broken:
			_hide_prop(prop)
			ExactShapes.switch(prop.body, false)


func _hide_prop(prop: Prop) -> void:
	var room := AABB(-prop.body.size * 0.5, prop.body.size).grow(0.9)
	room.position.y -= 0.6
	room.size.y += 2.5
	for holder: String in ["Decor", "Style", "Crystals"]:
		var parent: Node = get_parent().get_node_or_null(holder)
		for node: Node in parent.get_children() if parent else []:
			var thing := node as Node3D
			if thing == null or thing is MultiMeshInstance3D or not room.has_point(prop.body.to_local(_get_middle(thing))):
				continue
			# Модель соседней вещи (контейнер сверху) не трогаем: у неё своя запись.
			# Иначе починка нижнего возвращала вид верхнему, а столкновений у того уже нет.
			if _is_foreign(thing, prop):
				continue
			for item: Node in [thing] + thing.find_children("*", "Node3D", true, false):
				# Уже спрятанное не трогаем: иначе при починке вернули бы ему «ничего не видно».
				if item is Light3D and item.light_energy > 0.0:
					prop.hidden.append([item, "light_energy", item.light_energy])
					item.light_energy = 0.0
				elif item is VisualInstance3D and not item is Light3D and item.layers != 0:
					prop.hidden.append([item, "layers", item.layers])
					item.layers = 0
	# Модель, чьи точные столкновения мы только что выключили, прячем всегда: середина
	# длинной или сдвинутой вещи могла не попасть в короб, и она оставалась видимой, но пустой.
	for solid: Variant in prop.body.get_meta("exact", []):
		var mesh := (solid.get_parent() if is_instance_valid(solid) else null) as VisualInstance3D
		if mesh and mesh.layers != 0:
			prop.hidden.append([mesh, "layers", mesh.layers])
			mesh.layers = 0
	# Сам блок виден только у некоторых вещей.
	if prop.body.layers != 0:
		prop.hidden.append([prop.body, "layers", prop.body.layers])
		prop.body.layers = 0


func _is_foreign(thing: Node3D, prop: Prop) -> bool:
	if not _has_owners:
		_has_owners = true
		_owners.clear()
		for other: Prop in _props:
			for solid: Variant in other.body.get_meta("exact", []):
				if is_instance_valid(solid):
					_owners[solid.get_parent()] = other
	for item: Node in [thing] + thing.find_children("*", "VisualInstance3D", true, false):
		if _owners.has(item):
			return _owners[item] != prop
	return false


## Вещь могла стоять на другой или на уступе: обломки падают до опоры, а не висят.
func _drop(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point - Vector3.UP * 0.15, point - Vector3.UP * 30.0, 1 | ExactShapes.COARSE_LAYER)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else point


func _get_middle(thing: Node3D) -> Vector3:
	if thing is MeshInstance3D and thing.mesh:
		return thing.global_transform * thing.mesh.get_aabb().get_center()
	for mesh: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh:
			return mesh.global_transform * mesh.mesh.get_aabb().get_center()
	return thing.global_position


# --- Обломки, пыль и звук ---

func _add_rubble(place: Vector3, size: Vector3, kind: int, turn := Basis.IDENTITY) -> MeshInstance3D:
	if _rubble_meshes.is_empty():
		var kit: Node = RUBBLE.instantiate()
		for part: String in ["Rubble0", "Rubble1", "Scrap0"]:
			_rubble_meshes.append(kit.find_child(part, true, false).mesh)
		kit.free()
	var mesh := MeshInstance3D.new()
	mesh.mesh = _rubble_meshes[kind]
	mesh.visibility_range_end = 95.0
	mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mesh)
	mesh.global_transform = Transform3D(turn.orthonormalized() * Basis(Vector3.UP, PI * float(int(place.x * 7.0) % 2)) * Basis.from_scale(size / Vector3(0.84, 1.0, 0.84)), place - Vector3.UP * 0.04)
	return mesh


## Россыпь валунов на месте скалы: пара крупных в середине, мелкие вокруг.
## Модели и материал — те же, что у целых камней, поэтому цвет идёт за видом карты.
func _add_stones(place: Vector3, size: Vector3, turn: Basis) -> Node3D:
	if _stone_meshes.is_empty():
		for i in STONE_MODELS.size():
			var kit: Node = (load(STONE_MODELS[i]) as PackedScene).instantiate()
			_stone_meshes.append((kit.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh)
			_stone_looks.append(load(STONE_LOOKS[i]))
			kit.free()
	var heap := Node3D.new()
	heap.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(heap)
	heap.global_transform = Transform3D(turn.orthonormalized(), place)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(Vector3i(place * 10.0))
	var reach := Vector2(size.x, size.z) * 0.5
	var big: float = clampf(minf(size.x, size.z) * 0.3, 0.5, 1.25)
	for i in clampi(roundi(size.x * size.z * 0.5), 4, 7):
		var kind: int = dice.randi() % _stone_meshes.size()
		var rock := MeshInstance3D.new()
		rock.mesh = _stone_meshes[kind]
		rock.material_override = _stone_looks[kind]
		rock.visibility_range_end = 95.0
		heap.add_child(rock)
		# Первые два — крупные, у середины; остальные мельче и дальше.
		var grade: float = big * (dice.randf_range(0.8, 1.05) if i < 2 else dice.randf_range(0.28, 0.55))
		var away: float = dice.randf_range(0.0, 0.3) if i < 2 else sqrt(dice.randf_range(0.15, 1.0))
		var angle: float = dice.randf() * TAU
		var tilt := Basis(Vector3.UP, dice.randf() * TAU) * Basis(Vector3.RIGHT, dice.randf_range(-0.2, 0.2)) * Basis(Vector3.BACK, dice.randf_range(-0.2, 0.2))
		rock.transform = Transform3D(tilt * Basis.from_scale(Vector3(grade, grade * dice.randf_range(0.7, 1.0), grade)),
				Vector3(cos(angle) * reach.x * away, grade * 0.12, sin(angle) * reach.y * away))
	return heap


## Гора обломков на месте рухнувшего здания.
func _add_heap(index: int) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	var building: Building = _buildings[index]
	var list: Array = _heaps.get_or_add(index, [])
	var count := Vector2i(maxi(roundi(building.size.x / 6.0), 1), maxi(roundi(building.size.z / 6.0), 1))
	for x in count.x:
		for z in count.y:
			var spot := Vector3((x + 0.5) / count.x - 0.5, 0.0, (z + 0.5) / count.y - 0.5) * building.size
			list.append(_add_rubble(building.to_global(spot * Vector3(1, 0, 1)), Vector3(7.8, randf_range(5.0, 9.0), 7.8), (x + z) % 3, building.global_basis))


## Дом чинят — обломков у него всё меньше.
func _thin_heap(index: int) -> void:
	var list: Array = _heaps.get(index, [])
	var house: BuildingRuin = _ruins[index]
	var broken: int = house.pieces.filter(func(piece: BuildingRuin.Piece) -> bool: return piece.stage == 2).size()
	var left: int = 0 if broken == 0 else ceili(list.size() * 0.6)
	while list.size() > left:
		var heap: Variant = list.pop_back()
		if is_instance_valid(heap):
			heap.queue_free()


func _puff(point: Vector3, size: float) -> void:
	if Toaster.is_on or Graphics.values.detail == 0:
		return
	_dust = _dust.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	var dust: GPUParticles3D = null
	if _dust.size() < MAX_DUST:
		dust = _make_dust()
	else:
		dust = _dust.pop_front()
	_dust.append(dust)
	dust.global_position = point
	dust.scale = Vector3.ONE * size
	dust.restart()


func _make_dust() -> GPUParticles3D:
	var dust := GPUParticles3D.new()
	dust.amount = 20
	dust.lifetime = 2.6
	dust.local_coords = true
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.visibility_aabb = AABB(Vector3.ONE * -4.0, Vector3.ONE * 8.0)
	var way := ParticleProcessMaterial.new()
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 0.5
	way.direction = Vector3.UP
	way.spread = 85.0
	way.initial_velocity_min = 0.5
	way.initial_velocity_max = 2.4
	way.damping_min = 0.8
	way.damping_max = 1.4
	way.gravity = Vector3(0, 0.12, 0)
	way.scale_min = 0.8
	way.scale_max = 1.6
	way.angle_min = -180.0
	way.angle_max = 180.0
	way.anim_offset_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1))
	var growth := CurveTexture.new()
	growth.curve = grow
	way.scale_curve = growth
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.08, 1.0])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	way.color_ramp = ramp
	dust.process_material = way
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 1.5
	var look := ShaderMaterial.new()
	look.shader = PUFF
	look.set_shader_parameter("puffs", PUFFS)
	look.set_shader_parameter("smoke", Color(0.62, 0.59, 0.55))
	look.set_shader_parameter("use_ground", 0.35)
	look.set_shader_parameter("density", 1.0)
	look.set_shader_parameter("soft", 1.0)
	quad.material = look
	dust.draw_pass_1 = quad
	dust.emitting = false
	add_child(dust)
	return dust


func _play(stream: AudioStream, point: Vector3, volume: float, pitch: float) -> void:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.bus = &"SFX"
	sound.volume_db = volume
	sound.pitch_scale = pitch * randf_range(0.92, 1.08)
	sound.unit_size = 12.0
	sound.max_distance = 140.0
	add_child(sound)
	sound.global_position = point
	sound.play()
	sound.finished.connect(sound.queue_free)
