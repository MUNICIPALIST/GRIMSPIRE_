class_name Arsenal
extends CanvasLayer
## Снаряжение героя в обороне: оружие (клавиши 1–9, 0 или колёсико),
## граната (G) и магазин (B). Покупки действуют до конца боя.
## В магазине два 3D-показа: сам товар и герой, на котором он надет.
## Покупает не он, а DefenseWaves: по сети решает сервер.

@export var waves: DefenseWaves
@export var commander: Commander

const GRENADE_RANGE: float = 24.0
const NUKE_RANGE: float = 34.0
## Между двумя ядерными зарядами нужно подождать.
const NUKE_COOLDOWN: float = 25.0
const STAGE: PackedScene = preload("res://scenes/defense/model_stage.tscn")
const HERO_MODEL: PackedScene = preload("res://assets/models/hero/hero.glb")
const SKELETON: NodePath = ^"Robot_Skeleton/Skeleton3D"
## Порядок карточек в магазине.
const ITEMS: Array[String] = ["shotgun", "storm", "needle", "pulse", "cannon", "thunder", "judge", "rocket", "hail", "blade", "nuke", "jetpack", "armor", "speed", "regen", "shield", "guards", "wave", "train", "train_guns", "train_ring", "train_field", "train_lance", "train_shot", "core", "stand", "ally_drone", "ally_tank", "ally_heli", "ally_medic", "ally_power"] + VEHICLES
## Техника: названия сцен из scenes/vehicles. Стоит в гараже, пока не купят.
const VEHICLES: Array[String] = ["rover", "hoverbike", "tank", "artillery", "helicopter", "jet"]
## Разделы магазина: название и что в нём лежит. Пустой список — всё подряд.
const TABS: Array[Array] = [
	["Всё", []],
	["Оружие", ["shotgun", "storm", "needle", "pulse", "cannon", "thunder", "judge", "rocket", "hail", "blade", "nuke"]],
	["Снаряжение", ["jetpack", "armor", "speed", "regen"]],
	["База", ["shield", "guards", "wave", "train", "train_guns", "train_ring", "train_field", "train_lance", "train_shot", "core", "stand"]],
	["Техника", VEHICLES],
	["Отряд", ["ally_drone", "ally_tank", "ally_heli", "ally_medic", "ally_power"]],
]
const VEHICLE_HINTS: Dictionary[String, String] = {
	"rover": "Быстрый багги с пулемётом и ракетами. Появится у базы.",
	"hoverbike": "Летит над землёй, перепрыгивает преграды. Появится у базы.",
	"tank": "Толстая броня, пушка и управляемая ракета. Появится у базы.",
	"artillery": "Бьёт фугасами через всю карту. Появится у базы.",
	"helicopter": "Висит над боем, ракеты с наведением. Появится на площадке у базы.",
	"jet": "Самый быстрый: заход, залп ракет, уход. Появится на площадке у базы.",
}
const TITLES: Dictionary[String, String] = {
	"armor": "Броня", "speed": "Ускоритель", "regen": "Саморемонт", "jetpack": "Джетпак", "nuke": "Ядерный заряд", "core": "Ремонт базы", "stand": "Запасной купол",
}
const HINTS: Dictionary[String, String] = {
	"armor": "Каждая ступень: +5 здоровья. Герой носит её на себе.",
	"speed": "Каждая ступень: любое оружие стреляет на 20% быстрее.",
	"regen": "Ранец лечит, если герой 5 секунд не получал урона.",
	"jetpack": "Держи пробел в воздухе — летишь. На земле топливо копится само. Каждая ступень: бак и тяга больше, потолок выше.",
	"nuke": "Один бросок, клавиша N. Сносит дома, скалы и всех врагов в круге 18 метров. Между зарядами 25 секунд. Сам отойди подальше!",
	"core": "Возвращает базе четверть здоровья.",
	"stand": "Когда у базы остаётся треть здоровья, она сама закрывается куполом на 12 секунд, отбрасывает врагов и ускоряет башни. Один такой купол есть в каждой волне, а этот — ещё один, если первый уже сработал.",
}
## Как лучше повернуть героя, чтобы покупку было видно.
const HERO_YAWS: Dictionary[String, float] = {"armor": 0.35, "speed": 0.5, "regen": 2.6, "jetpack": 2.6, "core": 0.35, "stand": 0.35}

