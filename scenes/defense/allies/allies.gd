class_name Allies
extends Node3D
## Свой отряд в обороне: летающие турели, танки, вертолёты и ремонтные дроны.
## Покупают их в магазине, раздел «Отряд», ступени хранит CoreGuard. Бойцы думают
## сами, а команда отдаёт приказ: в атаку, к базе или за мной (Y, U, I).
## Решает тот, кто ведёт бой, остальным десять раз в секунду уходит, кто где.

signal changed

enum Order { ATTACK, DEFEND, FOLLOW }

const GROUP: StringName = &"ally_squad"
const POWER_STEP: float = 0.45
const HEALTH_STEP: float = 0.4
const SEND_TIME: float = 0.1
## Место в одном пакете на бойца: вид, номер и всё из AllyUnit.pack.
const PACK: int = 10
## Как далеко от точки сбора отряд гонится за врагом.
const LEASH: Dictionary[Order, float] = {Order.ATTACK: 160.0, Order.DEFEND: 75.0, Order.FOLLOW: 48.0}
const ITEMS: Dictionary[AllyUnit.Kind, String] = {
	AllyUnit.Kind.DRONE: "ally_drone", AllyUnit.Kind.TANK: "ally_tank",
	AllyUnit.Kind.HELI: "ally_heli", AllyUnit.Kind.MEDIC: "ally_medic",
}
const KEYS: Array[String] = ["order_attack", "order_defend", "order_gather"]
## Командир зовёт отряд не к себе, а туда, куда показывает мышь.
const TO_CURSOR: String = "Отряд идёт к точке"
const NEWS: Array[String] = ["Отряд идёт в атаку", "Отряд защищает базу", "Отряд собирается"]

var core: Structure
var units: Array[AllyUnit] = []
var levels: Dictionary[String, int] = {"ally_drone": 0, "ally_tank": 0, "ally_heli": 0, "ally_medic": 0, "ally_power": 0}
var order: Order = Order.DEFEND

## Куда собраться и за кем идти.
var _place := Vector3.ZERO
var _leader: Player
var _send_wait: float = 0.0
var _train_wait: float = 0.0


func _init(home: Structure) -> void:
	name = "Allies"
	core = home


func _ready() -> void:
	add_to_group(GROUP)
	var panel := AllyPanel.new()
	panel.squad = self
	add_child(panel)


static func find(tree: SceneTree) -> Allies:
	return tree.get_first_node_in_group(GROUP) as Allies if tree else null


## Новая ступень товара: у всех сразу, зовёт CoreGuard.
func set_part(item: String, level: int) -> void:
	if not levels.has(item):
		return
	levels[item] = level
	if item == "ally_power":
		for unit: AllyUnit in units:
			unit.train()
	else:
		var kind: AllyUnit.Kind = ITEMS.find_key(item)
		var own: Array[AllyUnit] = units.filter(func(unit: AllyUnit) -> bool: return unit.kind == kind)
		while own.size() > level:
			var extra: AllyUnit = own.pop_back()
			units.erase(extra)
			extra.queue_free()
		while own.size() < level:
			var fresh: AllyUnit = _create(kind)
			fresh.squad = self
			fresh.index = own.size()
			fresh.name = "%s%d" % [item, own.size()]
			own.append(fresh)
			units.append(fresh)
			add_child(fresh)
			fresh.train()
	if units.is_empty():
		order = Order.DEFEND
	changed.emit()


static func _create(kind: AllyUnit.Kind) -> AllyUnit:
	match kind:
		AllyUnit.Kind.TANK:
			return AllyTank.new()
		AllyUnit.Kind.HELI:
			return AllyHeli.new()
		AllyUnit.Kind.MEDIC:
			return AllyMedic.new()
	return AllyDrone.new()


# --- Приказы ---

func _unhandled_input(event: InputEvent) -> void:
	if units.is_empty() or not event is InputEventKey or event.is_echo():
		return
	var commander: Commander = get_tree().get_first_node_in_group("commander") as Commander
	if commander == null or not commander.is_controlled():
		return
	for i in KEYS.size():
		if event.is_action_pressed(KEYS[i]):
			var hero: Player = Player.find_local(get_tree())
			var is_above: bool = commander.mode == Commander.Mode.COMMAND
			if hero == null:
				return
			_ask_order.rpc_id(1, i, commander.get_pointed_place() if is_above else hero.global_position, not is_above)
			get_tree().call_group("player_ui", "show_news", TO_CURSOR if is_above and i == Order.FOLLOW else NEWS[i])
			get_viewport().set_input_as_handled()


