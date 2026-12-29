class_name GroundMarks
extends Node3D
## Следы на снегу: отпечатки ног и воронки от взрывов. Всех следов ограниченное
## число: новый занимает место самого старого, поэтому скорость не падает.

const STEPS: int = 260
const CRATERS: int = 20
const CRATER_TIME: float = 45.0
const CRATER: Shader = preload("res://scenes/defense/crater.gdshader")
const NUKE_SCAR: Shader = preload("res://scenes/defense/nuke_scar.gdshader")
## Воронок от ядерных зарядов сразу, сколько секунд они лежат и сколько остывают.
const SCARS: int = 5
## Взрыв от такого размера оставляет воронку с валом, слабее — только пятно гари.
const PIT_SIZE: float = 1.3
## Радиус гари на единицу размера взрыва и во сколько раз вал выше обычного.
const PIT_REACH: float = 1.25
const PIT_DEPTH: float = 1.5
const PITS: int = 10
const PIT_TIME: float = 80.0
const SCAR_TIME: float = 300.0
const SCAR_HEAT: float = 40.0

static var _instance: GroundMarks

var _steps: MultiMesh
var _next: int = 0
var _craters: Array = []
var _scars: Array = []
var _pits: Array = []
var _pit_rims: Array[ArrayMesh] = []


static func _find(tree: SceneTree) -> GroundMarks:
	if not Network.is_defense or Network.mode == Network.Mode.SERVER or Toaster.is_on or tree.current_scene == null:
		return null
	if not is_instance_valid(_instance):
		_instance = GroundMarks.new()
		tree.current_scene.add_child(_instance)
	return _instance


## Отпечаток ступни: место, куда смотрит нога, и размер.
static func add_step(node: Node3D, point: Vector3, yaw: float, size: float = 1.0) -> void:
	var marks: GroundMarks = _find(node.get_tree())
	if marks == null:
		return
	var hit: Dictionary = marks._find_ground(point + Vector3.UP * 0.4, 0.8)
	if hit:
		var basis: Basis = marks._lie_on(hit.normal) * Basis(Vector3.UP, yaw)
		marks._steps.set_instance_transform(marks._next, Transform3D(basis.scaled_local(Vector3(size, 1.0, size)), hit.position + hit.normal * 0.015))
		marks._next = (marks._next + 1) % STEPS


static func add_crater(node: Node3D, point: Vector3, size: float) -> void:
	var marks: GroundMarks = _find(node.get_tree())
	if marks:
		marks._add_crater(point, size)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.17, 0.34)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.1, 0.13, 0.2, 0.5)
	material.albedo_texture = MobSmoke.create_puff()
	material.roughness = 1.0
	quad.material = material
	_steps = MultiMesh.new()
	_steps.transform_format = MultiMesh.TRANSFORM_3D
	_steps.mesh = quad
	_steps.instance_count = STEPS
	for i in STEPS:
		_steps.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.DOWN * 50.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _steps
	var reach: float = Network.get_map_radius() + 10.0
	node.custom_aabb = AABB(Vector3(-reach, -5, -reach), Vector3(reach * 2.0, 20, reach * 2.0))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _add_crater(point: Vector3, size: float) -> void:
	var hit: Dictionary = _find_ground(point + Vector3.UP * 0.8, 2.2)
	if hit.is_empty() or hit.normal.y < 0.7:
		return
	if size >= PIT_SIZE:
		_add_pit(hit, size)
		return
	_craters = _craters.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	if _craters.size() >= CRATERS:
		_craters.pop_front().queue_free()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 3.4 * size
	var material := ShaderMaterial.new()
	material.shader = CRATER
	material.set_shader_parameter("seed", randf() * 50.0)
	var mark := MeshInstance3D.new()
	mark.mesh = plane
	mark.material_override = material
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	mark.global_transform = Transform3D(_lie_on(hit.normal), hit.position + hit.normal * (0.02 + _craters.size() * 0.0006))
	_craters.append(mark)
	var tween: Tween = mark.create_tween()
	tween.tween_method(func(value: float) -> void: material.set_shader_parameter("heat", value), 1.0, 0.0, 2.5)
	tween.tween_interval(CRATER_TIME)
	tween.tween_method(func(value: float) -> void: material.set_shader_parameter("fade", value), 1.0, 0.0, 4.0)
	tween.tween_callback(mark.queue_free)