var levels: Dictionary[String, int] = {"speed": 0, "armor": 0, "regen": 0, "jetpack": 0}

## Номера купленного оружия по порядку. Нулевое есть сразу.
var _owned: Array[int] = [0]
var _index: int = 0
## Какую гранату бросает G: номер из MortarShell.Kind.
var grenade_kind: int = 0
var _grenade_time: float = 0.0
var _nukes: int = 0
var _nuke_time: float = 0.0
var _selected: String = "shotgun"
var _cards: Dictionary[String, Button] = {}
var _tab: int = 0
var _item_stage: ModelStage
var _hero_stage: ModelStage
var _doll: Skeleton3D

## В сетевой игре герой появляется не сразу.
@onready var _hero: Player = Player.find_local(get_tree())


func _ready() -> void:
	HudLayout.bind("weapon", [%Weapons])
	add_to_group("player_ui")
	add_to_group("arsenal")
	add_to_group(BattleSave.GROUP)
	%Shop.hide()
	%Shop.add_to_group("menu_window")
	%Bar.hide()
	waves.credits_changed.connect(func(_credits: int) -> void: _update_shop())
	waves.bought.connect(_on_bought)
	waves.buy_refused.connect(func() -> void: %DenySound.play())
	waves.all_waves_cleared.connect(close_shop)
	waves.team_defeated.connect(close_shop)
	waves.match_restarted.connect(_on_match_restarted)
	for core: Structure in get_tree().get_nodes_in_group("core"):
		core.health.changed.connect(func(_current: int, _maximum: int) -> void: _update_shop())
		core.guard.changed.connect(_update_shop)
	var wheel := WeaponWheel.new()
	wheel.arsenal = self
	add_child(wheel)
	_add_tabs()
	for item: String in ITEMS:
		# Бронепоезд есть только на круглой карте обороны: там эстакада.
		if item.begins_with("train") and (Network.is_bases or Network.is_dam):
			continue
		# Свой отряд и аварийный купол — только в обороне.
		if (item.begins_with("ally_") or item == "stand") and Network.is_bases:
			continue
		if item not in VEHICLES:
			_add_card(item)
	_add_vehicle_cards.call_deferred()
	%BuyButton.pressed.connect(_buy)
	%CloseButton.pressed.connect(close_shop)
	commander.get_node("%ShopButton").pressed.connect(open_shop)


## Наш герой вошёл в сетевую игру.
func watch(hero: Player) -> void:
	_hero = hero


## Видно ли оружие в углу экрана. Под него рисуется панель.
func is_bar_visible() -> bool:
	return %Bar.visible


func _process(delta: float) -> void:
	_grenade_time = maxf(_grenade_time - delta, 0.0)
	_nuke_time = maxf(_nuke_time - delta, 0.0)
	%Bar.visible = _hero != null and commander.mode == Commander.Mode.HERO and _hero.health.is_alive() and _hero.vehicle == null and not %Shop.visible
	if %Bar.visible:
		_update_bar()


## Магазин ловит Esc раньше меню паузы.
func _input(event: InputEvent) -> void:
	if not %Shop.visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("shop") or event.is_action_pressed("commander"):
		close_shop()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _hero == null or waves.outcome != WaveManager.Outcome.NONE:
		return
	if event.is_action_pressed("shop") and commander.is_controlled() and commander.mode < Commander.Mode.TURRET:
		open_shop()
		return
	if not _hero.is_controlled() or not _hero.health.is_alive() or _hero.vehicle:
		return
	# С Alt те же цифры нанимают бойцов, см. ArmyPanel.
	for i in 0 if event is InputEventKey and event.alt_pressed else HeroGear.WEAPONS.size():
		if event.is_action_pressed("slot_%d" % (i + 1)):
			select(_owned.find(i))
	if event.is_action_pressed("grenade"):
		# Alt+G меняет вид гранаты, просто G бросает.
		if event is InputEventKey and event.alt_pressed:
			grenade_kind = (grenade_kind + 1) % MortarShell.KIND_NAMES.size()
			%BuySound.play()
			_update_bar()
		else:
			_throw_grenade()
	elif event.is_action_pressed("nuke") and _nukes > 0:
		if _nuke_time > 0.0:
			%DenySound.play()
			return
		_nukes -= 1
		_nuke_time = NUKE_COOLDOWN
		_throw(NUKE_RANGE, true)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				select(posmod(_index - 1, _owned.size()))
			MOUSE_BUTTON_WHEEL_DOWN:
				select(posmod(_index + 1, _owned.size()))


