class_name BossHusk
extends Node3D
## Остов погибшего босса: обгоревшая модель лежит на поле, дымит и тлеет.
## Вид у каждого игрока свой. Враги тушу обходят (block), герой и пули проходят.

const LIFE: float = 150.0
const LIMIT: int = 4
## Больше коробов на один остов не ставим.
const BODY_LIMIT: int = 40
const COOL_TIME: float = 35.0
const SHADER: Shader = preload("res://scenes/enemies/husk.gdshader")

var _soot: ShaderMaterial
var _light: OmniLight3D
var _is_leaving: bool = false


## Забирает модель у босса и кладёт её в уровень как есть, в той же позе.
static func leave(model: Node3D, parent: Node, size: float) -> void:
	if Network.mode == Network.Mode.SERVER or Toaster.is_on or not is_instance_valid(model):
		return
	var husk := BossHusk.new()
	husk.add_to_group("boss_husks")
	parent.add_child(husk)
	model.reparent(husk, true)
	husk._dress(model, size)
	var all: Array[Node] = parent.get_tree().get_nodes_in_group("boss_husks")
	for i in maxi(all.size() - LIMIT, 0):
		all[i].fade()


## Место остова для врагов: невидимый столб на слое 6, который входит в карту
## проходов. Ставит тот, кто ведёт бой: моделей на сервере нет, а обходить тушу надо.
static func block(parent: Node, point: Vector3, radius: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 32
	body.collision_mask = 0
	body.add_to_group("navigation_source")
	var shape := CollisionShape3D.new()
	var form := CylinderShape3D.new()
	form.radius = radius
	form.height = 4.0
	shape.shape = form
	shape.position.y = 2.0
	body.add_child(shape)
	parent.add_child(body)
	body.global_position = point
	parent.get_tree().call_group("navigation_area", "rebuild_later")
	var timer: SceneTreeTimer = parent.get_tree().create_timer(LIFE, false)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(body):
			body.queue_free()
			body.get_tree().call_group("navigation_area", "rebuild_later"))


func _dress(model: Node3D, size: float) -> void:
	_soot = ShaderMaterial.new()
	_soot.shader = SHADER
	_soot.set_shader_parameter("burnt", 0.36)
	for node: Node in model.find_children("*", "", true, false):
		if node is AnimationPlayer:
			node.pause()
		elif node is AnimationTree:
			node.active = false
		elif node is GPUParticles3D or node is Light3D or node is AudioStreamPlayer3D or node is JetFlame:
			node.queue_free()
		elif node is MeshInstance3D:
			# Светящиеся детали гаснут, броня покрывается копотью.
			node.material_overlay = _soot
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_body(model)
	var middle: Vector3 = model.global_position
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.45, 0.15)
	_light.omni_range = 9.0 * size
	_light.light_energy = 4.0
	_light.shadow_enabled = false
	add_child(_light)
	_light.global_position = middle + Vector3.UP * 2.0 * size
	for i in 3:
		var spot := Node3D.new()
		add_child(spot)
		spot.global_position = middle + Vector3(randf_range(-2.2, 2.2), randf_range(0.8, 2.2), randf_range(-2.2, 2.2)) * size
		MobSmoke.attach(spot, 0.0, 2.2 * size)
		var smoke := spot.get_node("Smoke") as GPUParticles3D
		smoke.visibility_range_end = 220.0
		smoke.lifetime = 3.2
		smoke.amount = 14
	var tween: Tween = create_tween()
	tween.tween_method(_cool, 1.0, 0.0, COOL_TIME)
	tween.tween_interval(LIFE - COOL_TIME)
	tween.tween_callback(fade)


## Остов твёрдый для героя: короб на каждую крупную деталь, как она легла.
## Врагам место закрывает block, пули остов пролетают.
func _add_body(model: Node3D) -> void:
	add_solid(self, model)


## То же для любого лежащего остова: тело кладётся в holder и пропадает вместе с ним.
static func add_solid(holder: Node, model: Node3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	holder.add_child(body)
	body.top_level = true
	body.global_transform = Transform3D.IDENTITY
	var count: int = 0
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree() or count >= BODY_LIMIT:
			continue
		var box: AABB = mesh.get_aabb()
		var frame: Transform3D = mesh.global_transform
		var size: Vector3 = box.size * frame.basis.get_scale()
		# Мелочь и тонкие пластины не мешают ходить.
		if size.x * size.y * size.z < 0.4 or maxf(size.x, maxf(size.y, size.z)) < 1.0:
			continue
		var shape := CollisionShape3D.new()
		var form := BoxShape3D.new()
		form.size = size * 0.92
		shape.shape = form
		body.add_child(shape)
		shape.global_transform = Transform3D(frame.basis.orthonormalized(), frame * box.get_center())
		count += 1


func _cool(heat: float) -> void:
	_soot.set_shader_parameter("heat", heat)
	_light.light_energy = 4.0 * heat * randf_range(0.8, 1.1)


## Остов уходит в землю и пропадает.
func fade() -> void:
	if _is_leaving:
		return
	_is_leaving = true
	for smoke: Node in find_children("Smoke", "GPUParticles3D", true, false):
		smoke.emitting = false
	var tween: Tween = create_tween()
	tween.tween_method(func(part: float) -> void: _soot.set_shader_parameter("gone", part), 0.0, 1.0, 5.0)
	tween.parallel().tween_property(self, "position:y", -1.5, 5.0)
	tween.tween_callback(queue_free)
