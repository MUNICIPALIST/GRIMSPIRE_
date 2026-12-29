class_name Aircraft
extends WarMachine
## Воздушные враги из набора `air_kit.glb`: «Оса», «Коршун» и «Скат».
## Модели делает deploy/air/air.py (Blender), броню рисует carrier_metal.gdshader.
## Различия — в настройках сцен: какая деталь набора, пикирует ли, что крутится.

const KIT_PATH: String = "res://assets/models/monsters/air_kit.glb"
## С какой скоростью меняется высота при пикировании, метров в секунду.
const DIVE_SPEED: float = 11.0

@export_group("Самолёт")
## Имя детали в наборе.
@export var part: String = "Wasp"
## Детали, которые крутятся вокруг вертикали (винты).
@export var fans: Array[String] = []
## Где горят двигатели, относительно модели.
@export var jets: Array[Vector3] = []
@export var jet_size: float = 0.5
## Пикирует на цель: рядом с ней снижается до этой высоты. 0 — не пикирует.
@export var dive_height: float = 0.0
@export var dive_range: float = 18.0
## Насколько кренится в повороте.
@export var bank: float = 0.6

var _body: Node3D
var _fans: Array[Node3D] = []
var _flames: Array[JetFlame] = []
var _cruise: float = 0.0
var _roll: float = 0.0


func _ready() -> void:
	_cruise = hover_height
	super()


func _add_parts(shown: Node3D) -> void:
	_body = Node3D.new()
	_body.name = "Swing"
	shown.add_child(_body)
	if Network.mode == Network.Mode.SERVER:
		return
	var kit: Node = (load(_get_kit()) as PackedScene).instantiate()
	_take(kit, part, _body)
	for fan_name: String in fans:
		var source: Node3D = kit.get_node_or_null(fan_name) as Node3D
		if source == null:
			continue
		var fan := Node3D.new()
		fan.position = source.position
		_body.add_child(fan)
		_take(kit, fan_name, fan)
		_fans.append(fan)
	kit.free()
	for place: Vector3 in jets:
		var flame: JetFlame = JetFlame.create(jet_size * 0.4, jet_size * 3.0, RED_GLOW.lerp(Color(1.0, 0.6, 0.2), 0.5))
		_body.add_child(flame)
		flame.position = place
		_flames.append(flame)


## Из какого набора деталь.
func _get_kit() -> String:
	return KIT_PATH


func _take(kit: Node, part_name: String, parent: Node3D) -> void:
	var source: MeshInstance3D = kit.get_node_or_null(part_name) as MeshInstance3D
	if source == null or source.mesh == null:
		return
	var looks: Dictionary = Carrier._get_looks()
	var mesh := MeshInstance3D.new()
	mesh.mesh = source.mesh
	for i in mesh.mesh.get_surface_count():
		var look: Material = mesh.mesh.surface_get_material(i)
		mesh.set_surface_override_material(i, looks.get(look.resource_name if look else "", looks["plate"]))
	parent.add_child(mesh)


func _physics_process(delta: float) -> void:
	if dive_height > 0.0 and Network.is_host() and state != State.DEAD:
		hover_height = move_toward(hover_height, dive_height if _is_near_prey() else _cruise, DIVE_SPEED * delta)
	super(delta)


## Цель рядом: пора снижаться.
func _is_near_prey() -> bool:
	var prey: Node3D = _target if is_instance_valid(_target) else goal
	if prey == null or not is_instance_valid(prey):
		return false
	return ((prey.global_position - global_position) * Vector3(1, 0, 1)).length() < dive_range


func _move_parts(delta: float, speed: float, turned: float) -> void:
	if _body == null:
		return
	# Крен в повороте и от сноса вбок, наклон носа на скорости и в пике.
	var side: float = velocity.dot(_visual.global_basis.x.normalized())
	var lean: float = clampf(-turned / maxf(delta, 0.001) * 0.35 - side * 0.03, -1.0, 1.0) * bank
	_roll = lerpf(_roll, lean, minf(delta * 4.0, 1.0))
	# В висении машину покачивает и водит носом, на скорости она идёт ровно.
	var calm: float = 1.0 - clampf(absf(speed) / 7.0, 0.0, 1.0)
	_body.rotation.z = _roll + sin(_age * 1.7) * 0.06 * calm
	_body.rotation.y = sin(_age * 0.9) * 0.08 * calm
	_body.position = Vector3(sin(_age * 0.7) * 0.2, sin(_age * 1.9) * 0.12, 0.0) * calm
	_body.rotation.x = lerpf(_body.rotation.x, clampf(-speed * 0.02, -0.25, 0.1) + clampf(velocity.y * 0.06, -0.6, 0.3), minf(delta * 3.0, 1.0))
	for fan: Node3D in _fans:
		fan.rotate_y((22.0 + absf(speed) * 1.6) * delta)
	for flame: JetFlame in _flames:
		flame.set_power(clampf(0.45 + absf(speed) * 0.08, 0.0, 1.0))