## Для карусели оружия (WeaponWheel).
func get_owned() -> Array[int]:
	return _owned


func get_index_now() -> int:
	return _index


## Можно ли сейчас менять оружие: герой жив, пеший и под управлением.
func can_switch() -> bool:
	return _hero != null and is_instance_valid(_hero) and waves.outcome == WaveManager.Outcome.NONE \
			and _hero.is_controlled() and _hero.health.is_alive() and _hero.vehicle == null and not %Shop.visible


func hold_fire() -> void:
	if _hero != null and is_instance_valid(_hero):
		_hero.hold_fire()


## Картинка оружия: та же, что на карточке магазина.
func get_weapon_icon(weapon: int) -> Texture2D:
	var item: String = HeroGear.WEAPON_IDS[weapon]
	if item in _cards and _cards[item].icon:
		return _cards[item].icon
	if Network.mode == Network.Mode.SERVER:
		return null
	var stage: ModelStage = STAGE.instantiate()
	add_child(stage)
	return stage.take_picture(HeroGear.WEAPONS[weapon].model.instantiate(), 128)


## Берёт в руки одно из купленных. Минус один — такого ещё нет.
func select(index: int) -> void:
	if index < 0 or index == _index:
		return
	_index = index
	_hero.set_weapon(HeroGear.WEAPONS[_owned[index]])


## Номер оружия в руках и есть ли у героя такое. Спрашивает верстак.
func get_selected() -> int:
	return _owned[_index]


func owns(weapon: int) -> bool:
	return weapon in _owned


func open_shop() -> void:
	%Shop.show()
	commander.set_controlled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_open_stages()
	show_item(_selected)


func close_shop() -> void:
	if not %Shop.visible:
		return
	%Shop.hide()
	# Закрытый магазин не должен занимать видеокарту.
	_item_stage.queue_free()
	_hero_stage.queue_free()
	if waves.outcome == WaveManager.Outcome.NONE:
		commander.set_controlled(true)


## Показывает товар: модель, описание и героя, на котором он надет.
func show_item(item: String) -> void:
	_selected = item
	_item_stage.show_model(_create_model(item))
	var weapon: int = HeroGear.WEAPON_IDS.find(item)
	if weapon > 0:
		_hero_stage.turn_to(-0.9)
	else:
		_hero_stage.turn_to(HERO_YAWS.get(item, 0.35))
	_update_shop()


func _throw_grenade() -> void:
	if _grenade_time > 0.0:
		return
	_grenade_time = HeroSkills.BASE_GRENADE_COOLDOWN - HeroSkills.get_bonus(_hero.skills, "grenade_cooldown")
	_throw(GRENADE_RANGE, false, grenade_kind)


func _throw(reach: float, is_nuke: bool = false, kind: int = 0) -> void:
	var from: Vector3 = _hero.get_aim_point() + Vector3.UP * 0.4
	var target: Vector3 = _hero.get_look_point()
	if from.distance_to(target) > reach:
		target = from + from.direction_to(target) * reach
	# Граната падает на землю под точкой прицела.
	var query := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 0.5, target + Vector3.DOWN * 30.0, 1)
	var ground: Dictionary = _hero.get_world_3d().direct_space_state.intersect_ray(query)
	if ground:
		target = ground.position
	_hero.throw_grenade(from, target, is_nuke, kind)
	$ThrowSound.play()


## Покупка состоялась: берём оружие в руки или надеваем улучшение.
func _on_bought(item: String, count: int) -> void:
	%BuySound.play()
	var weapon: int = HeroGear.WEAPON_IDS.find(item)
	if weapon > 0:
		_owned.append(weapon)
		# Порядок клавиш всегда один и тот же.
		_owned.sort()
		_index = _owned.find(weapon)
		_hero.set_weapon(HeroGear.WEAPONS[weapon])
	elif item == "nuke":
		_nukes += 1
	elif item in levels:
		levels[item] = count
		_hero.set_gear_levels(levels)
	if %Shop.visible:
		show_item(_selected)