## Воронка сильного взрыва (ракета, снаряд, метеорит): тот же выжженный круг с валом,
## что у ядерного заряда, только меньше. Чем сильнее взрыв, тем шире гарь, выше вал
## и дольше тлеет середина.
func _add_pit(hit: Dictionary, size: float) -> void:
	_pits = _pits.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	# Рядом уже есть воронка не меньше этой: вторую поверх не кладём.
	for old: Node3D in _pits:
		if float(old.get_meta("size", 0.0)) >= size * 0.8 and old.global_position.distance_to(hit.position) < size * PIT_REACH * 0.6:
			return
	if _pits.size() >= PITS:
		_pits.pop_front().queue_free()
	if _pit_rims.is_empty():
		# Вал лепится долго, поэтому три готовых на все воронки.
		for i in 3:
			_pit_rims.append(_make_rim(1.0, 3.7 + i * 11.0))
	var radius: float = size * PIT_REACH
	var pit := Node3D.new()
	add_child(pit)
	pit.global_transform = Transform3D(_lie_on(hit.normal) * Basis(Vector3.UP, randf() * TAU), hit.position + hit.normal * (0.03 + _pits.size() * 0.003))
	pit.set_meta("size", size)
	_pits.append(pit)
	var seed_value: float = randf() * 50.0
	var looks: Array[ShaderMaterial] = []
	for kind in 2:
		var material := ShaderMaterial.new()
		material.shader = NUKE_SCAR
		material.set_shader_parameter("seed", seed_value)
		material.set_shader_parameter("kind", float(kind))
		material.set_shader_parameter("grow", 0.0)
		looks.append(material)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.6
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = looks[0]
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit.add_child(ground)
	var rim := MeshInstance3D.new()
	rim.mesh = _pit_rims[randi() % _pit_rims.size()]
	rim.material_override = looks[1]
	var wide: float = radius * 0.42
	rim.scale = Vector3(wide, 0.01, wide)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit.add_child(rim)
	var tween: Tween = pit.create_tween().set_parallel()
	for material: ShaderMaterial in looks:
		tween.tween_method(func(value: float) -> void: material.set_shader_parameter("grow", value), 0.0, 1.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_method(func(value: float) -> void: material.set_shader_parameter("heat", value), 1.0, 0.0, 3.0 + size * 2.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_method(func(value: float) -> void: material.set_shader_parameter("fade", value), 1.0, 0.0, 5.0).set_delay(PIT_TIME)
	# Вал выше, чем у ровного круга: так воронка читается как яма.
	# Но не выше 1,2: вал без столкновений, высокий гребень выглядел бы стеной, сквозь которую ходят.
	looks[1].set_shader_parameter("rim_size", wide)
	tween.tween_property(rim, "scale:y", minf(wide * PIT_DEPTH, 1.2), 0.3).set_delay(0.05).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_callback(pit.queue_free).set_delay(PIT_TIME + 5.0)


## Воронка ядерного заряда: выжженный круг, вал по краю, дым и угли. Остаётся надолго.
static func add_nuke_scar(node: Node3D, point: Vector3, radius: float) -> void:
	var marks: GroundMarks = _find(node.get_tree())
	if marks:
		marks._add_nuke_scar(point, radius)


func _add_nuke_scar(point: Vector3, radius: float) -> void:
	var hit: Dictionary = _find_ground(point + Vector3.UP * 3.0, 12.0)
	if hit.is_empty():
		return
	_scars = _scars.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	if _scars.size() >= SCARS:
		_scars.pop_front().queue_free()
	var scar := Node3D.new()
	add_child(scar)
	scar.global_transform = Transform3D(_lie_on(hit.normal), hit.position + hit.normal * (0.035 + _scars.size() * 0.004))
	_scars.append(scar)
	var seed_value: float = randf() * 50.0
	var looks: Array[ShaderMaterial] = []
	for kind in 2:
		var material := ShaderMaterial.new()
		material.shader = NUKE_SCAR
		material.set_shader_parameter("seed", seed_value)
		material.set_shader_parameter("kind", float(kind))
		material.set_shader_parameter("grow", 0.0)
		looks.append(material)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.6
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = looks[0]
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scar.add_child(ground)
	var rim := MeshInstance3D.new()
	rim.mesh = _make_rim(radius * 0.42, seed_value)
	rim.material_override = looks[1]
	rim.scale = Vector3(1.0, 0.01, 1.0)
	scar.add_child(rim)
	scar.add_child(_make_smoke(radius))
	var tween: Tween = scar.create_tween().set_parallel()
	# След расходится от середины за волной, вал вырастает из земли.
	for material: ShaderMaterial in looks:
		tween.tween_method(func(value: float) -> void: material.set_shader_parameter("grow", value), 0.0, 1.0, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_method(func(value: float) -> void: material.set_shader_parameter("heat", value), 1.0, 0.0, SCAR_HEAT).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_method(func(value: float) -> void: material.set_shader_parameter("fade", value), 1.0, 0.0, 8.0).set_delay(SCAR_TIME)
	tween.tween_property(rim, "scale:y", 1.0, 0.7).set_delay(0.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_callback(scar.queue_free).set_delay(SCAR_TIME + 8.0)


## Вал выброшенной земли: неровное кольцо с комьями.
func _make_rim(radius: float, seed_value: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = int(seed_value * 100.0)
	noise.frequency = 0.35
	const SIDES: int = 72
	const RINGS: int = 6
	for side in SIDES:
		for ring in RINGS:
			var corners: Array[Vector3] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle: float = TAU * (side + step.x) / SIDES
				var across: float = float(ring + step.y) / RINGS
				var wobble: float = noise.get_noise_2d(cos(angle) * 6.0, sin(angle) * 6.0)
				var reach: float = radius * (0.82 + across * 0.75 + wobble * 0.1)
				# Горб: внутри круче, наружу положе.
				var height: float = sin(pow(across, 0.6) * PI) * radius * (0.13 + wobble * 0.06)
				height *= 1.0 + noise.get_noise_2d(cos(angle) * 30.0 + across * 9.0, sin(angle) * 30.0) * 0.5
				corners.append(Vector3(cos(angle) * reach, maxf(height, 0.0), sin(angle) * reach))
			for i in 6:
				tool.set_uv(Vector2(corners[i].x, corners[i].z) / (radius * 4.0) + Vector2(0.5, 0.5))
				tool.add_vertex(corners[i])
	tool.generate_normals()
	return tool.commit()


## Дым над воронкой и угли: сначала густо, потом редеет.
func _make_smoke(radius: float) -> Node3D:
	var holder := Node3D.new()
	var smoke := CPUParticles3D.new()
	smoke.amount = 46
	smoke.lifetime = 7.0
	smoke.preprocess = 0.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = radius * 0.32
	smoke.direction = Vector3.UP
	smoke.spread = 14.0
	smoke.gravity = Vector3(0.6, 1.1, 0.0)
	smoke.initial_velocity_min = 1.2
	smoke.initial_velocity_max = 2.8
	smoke.scale_amount_min = 3.0
	smoke.scale_amount_max = 6.5
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.25))
	curve.add_point(Vector2(1.0, 1.0))
	smoke.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.2, 0.12, 0.08, 0.0), Color(0.07, 0.065, 0.06, 0.5), Color(0.2, 0.2, 0.2, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	smoke.color_ramp = ramp
	var quad := QuadMesh.new()
	var puff := StandardMaterial3D.new()
	puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff.vertex_color_use_as_albedo = true
	puff.albedo_texture = MobSmoke.create_puff()
	puff.disable_fog = true
	puff.albedo_color = Color(0.5, 0.48, 0.46)
	puff.proximity_fade_enabled = true
	puff.proximity_fade_distance = 1.5
	quad.material = puff
	smoke.mesh = quad
	holder.add_child(smoke)
	var embers := CPUParticles3D.new()
	embers.amount = 60
	embers.lifetime = 3.2
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = radius * 0.4
	embers.direction = Vector3.UP
	embers.spread = 35.0
	embers.gravity = Vector3(0.3, 0.9, 0.0)
	embers.initial_velocity_min = 1.0
	embers.initial_velocity_max = 4.5
	embers.scale_amount_min = 0.5
	embers.scale_amount_max = 1.0
	var spark := QuadMesh.new()
	spark.size = Vector2(0.09, 0.09)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.albedo_color = Color(1.0, 0.45, 0.1)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_texture = MobSmoke.create_puff()
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.4, 0.08)
	glow.emission_energy_multiplier = 4.0
	spark.material = glow
	embers.mesh = spark
	holder.add_child(embers)
	var light := OmniLight3D.new()
	light.position.y = 1.5
	light.light_color = Color(1.0, 0.4, 0.12)
	light.omni_range = radius * 1.1
	light.light_energy = 5.0
	holder.add_child(light)
	# Угли и свет гаснут вместе с жаром, дым держится дольше.
	var tween: Tween = holder.create_tween().set_parallel()
	tween.tween_property(light, "light_energy", 0.0, SCAR_HEAT * 0.8)
	tween.tween_callback(func() -> void: embers.emitting = false).set_delay(SCAR_HEAT * 0.7)
	tween.tween_callback(func() -> void: smoke.emitting = false).set_delay(SCAR_HEAT * 1.6)
	tween.tween_callback(light.queue_free).set_delay(SCAR_HEAT * 0.8)
	return holder


func _find_ground(from: Vector3, depth: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * depth, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit if hit and hit.normal.y > 0.5 else {}


## Поворот, при котором плоский след лежит на склоне.
func _lie_on(normal: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP, normal))
