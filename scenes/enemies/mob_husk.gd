class_name MobHusk
extends Node3D
## Остов обычного врага: модель падает на землю, чернеет и лежит, потом уходит в землю.
## Только вид, у каждого игрока свой: пройти и прострелить его можно.
## У боссов свой остов — BossHusk.

const LIFE: float = 45.0
## Больше остовов на поле не держим: каждый рисуется дважды (сам и копоть).
const LIMIT: int = 26
const FALL_TIME: float = 0.42
const SHADER: Shader = preload("res://scenes/enemies/husk.gdshader")

## Копоть одна на всех: остывшая, без тлеющих трещин.
static var _soot: ShaderMaterial

var _is_leaving: bool = false


## Остаются ли остовы: на сервере, «Тостере» и при малом числе мелочей — нет.
static func is_shown() -> bool:
	return Network.mode != Network.Mode.SERVER and not Toaster.is_on and Graphics.values.detail >= 1


## Забирает модель у врага и роняет её на землю. size — рост врага в метрах.
## tips_over: тело ещё стоит и должно завалиться; иначе оно уже лежит.
static func leave(model: Node3D, parent: Node, size: float, tips_over: bool) -> void:
	if not is_shown() or not is_instance_valid(model) or not model.is_inside_tree():
		return
	var husk := MobHusk.new()
	husk.add_to_group("mob_husks")
	parent.add_child(husk)
	husk.global_position = model.global_position
	husk.reset_physics_interpolation()
	model.reparent(husk, true)
	husk._dress(model)
	husk._fall(model, size, tips_over)
	var all: Array[Node] = parent.get_tree().get_nodes_in_group("mob_husks")
	for i in maxi(all.size() - LIMIT, 0):
		all[i].fade()


func _dress(model: Node3D) -> void:
	if _soot == null:
		_soot = ShaderMaterial.new()
		_soot.shader = SHADER
		_soot.set_shader_parameter("heat", 0.12)
	for node: Node in model.find_children("*", "", true, false):
		if node is AnimationPlayer:
			node.pause()
			node.active = false
		elif node is AnimationTree:
			node.active = false
		elif node is GPUParticles3D or node is Light3D or node is AudioStreamPlayer3D or node is JetFlame or node is CollisionObject3D:
			node.queue_free()
		elif node is MeshInstance3D:
			node.material_overlay = _soot
			# Мелкие остовы тени не отбрасывают: их много.
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 110.0


## Валится на бок или вперёд и ложится на землю под собой.
func _fall(model: Node3D, size: float, tips_over: bool) -> void:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.0, global_position + Vector3.DOWN * 200.0, 1)
	if not tips_over:
		# Уже лежит. Если модель осталась выше земли (у летающих она поднята), опускаем.
		var low: float = INF
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh and mesh.is_visible_in_tree() and not _is_leaving_tree(mesh, model):
				var box: AABB = mesh.global_transform * mesh.get_aabb()
				low = minf(low, box.position.y)
		var floor_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
		var floor_y: float = floor_hit.position.y if floor_hit else 0.0
		var wait: Tween = create_tween()
		if low < INF and low - floor_y > 0.4:
			wait.tween_property(self, "position:y", position.y - (low - floor_y), 0.25).set_ease(Tween.EASE_IN)
		wait.tween_interval(LIFE)
		wait.tween_callback(fade)
		return
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	var ground: float = hit.position.y if hit else global_position.y
	var drop: float = ground - global_position.y
	var turn: Vector3 = [Vector3(1.35, 0.0, 0.0), Vector3(0.0, 0.0, 1.4), Vector3(0.0, 0.0, -1.4), Vector3(-1.3, 0.0, 0.25)].pick_random()
	var from: Transform3D = model.transform
	var lying := Transform3D(from.basis * Basis.from_euler(turn), from.origin + Vector3.UP * (drop + size * 0.16))
	var time: float = FALL_TIME + sqrt(maxf(-drop, 0.0)) * 0.12
	var tween: Tween = create_tween()
	tween.tween_method(func(part: float) -> void:
		if is_instance_valid(model):
			model.transform = from.interpolate_with(lying, part), 0.0, 1.0, time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_interval(LIFE)
	tween.tween_callback(fade)


## Деталь или её родитель уже удаляются (пламя двигателя): в размер остова не входят.
static func _is_leaving_tree(node: Node, top: Node) -> bool:
	while node and node != top:
		if node.is_queued_for_deletion():
			return true
		node = node.get_parent()
	return false


## Остов уходит в землю и пропадает.
func fade() -> void:
	if _is_leaving:
		return
	_is_leaving = true
	var tween: Tween = create_tween()
	tween.tween_property(self, "position:y", -3.0, 3.0).as_relative().set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