## Для сохранения боя: что куплено и что в руках.
func get_save() -> Dictionary:
	var parts: Dictionary = {}
	for weapon: int in _owned:
		parts[weapon] = _hero.get_fitting(weapon)
	return {"owned": _owned, "index": _index, "levels": levels, "nukes": _nukes, "parts": parts, "grenade": grenade_kind}


func load_save(state: Dictionary) -> void:
	_owned.assign(state.owned)
	_index = clampi(state.index, 0, _owned.size() - 1)
	_nukes = state.nukes
	grenade_kind = clampi(int(state.get("grenade", 0)), 0, MortarShell.KIND_NAMES.size() - 1)
	for item: String in levels:
		levels[item] = state.levels.get(item, 0)
	for weapon: int in state.parts:
		_hero.set_fitting(weapon, state.parts[weapon])
	_hero.set_weapon(HeroGear.WEAPONS[_owned[_index]])
	_hero.set_gear_levels(levels)


## Новый сетевой бой: покупки прошлого боя пропадают.
func _on_match_restarted() -> void:
	if waves.is_endless or _hero == null:
		return
	_owned = [0]
	_index = 0
	_nukes = 0
	for item: String in levels:
		levels[item] = 0
	_hero.clear_fittings()
	_hero.set_weapon(HeroGear.WEAPONS[0])
	_hero.set_gear_levels(levels)


# --- Окно магазина ---

## Машины входят в игру позже магазина, поэтому их карточки делаем следом.
## Каких машин на карте нет, тех нет и в продаже.
func _add_vehicle_cards() -> void:
	for item: String in VEHICLES:
		if _find_vehicle(item):
			_add_card(item)
	# Раздел без товаров (карта без техники) прячем.
	for i in TABS.size():
		%Tabs.get_child(i).visible = TABS[i][1].is_empty() or TABS[i][1].any(func(item: String) -> bool: return _cards.has(item))


## Разделы сверху: слова с чертой, как в главном меню. Группу кнопок задаёт код.
func _add_tabs() -> void:
	var group := ButtonGroup.new()
	for i in TABS.size():
		var tab := Button.new()
		tab.text = TABS[i][0]
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = i == _tab
		tab.focus_mode = Control.FOCUS_NONE
		tab.theme_type_variation = &"Choice"
		tab.pressed.connect(_show_tab.bind(i))
		%Tabs.add_child(tab)


## Показывает карточки одного раздела и выбирает в нём первый товар.
func _show_tab(index: int) -> void:
	_tab = index
	var items: Array = TABS[index][1]
	var first: String = ""
	for item: String in _cards:
		_cards[item].visible = items.is_empty() or item in items
		if _cards[item].visible and first == "":
			first = item
	if first != "" and not _cards[_selected].visible:
		show_item(first)


func _add_card(item: String) -> void:
	var card := Button.new()
	# Карточки в два столбца, список прокручивается.
	card.custom_minimum_size = Vector2(190, 50)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.visible = TABS[_tab][1].is_empty() or item in TABS[_tab][1]
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.focus_mode = Control.FOCUS_NONE
	card.toggle_mode = true
	card.theme_type_variation = &"Slot"
	card.add_theme_constant_override("icon_max_width", 38)
	card.add_theme_font_size_override("font_size", 13)
	card.add_theme_constant_override("h_separation", 8)
	card.pressed.connect(show_item.bind(item))
	card.gui_input.connect(_on_card_input.bind(item))
	%Cards.add_child(card)
	_cards[item] = card
	var stage: ModelStage = STAGE.instantiate()
	add_child(stage)
	card.icon = stage.take_picture(_create_model(item), 128)


## Двойной клик по карточке покупает сразу.
func _on_card_input(event: InputEvent, item: String) -> void:
	if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
		show_item(item)
		_buy()


