class_name TowerPad
extends Marker3D
## Башня вместе с основанием. Появляется там, где её поставил командир.
## Создаёт и убирает её DefenseWaves, сразу у всех игроков.

## Не preload: сцены ссылаются друг на друга по кругу, и он иногда даёт пустую.
const TURRET: String = "res://scenes/defense/turret.tscn"
const WRECK: String = "res://scenes/enemies/robot_wreck.tscn"
## Высота основания: роботы на него не заходят.
const HEIGHT: float = 0.4

## Как часто башня проверяет, есть ли под ней опора, в секундах.
const SUPPORT_TIME: float = 0.4
## Опора — карта: и точные модели, и короба.
const SUPPORT_LAYERS: int = 1 | 32
const GRAVITY: float = 22.0

## Номер башни, одинаковый у сервера и всех игроков.
var id: int = 0
## Пусто, если башню уже убрали и остались только обломки.
var turret: Turret

var _support_wait: float = SUPPORT_TIME
var _fall_speed: float = 0.0
var _floor: float = 0.0


func _ready() -> void:
	add_to_group("tower_pads")


## Ящик или стену под башней могли разрушить: тогда она падает на то, что ниже.
func _physics_process(delta: float) -> void:
	if turret == null or turret.is_mounted or turret.is_fixed:
		return
	if _fall_speed == 0.0:
		_support_wait -= delta
		if _support_wait > 0.0:
			return
		_support_wait = SUPPORT_TIME
		_floor = _find_floor()
		if global_position.y - _floor < 0.15:
			return
	_fall_speed += GRAVITY * delta
	global_position.y = maxf(global_position.y - _fall_speed * delta, _floor)
	if global_position.y > _floor:
		return
	var power: float = clampf(_fall_speed / 12.0, 0.2, 1.0)
	_fall_speed = 0.0
	CameraShake.add(get_viewport().get_camera_3d(), global_position, power)
	if Network.mode != Network.Mode.SERVER:
		Impact.burst(get_tree(), global_position + Vector3.UP * 0.2, Vector3.UP, 2.0)
	if Network.is_host():
		get_tree().call_group("navigation_area", "rebuild")


## Высота опоры под башней. Нет опоры — башня остаётся на месте.
func _find_floor() -> float:
	var from: Vector3 = global_position + Vector3.UP * 0.3
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, SUPPORT_LAYERS)
	var own: Array[RID] = [turret.get_rid()]
	if has_node("Body"):
		own.append(($Body as CollisionObject3D).get_rid())
	for body: Node in turret.find_children("*", "CollisionObject3D", true, false):
		own.append((body as CollisionObject3D).get_rid())
	query.exclude = own
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else global_position.y


func build(kind: Turret.Kind, team: int = Team.BLUE) -> Turret:
	turret = load(TURRET).instantiate()
	turret.name = "Turret"
	turret.kind = kind
	turret.team = team
	turret.spent = Turret.COSTS[kind]
	turret.position.y = HEIGHT
	add_child(turret)
	return turret


## is_destroyed: башню сломали роботы, а не продал командир.
func remove(is_destroyed: bool) -> void:
	remove_from_group("tower_pads")
	turret.queue_free()
	turret = null
	$Body.queue_free()
	$Base.hide()
	if not is_destroyed:
		queue_free()
		return
	var wreck: Node3D = (load(WRECK) as PackedScene).instantiate()
	wreck.position.y = HEIGHT
	add_child(wreck)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.6)
	# Обломкам нужно время разлететься.
	await get_tree().create_timer(4.0, false).timeout
	queue_free()
