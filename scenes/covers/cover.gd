class_name Cover
extends StaticBody3D
## Разрушаемое укрытие. Сначала трескается и теряет куски, потом рассыпается.
## Перед новой волной встаёт на место. Прочность считает сервер.

const BREAK_SOUND: AudioStream = preload("res://assets/audio/cover_break.wav")
const CRACKS: Shader = preload("res://scenes/covers/cracks.gdshader")
## Сколько времени обломанное укрытие «вырастает» заново.
const RISE_TIME: float = 0.6

## Сколько урона выдерживает. Ноль — не ломается.
@export var toughness: int = 60
## Высота середины и размер: откуда летят обломки.
@export var middle: float = 0.6
@export var chunk_size: float = 1.2
@export var color := Color(0.62, 0.66, 0.72)

## 0 — целое, 1 — треснуло, 2 — рассыпалось.
var stage: int = 0
var _left: float
var _cracks: ShaderMaterial
var _wreck: Wreckage
var _exact: Array[StaticBody3D] = []

static var _faces: Dictionary[Mesh, Shape3D] = {}

@onready var _model: Node3D = $Model


func _ready() -> void:
	_left = toughness
	if Network.is_host():
		_wait_for_waves.call_deferred()
	if Network.mode != Network.Mode.SERVER:
		_add_exact()


## Пули встречают саму модель: в амбразуру дота можно стрелять.
func _add_exact() -> void:
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if not _faces.has(mesh.mesh):
			_faces[mesh.mesh] = mesh.mesh.create_trimesh_shape()
		_exact.append(Team.add_exact(self, _faces[mesh.mesh], global_transform.affine_inverse() * mesh.global_transform))


## Менеджер волн появляется в уровне позже укрытий.
func _wait_for_waves() -> void:
	if is_inside_tree():
		var waves: Node = get_tree().get_first_node_in_group("wave_manager")
		if waves:
			waves.wave_started.connect(_restore.unbind(2))


func take_damage(amount: int) -> void:
	if not Network.is_host():
		_ask_damage.rpc_id(1, amount)
		return
	if toughness <= 0 or stage == 2:
		return
	_left -= amount
	var now: int = 2 if _left <= 0.0 else 1 if _left <= toughness * 0.5 else 0
	if now != stage:
		set_stage.rpc(now)


@rpc("any_peer", "call_remote", "reliable")
func _ask_damage(amount: int) -> void:
	if Network.is_host() and HitGuard.find_shooter(self):
		take_damage(clampi(amount, 0, 200))


## Взрыв ломает все укрытия рядом. Вошедший по сети просит об этом сервер.
static func hurt_all(tree: SceneTree, point: Vector3, radius: float, damage: int) -> void:
	Blast.note(point)
	if Network.is_host():
		tree.call_group("map_ruin", "hurt_at", point, radius, damage)
	else:
		tree.call_group("map_ruin", "chip_at", point, radius, damage)
	for cover: Node in tree.get_nodes_in_group("covers"):
		if cover is Cover and cover.global_position.distance_to(point) < radius + 1.2:
			cover.take_damage(damage)


func _restore() -> void:
	if stage == 0:
		return
	# Не вырастаем сквозь того, кто стоит на этом месте.
	for node: Node3D in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("enemies"):
		if node.global_position.distance_to(global_position) < 3.0:
			return
	_left = toughness
	set_stage.rpc(0)


@rpc("authority", "call_local", "reliable")
func set_stage(value: int) -> void:
	var was: int = stage
	stage = value
	for shape: Node in get_children():
		if shape is CollisionShape3D:
			shape.set_deferred("disabled", stage == 2)
	for body: StaticBody3D in _exact:
		body.collision_layer = 0 if stage == 2 else Team.EXACT_LAYER
	if stage == 2:
		remove_from_group("covers")
	elif not is_in_group("covers"):
		add_to_group("covers")
	if Network.mode == Network.Mode.SERVER:
		return
	if stage > was:
		_throw_chunks(stage)
	_model.visible = stage < 2
	_show_cracks(stage == 1)
	if stage == 0 and was == 2:
		if is_instance_valid(_wreck):
			_wreck.queue_free()
		var tween: Tween = create_tween()
		tween.tween_property(_model, "position:y", 0.0, RISE_TIME).from(-2.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _throw_chunks(power: int) -> void:
	var center: Vector3 = global_position + Vector3.UP * middle
	Debris.throw_plates(get_parent(), center, 4, chunk_size * (1.0 if power == 1 else 1.4), color, Vector3.UP * 1.5)
	if power == 2:
		_leave_wreck(center)
	var sound := AudioStreamPlayer3D.new()
	sound.stream = BREAK_SOUND
	sound.bus = &"SFX"
	sound.pitch_scale = randf_range(0.85, 1.1) * (1.25 if power == 1 else 1.0)
	sound.volume_db = -2.0
	sound.unit_size = 8.0
	add_child(sound)
	sound.play()
	sound.finished.connect(sound.queue_free)


## Укрытие рассыпается на куски того же цвета. К новой волне их уже нет.
func _leave_wreck(center: Vector3) -> void:
	var parts: Array[AABB] = []
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		var count := Vector3i((box.size / 1.5).ceil()).clamp(Vector3i.ONE, Vector3i(4, 2, 4))
		var step: Vector3 = box.size / Vector3(count)
		for x in count.x:
			for y in count.y:
				for z in count.z:
					parts.append(AABB(box.position + step * Vector3(x, y, z), step))
	_wreck = Wreckage.drop(get_parent(), parts, global_transform, Wreckage.make_look(Wreckage.Kind.CONCRETE, color), Blast.get_recent(center, 12.0), func(_point: Vector3) -> float: return global_position.y, 60)
	if _wreck:
		_wreck.fade_after(40.0)


func _show_cracks(value: bool) -> void:
	if value and _cracks == null:
		_cracks = ShaderMaterial.new()
		_cracks.shader = CRACKS
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = _cracks if value else null