func _buy() -> void:
	# Нажатие на недоступный товар до сервера не доходит, только звук отказа.
	if %BuyButton.disabled:
		%DenySound.play()
	elif _selected in VEHICLES:
		Rover.request_buy(_hero, _selected)
		%BuySound.play()
	else:
		waves.request_buy(_selected)


func _open_stages() -> void:
	_item_stage = _create_stage(%ItemView)
	_hero_stage = _create_stage(%HeroView)
	var model: Node3D = HERO_MODEL.instantiate()
	_hero_stage.show_figure(model, 1.95, 0.35)
	_hero_stage.is_spinning = false
	_doll = model.get_node(SKELETON)
	var aim := HeroAim.new()
	aim.name = "Aim"
	aim.weight = 1.0
	_doll.add_child(aim)
	HeroSkins.dress(_doll, _hero.look if _hero else GameSettings.get_look())
	var player: AnimationPlayer = model.get_node("AnimationPlayer")
	player.get_animation("Idlecombat").loop_mode = Animation.LOOP_LINEAR
	player.play("Idlecombat")


func _create_stage(view: SubViewportContainer) -> ModelStage:
	var stage: ModelStage = STAGE.instantiate()
	view.add_child(stage)
	# Модель крутят, протягивая по ней мышью.
	if view.gui_input.get_connections().is_empty():
		view.gui_input.connect(_on_view_input.bind(view))
	return stage


func _on_view_input(event: InputEvent, view: SubViewportContainer) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		(_item_stage if view == %ItemView else _hero_stage).drag(event.relative.x)


func _create_model(item: String) -> Node3D:
	if item in VEHICLES:
		var sample: Rover = _find_vehicle(item)
		if sample == null:
			return Node3D.new()
		# Значок снимаем с чистой копии модели из файла. Машина на карте для этого
		# не годится: её детали двигаются, прячутся и обрастают эффектами, и у
		# игроков значок иногда выходил снятым изнутри корпуса.
		var path: String = sample.get_node("Model").scene_file_path
		if path != "" and ResourceLoader.exists(path):
			var model: Node3D = (load(path) as PackedScene).instantiate()
			VehicleKit.dress(model)
			return model
		return _copy_look(sample.get_node("Model"))
	if item == "core":
		return _create_core_model()
	if item == "stand":
		return TowerLook.create(5)
	if item in CoreGuard.PRICES:
		return _create_guard_model(item)
	if item == "nuke":
		return _create_nuke_model()
	if item == "jetpack":
		return HeroGear.JETPACK.instantiate()
	var weapon: int = HeroGear.WEAPON_IDS.find(item)
	if weapon > 0:
		var gun: Node3D = HeroGear.WEAPONS[weapon].model.instantiate()
		Paints.apply(gun, Progress.get_paint(weapon))
		return gun
	# Для улучшения показываем детали ступени, которую можно купить.
	var next: int = mini(levels[item] + 1, HeroGear.PRICES[item].size())
	var parts: Node3D = HeroGear.PARTS.instantiate()
	for part: Node3D in parts.find_children("*", "MeshInstance3D", true, false):
		var place: Array = HeroGear.PLACES[String(part.name)]
		part.visible = place[0] == item and place[1] == next
	return parts


## Вышка второго уровня: с неё у базы появляется рубка.
func _create_core_model() -> Node3D:
	return TowerLook.create(2)


func _create_nuke_model() -> Node3D:
	var shell: Node3D = MortarShell.create()
	shell.set_physics_process(false)
	shell.set_script(null)
	shell.scale = Vector3.ONE * 1.6
	var holder := Node3D.new()
	holder.add_child(shell)
	return holder


func _create_guard_model(item: String) -> Node3D:
	var color := Color(0.3, 0.75, 1.0)
	if item == "guards":
		return CoreGuard.create_orb(color)
	if item.begins_with("train"):
		return _create_train_model(item)
	if item.begins_with("ally_"):
		return AllyUnit.create_sample(item)
	var model: Node3D = _create_core_model()
	var extra := MeshInstance3D.new()
	if item == "shield":
		var ball := SphereMesh.new()
		ball.radius = 6.5
		ball.height = 6.5
		ball.is_hemisphere = true
		extra.mesh = ball
	else:
		var ring := TorusMesh.new()
		ring.inner_radius = 6.0
		ring.outer_radius = 6.6
		extra.mesh = ring
		extra.position.y = 0.8
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.28 if item == "shield" else 0.9)
	extra.material_override = material
	model.add_child(extra)
	return model