@rpc("any_peer", "call_local", "reliable")
func _ask_order(value: int, place: Vector3, is_following: bool) -> void:
	if not Network.is_host() or value < 0 or value > Order.FOLLOW or not place.is_finite():
		return
	var peer: int = multiplayer.get_remote_sender_id() if Network.is_online() else 1
	var leader: Player = null
	for hero: Player in get_tree().get_nodes_in_group("player"):
		if hero.peer_id == peer:
			leader = hero
	if leader == null:
		return
	_leader = leader if is_following else null
	_place = place.limit_length(Network.get_map_radius())
	_set_order.rpc(value)


@rpc("authority", "call_local", "reliable")
func _set_order(value: int) -> void:
	order = value as Order
	changed.emit()


## Вокруг чего держится отряд.
func get_anchor() -> Vector3:
	if order != Order.FOLLOW:
		return core.global_position
	if is_instance_valid(_leader) and _leader.health.is_alive():
		_place = _leader.global_position
	return _place


func get_leash() -> float:
	return LEASH[order]


## Как широко летуны кружат вокруг точки сбора, пока врагов нет.
func get_guard_ring() -> float:
	return 7.0 if order == Order.FOLLOW else core.radius + 13.0


## Место танка без дела: у базы — каждый со своей стороны, в походе — за спиной.
func get_ground_post(unit: AllyUnit) -> Vector3:
	var turn: float = TAU * (unit.index * 0.5 + 0.13)
	var way := Vector3(cos(turn), 0.0, sin(turn))
	return get_anchor() + way * (8.0 if order == Order.FOLLOW else core.radius + 13.0)


## Другой ремонтник уже занят этим раненым.
func is_treated(node: Node3D, by: AllyUnit) -> bool:
	return units.any(func(unit: AllyUnit) -> bool: return unit != by and unit is AllyMedic and unit.get_patient() == node)


# --- Каждый шаг ---

func _physics_process(delta: float) -> void:
	if units.is_empty():
		return
	# Исследования базы помогают и отряду.
	_train_wait -= delta
	if _train_wait <= 0.0:
		_train_wait = 1.0
		for unit: AllyUnit in units:
			unit.train()
	if Network.is_host():
		for unit: AllyUnit in units:
			unit.think(delta)
		_send_wait -= delta
		if _send_wait <= 0.0 and Network.is_online():
			_send_wait = SEND_TIME
			_send()
	else:
		for unit: AllyUnit in units:
			unit.return_time = maxf(unit.return_time - delta, 0.0)
			unit.follow(delta)
	for unit: AllyUnit in units:
		unit.show_pose(delta)


func _send() -> void:
	var data := PackedFloat32Array()
	for unit: AllyUnit in units:
		data.append(unit.kind)
		data.append(unit.index)
		data.append_array(unit.pack())
	_receive.rpc(data, order)


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive(data: PackedFloat32Array, value: int) -> void:
	order = value as Order
	for i in data.size() / PACK:
		var unit: AllyUnit = _find(int(data[i * PACK]), int(data[i * PACK + 1]))
		if unit:
			unit.unpack(data.slice(i * PACK + 2, (i + 1) * PACK))


func _find(kind: int, index: int) -> AllyUnit:
	for unit: AllyUnit in units:
		if unit.kind == kind and unit.index == index:
			return unit
	return null


# --- Выстрелы ---

## target нужен только ракетам: они гонятся за врагом у каждого игрока.
func send_shot(unit: AllyUnit, points: PackedVector3Array, target: Robot = null) -> void:
	if target:
		_show_volley.rpc(unit.index, points[0], get_path_to(target))
	elif points.size() > 1:
		_show_shell.rpc(unit.kind, unit.index, points)
	else:
		_show_shot.rpc(unit.kind, unit.index, points)


@rpc("authority", "call_local", "unreliable")
func _show_shot(kind: int, index: int, points: PackedVector3Array) -> void:
	var unit: AllyUnit = _find(kind, index)
	if unit and Network.mode != Network.Mode.SERVER:
		unit.show_shot(points)


## Снаряд ранит тот, кто ведёт бой: поэтому он летит и на сервере.
@rpc("authority", "call_local", "reliable")
func _show_shell(kind: int, index: int, points: PackedVector3Array) -> void:
	var unit: AllyUnit = _find(kind, index)
	if unit:
		unit.show_shot(points)


@rpc("authority", "call_local", "reliable")
func _show_volley(index: int, point: Vector3, target: NodePath) -> void:
	var unit := _find(AllyUnit.Kind.HELI, index) as AllyHeli
	if unit:
		unit.show_volley(point, get_node_or_null(target) as Robot)