## Значок поезда и его модулей: вагон из простых фигур и то, что на него ставят.
func _create_train_model(item: String) -> Node3D:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.2, 0.22, 0.25)
	metal.metallic = 0.7
	metal.roughness = 0.45
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(0.45, 0.85, 1.0, 0.85)
	var model := Node3D.new()
	# Каждая строка: фигура, материал, место, поворот вокруг x.
	var parts: Array[Array] = []
	var body := BoxMesh.new()
	body.size = Vector3(2.4, 2.0, 7.0)
	parts.append([body, metal, Vector3(0.0, 1.0, 0.0), 0.0])
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.16
	barrel.bottom_radius = 0.2
	barrel.height = 3.0
	var drum := CylinderMesh.new()
	drum.top_radius = 0.7
	drum.bottom_radius = 0.9
	drum.height = 0.7
	match item:
		"train_guns":
			for z: float in [-2.2, 0.0, 2.2]:
				parts.append([drum, metal, Vector3(0.0, 2.35, z), 0.0])
				parts.append([barrel, glow, Vector3(1.4, 2.5, z), 0.0])
		"train_ring", "train_field":
			var ring := TorusMesh.new()
			ring.inner_radius = 4.6 if item == "train_ring" else 3.2
			ring.outer_radius = 5.0 if item == "train_ring" else 4.4
			parts.append([ring, glow, Vector3(0.0, 0.4, 0.0), 0.0])
		"train_lance":
			var rail := BoxMesh.new()
			rail.size = Vector3(0.35, 0.35, 8.5)
			parts.append([drum, metal, Vector3(0.0, 2.35, 0.0), 0.0])
			parts.append([rail, glow, Vector3(0.0, 2.9, -1.5), 0.0])
		_:
			parts.append([drum, metal, Vector3(0.0, 2.35, 0.5), 0.0])
			parts.append([barrel, glow if item == "train_shot" else metal, Vector3(0.0, 2.7, -1.6), PI * 0.5])
	for part: Array in parts:
		var mesh := MeshInstance3D.new()
		mesh.mesh = part[0]
		mesh.material_override = part[1]
		mesh.position = part[2]
		mesh.rotation.x = part[3]
		model.add_child(mesh)
	# Бортовые стволы смотрят вбок.
	if item == "train_guns":
		for mesh: MeshInstance3D in model.get_children():
			if mesh.mesh == barrel:
				mesh.rotation.z = PI * 0.5
	return model


## Одевает куклу так, будто выбранный товар уже куплен.
func _dress_doll() -> void:
	var preview: Dictionary[String, int] = levels.duplicate()
	if _selected in preview:
		preview[_selected] = mini(preview[_selected] + 1, HeroGear.PRICES[_selected].size())
	HeroGear.wear(_doll, preview)
	var weapon: int = maxi(HeroGear.WEAPON_IDS.find(_selected), 0)
	var shown: WeaponData = HeroGear.WEAPONS[weapon if weapon > 0 else _owned[_index]].duplicate()
	shown.paint = Progress.get_paint(weapon if weapon > 0 else _owned[_index])
	HeroGear.hold(_doll, shown)


## Копия одних видимых деталей. Обычная копия узла тут не годится: внутри модели
## машины лежат созданные кодом столкновения, и на них копирование спотыкается.
func _copy_look(model: Node3D) -> Node3D:
	var copy := Node3D.new()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		# Место детали считаем по цепочке от самой модели, а не по миру: спрятанная машина
		# у вошедшего по сети стоит где попало, и значок выходил снятым в упор.
		var place := Transform3D.IDENTITY
		var node: Node3D = mesh
		var is_shown: bool = true
		while node != model and node != null:
			is_shown = is_shown and node.visible and not node.top_level
			place = node.transform * place
			node = node.get_parent() as Node3D
		if not is_shown or node == null:
			continue
		var part := MeshInstance3D.new()
		part.mesh = mesh.mesh
		part.material_override = mesh.material_override
		for i in mesh.get_surface_override_material_count():
			part.set_surface_override_material(i, mesh.get_surface_override_material(i))
		part.transform = place
		copy.add_child(part)
	return copy


## Любая машина этого вида на карте: с неё берём название, цену и вид.
func _find_vehicle(kind: String) -> Rover:
	for rover: Rover in get_tree().get_nodes_in_group("rovers"):
		if rover.get_kind() == kind:
			return rover
	return null


func _get_price(item: String) -> int:
	if item in VEHICLES:
		var stock: Array[Rover] = Rover.find_stock(get_tree(), item)
		return stock[0].price if stock else -1
	return HeroGear.get_price(item, _get_count(item))


func _get_count(item: String) -> int:
	if item in VEHICLES:
		return 0
	if item in CoreGuard.PRICES:
		return waves.get_own_core().guard.levels[item]
	if item in levels:
		return levels[item]
	if item == "nuke":
		return _nukes
	return int(HeroGear.WEAPON_IDS.find(item) in _owned)


func _get_title(item: String) -> String:
	if item in VEHICLES:
		var sample: Rover = _find_vehicle(item)
		return sample.title if sample else ""
	var weapon: int = HeroGear.WEAPON_IDS.find(item)
	return HeroGear.WEAPONS[weapon].title if weapon > 0 else TITLES.get(item, CoreGuard.TITLES.get(item, ""))


func _update_shop() -> void:
	if not %Shop.visible:
		return
	%ShopCredits.text = "Кредиты: %d" % waves.credits
	for item: String in ITEMS:
		if item not in _cards:
			continue
		var state: String = _get_state(item)
		_cards[item].text = "%s\n%s" % [_get_title(item), state if state else "%d кредитов" % _get_price(item)]
		_cards[item].set_pressed_no_signal(item == _selected)
	_dress_doll()
	%ItemTitle.text = _get_title(_selected)
	var weapon: int = HeroGear.WEAPON_IDS.find(_selected)
	%ItemHint.text = _start_big(HeroGear.WEAPONS[weapon].hint) if weapon > 0 else HINTS.get(_selected, VEHICLE_HINTS.get(_selected, CoreGuard.HINTS.get(_selected, "")))
	%Stats.visible = weapon > 0
	if weapon > 0:
		_show_stats(HeroGear.WEAPONS[weapon])
	var problem: String = _get_state(_selected)
	var price: int = _get_price(_selected)
	%BuyButton.disabled = problem != "" or waves.credits < price
	%BuyButton.text = _start_big(problem) if problem else "Купить: %d" % price


## Почему купить нельзя. Пустая строка — товар продаётся.
func _get_state(item: String) -> String:
	if item == "core":
		return "база цела" if waves.get_own_core().health.current >= waves.get_own_core().health.maximum else ""
	if item == "stand":
		if waves.get_own_core().guard.stand_ready:
			return "есть в запасе"
		return "вернётся с новой волной" if waves.will_refill_stand() else ""
	if item in VEHICLES:
		if _find_vehicle(item) == null:
			return "на этой карте нет"
		return "" if Rover.find_stock(get_tree(), item).any(func(rover: Rover) -> bool: return rover.is_for(_hero.team)) else "все машины куплены"
	if not Progress.is_weapon_open(item):
		return "с %d уровня" % Progress.WEAPON_LEVELS[item]
	# Модули ставят на купленный поезд.
	if item.begins_with("train_") and waves.get_own_core().guard.levels.train == 0:
		return "сначала бронепоезд"
	if item == "ally_power" and not ["ally_drone", "ally_tank", "ally_heli", "ally_medic"].any(func(unit: String) -> bool: return waves.get_own_core().guard.levels[unit] > 0):
		return "сначала купи бойца"
	if HeroGear.get_price(item, _get_count(item)) >= 0:
		return ""
	var weapon: int = HeroGear.WEAPON_IDS.find(item)
	return "куплено, клавиша %s" % HeroGear.get_key(weapon) if weapon > 0 else "куплено всё"


func _start_big(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func _show_stats(weapon: WeaponData) -> void:
	%DamageBar.value = weapon.damage * weapon.pellets * weapon.burst / 14.0
	%SpeedBar.value = weapon.get_rate() / 14.0
	%AccuracyBar.value = 1.0 - weapon.spread / 8.0
	%PierceBar.value = weapon.pierce / 6.0


func _update_bar() -> void:
	%Weapons.offset_top = -164.0 if HudLayout.is_full else -72.0
	%Weapons.offset_bottom = -44.0 if HudLayout.is_full else -18.0
	if not HudLayout.is_full:
		_show_short_bar()
		return
	var parts: PackedStringArray = []
	for i in _owned:
		var text: String = "%s %s" % [HeroGear.get_key(i), HeroGear.WEAPONS[i].title] if _owned.size() < 5 or i == _owned[_index] else HeroGear.get_key(i)
		parts.append("[b][color=#ffffff]%s[/color][/b]" % text if i == _owned[_index] else "[color=#9a9a9e]%s[/color]" % text)
	var kind_name: String = MortarShell.KIND_NAMES[grenade_kind]
	var grenade: String = "[color=#ffffff]G Граната: %s[/color]" % kind_name if _grenade_time <= 0.0 else "[color=#77777b]G Граната: %s %d[/color]" % [kind_name, ceili(_grenade_time)]
	grenade += "  [color=#77777b]Alt+G — вид[/color]"
	if _nukes > 0:
		grenade += "     [color=#ffffff]N Ядерный заряд: %d[/color]" % _nukes if _nuke_time <= 0.0 else "     [color=#77777b]N Ядерный заряд: %d · %d с[/color]" % [_nukes, ceili(_nuke_time)]
	var is_ready: bool = _hero.abilities.cooldown <= 0.0
	var ability: String = "[color=%s]Q %s[/color]" % ["#ffffff" if is_ready else "#77777b", _hero.abilities.get_status()]
	var points: int = waves.get_free_points(_hero)
	var skills: String = "[color=%s]T Прокачка%s[/color]" % ["#ffffff" if points > 0 else "#c8c8cc", " (%d)" % points if points > 0 else ""]
	if _hero.blade.is_held():
		%Weapons.text = "[right]%s\n%s     %s\n[color=#c8c8cc]ЛКМ серия   ПКМ блок   R бросок   Shift+ЛКМ рывок   ПКМ+ЛКМ волна[/color]\n%s     [color=#c8c8cc]B Магазин[/color][/right]" % ["   ".join(parts), ability, grenade, skills]
	else:
		%Weapons.text = "[right]%s\n%s     %s\n[color=#c8c8cc]R Перезарядка     F Верстак[/color]\n%s     [color=#c8c8cc]B Магазин[/color][/right]" % ["   ".join(parts), ability, grenade, skills]


## Ширина надписей об оружии: по ней экран боя растягивает подложку.
func get_bar_width() -> float:
	return %Weapons.get_content_width()


## Короткая строка: чем стреляем, готовы ли способность и граната.
func _show_short_bar() -> void:
	const READY: String = "#e6e6e8"
	const WAITS: String = "#77777b"
	var ability: String = _hero.abilities.get_status()
	var points: int = waves.get_free_points(_hero)
	var lines: PackedStringArray = ["[color=%s]%s[/color]" % [READY if _hero.abilities.cooldown <= 0.0 else WAITS, ability]]
	lines.append("[color=%s]Граната: %s%s[/color]" % ([READY, MortarShell.KIND_NAMES[grenade_kind], ""] if _grenade_time <= 0.0 else [WAITS, MortarShell.KIND_NAMES[grenade_kind], " %d" % ceili(_grenade_time)]))
	if _nukes > 0:
		# Пока заряд перезаряжается, вместо белой строки серая с отсчётом секунд.
		lines.append("[color=#ffffff]N Ядерный заряд: %d[/color]" % _nukes if _nuke_time <= 0.0 else "[color=%s]N Ядерный заряд: %d · %d с[/color]" % [WAITS, _nukes, ceili(_nuke_time)])
	if points > 0:
		lines.append("[color=#ffffff]Очки: %d[/color]" % points)
	%Weapons.text = "[right][b][color=#ffffff]%s[/color][/b]\n[font_size=15]%s[/font_size][/right]" % [HeroGear.WEAPONS[_owned[_index]].title, "  ·  ".join(lines)]
