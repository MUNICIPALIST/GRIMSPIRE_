class_name Twister
extends Node3D
## Вид смерча: столб из двух слоёв, пыль у земли, обломки по кругу, гул.
## Только картинка и звук: кого он задел, решает Disasters.

const SHADER: Shader = preload("res://scenes/defense/twister.gdshader")
const INSIDE: Shader = preload("res://scenes/defense/twister_inside.gdshader")
const LID: Shader = preload("res://scenes/defense/twister_lid.gdshader")
const WIND: AudioStream = preload("res://assets/audio/wind_loop.wav")
const HEIGHT: float = 78.0
## Радиус столба у земли и под тучами.
const FOOT: float = 2.6
const TOP: float = 30.0
## Радиус тучи над столбом.
const LID_RADIUS: float = 85.0

var _layers: Array[ShaderMaterial] = []
var _dust: GPUParticles3D
var _junk: GPUParticles3D
var _sound: AudioStreamPlayer3D
var _bolt: OmniLight3D
var _bolt_wait: float = 1.0
var _power: float = 0.0
var _wanted: float = 1.0
var _force: float = 1.0
var _funnels: Array[MeshInstance3D] = []
var _skirt: MeshInstance3D
var _lid: MeshInstance3D
var _flash: float = 0.0
var _haze: GPUParticles3D

## Малый вихрь — тот же смерч в уменьшенном виде. Задаётся до добавления в сцену.
var size: float = 1.0


func _ready() -> void:
	# Столб из трёх слоёв: плотное ядро и два слоя клочьев вокруг. Ядро видно и изнутри.
	_add_shell(SHADER, _make_funnel(0.78), {"density": 1.25, "spin": 1.0})
	_add_shell(SHADER, _make_funnel(1.0), {"density": 1.0, "spin": 0.8, "twist": 6.5, "bump": 2.6, "top_alpha": 0.9})
	_add_shell(SHADER, _make_funnel(1.4), {"density": 0.9, "spin": 0.55, "twist": 8.0, "bump": 4.2, "top_alpha": 0.7, "dark": Color(0.26, 0.255, 0.25), "light": Color(0.7, 0.69, 0.67)})
	_add_shell(INSIDE, _make_funnel(0.78), {"density": 1.25, "spin": 1.0})
	_add_lid()
	_add_skirt()
	_dust = _make_particles(150, 3.6, 13.0, Color(0.5, 0.45, 0.4), null)
	# Пыль, которую тянет к столбу по земле издалека.
	_haze = _make_particles(70, 4.5, 16.0, Color(0.62, 0.57, 0.5), null)
	(_haze.draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter("density", 0.45)
	var far: ParticleProcessMaterial = _haze.process_material
	far.emission_ring_radius = 30.0
	far.emission_ring_inner_radius = 14.0
	far.initial_velocity_min = 0.5
	far.initial_velocity_max = 2.0
	far.radial_velocity_min = -7.0
	far.radial_velocity_max = -4.0
	far.orbit_velocity_min = 0.12
	far.orbit_velocity_max = 0.2
	far.gravity = Vector3(0, 0.4, 0)
	var plate := BoxMesh.new()
	plate.size = Vector3(0.38, 0.06, 0.24)
	_junk = _make_particles(260, 5.0, 1.0, Color(0.1, 0.1, 0.11), plate)
	# Вспышки внутри столба: разряды подсвечивают его изнутри.
	_bolt = OmniLight3D.new()
	_bolt.light_color = Color(0.75, 0.85, 1.0)
	_bolt.omni_range = 46.0
	_bolt.light_energy = 0.0
	_bolt.shadow_enabled = false
	_bolt.position.y = 14.0
	add_child(_bolt)
	if size < 1.0:
		scale = Vector3.ONE * size
		_dust.amount_ratio = 0.3
		_haze.amount_ratio = 0.2
		_lid.visible = false
		_junk.amount_ratio = 0.25
		_bolt.visible = false
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = WIND
	_sound.bus = &"SFX"
	_sound.unit_size = 34.0
	_sound.max_distance = 240.0
	_sound.pitch_scale = 0.62
	_sound.volume_db = -30.0
	add_child(_sound)
	if size >= 1.0:
		_sound.play()


## Смерч уходит: столб тает, потом узел убирает себя сам.
func fade() -> void:
	_wanted = 0.0
	_dust.emitting = false
	_haze.emitting = false
	_junk.emitting = false
	await get_tree().create_timer(4.0, false).timeout
	queue_free()


func _process(delta: float) -> void:
	_power = move_toward(_power, _wanted, delta / 3.0)
	for material: ShaderMaterial in _layers:
		material.set_shader_parameter("power", _power)
	_sound.volume_db = lerpf(-30.0, lerpf(0.0, 9.0, _force), _power)
	_bolt.light_energy = maxf(_bolt.light_energy - delta * 60.0, 0.0)
	_flash = maxf(_flash - delta * 5.0, 0.0)
	for material: ShaderMaterial in _layers:
		material.set_shader_parameter("flash", _flash * _power)
	_bolt_wait -= delta
	if _bolt_wait <= 0.0 and _wanted > 0.0:
		_bolt_wait = randf_range(0.5, 2.4)
		_bolt.light_energy = randf_range(8.0, 16.0) * _power
		_bolt.position.y = randf_range(10.0, 50.0)
		_flash = 1.0
		for material: ShaderMaterial in _layers:
			material.set_shader_parameter("flash_height", _bolt.position.y / HEIGHT)
	# Столб покачивается, как живой.
	rotation.x = sin(Time.get_ticks_msec() * 0.0007) * 0.05
	rotation.z = cos(Time.get_ticks_msec() * 0.0009) * 0.05
	# Звук у записи короткий: крутим его по кругу сами.
	if size >= 1.0 and not _sound.playing and _wanted > 0.0:
		_sound.play()


## Сила от 0 до 1: слабый смерч тоньше и тише, обломков в нём меньше.
func set_force(force: float) -> void:
	_force = force
	var wide: float = lerpf(0.5, 1.25, force)
	for funnel: MeshInstance3D in _funnels:
		funnel.scale = Vector3(wide, 1.0, wide)
	_dust.amount_ratio = lerpf(0.35, 1.0, force)
	_junk.amount_ratio = lerpf(0.15, 1.0, force)
	_dust.scale = Vector3(wide, 1.0, wide)
	_skirt.scale = Vector3(wide, 1.0, wide)
	_haze.amount_ratio = lerpf(0.3, 1.0, force)
	_junk.scale = Vector3(wide, 1.0, wide)
	_sound.pitch_scale = lerpf(0.78, 0.58, force)


## Юбка из пыли у земли: широкое кольцо, которое сужается к столбу.
func _add_skirt() -> void:
	const SIDES: int = 28
	const RINGS: int = 6
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS + 1:
		var part: float = float(ring) / RINGS
		var radius: float = lerpf(13.0, FOOT * 1.3, pow(part, 0.6))
		for side in SIDES + 1:
			var angle: float = TAU * side / SIDES
			tool.set_uv(Vector2(float(side) / SIDES, part))
			tool.set_normal(Vector3(cos(angle), 0.6, sin(angle)).normalized())
			tool.add_vertex(Vector3(cos(angle) * radius, part * 9.0, sin(angle) * radius))
	for ring in RINGS:
		for side in SIDES:
			var a: int = ring * (SIDES + 1) + side
			var b: int = a + SIDES + 1
			for index: int in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	_add_shell(SHADER, tool.commit(), {"density": 0.7, "spin": 1.5, "twist": 2.0, "sway": 0.0, "ground": 1.0, "fade_from": 0.25})


## Один слой смерча со своим материалом.
func _add_shell(shader: Shader, mesh: Mesh, numbers: Dictionary) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_meta(Toaster.KEEP, true)
	for key: String in numbers:
		material.set_shader_parameter(key, numbers[key])
	material.set_shader_parameter("power", 0.0)
	material.render_priority = _layers.size()
	var shell := MeshInstance3D.new()
	shell.mesh = mesh
	shell.material_override = material
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.custom_aabb = AABB(Vector3(-LID_RADIUS, 0, -LID_RADIUS), Vector3(LID_RADIUS * 2.0, HEIGHT + 4.0, LID_RADIUS * 2.0))
	add_child(shell)
	_layers.append(material)
	if not numbers.has("fade_from"):
		_funnels.append(shell)
	else:
		_skirt = shell


## Туча над столбом: диск, чуть провисший к середине.
func _add_lid() -> void:
	const SIDES: int = 40
	const RINGS: int = 8
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS + 1:
		var part: float = float(ring) / RINGS
		for side in SIDES + 1:
			var angle: float = TAU * side / SIDES
			tool.set_uv(Vector2(float(side) / SIDES, part))
			tool.set_normal(Vector3.DOWN)
			tool.add_vertex(Vector3(cos(angle) * part * LID_RADIUS, HEIGHT - 5.0 + part * 9.0, sin(angle) * part * LID_RADIUS))
	for ring in RINGS:
		for side in SIDES:
			var a: int = ring * (SIDES + 1) + side
			var b: int = a + SIDES + 1
			for index: int in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	var material := ShaderMaterial.new()
	material.shader = LID
	material.set_meta(Toaster.KEEP, true)
	material.set_shader_parameter("power", 0.0)
	material.render_priority = -1
	_lid = MeshInstance3D.new()
	_lid.mesh = tool.commit()
	_lid.material_override = material
	_lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lid)
	_layers.append(material)


## Воронка: тело вращения, внизу узкое, вверху расходится.
func _make_funnel(wide: float) -> ArrayMesh:
	const RINGS: int = 40
	const SIDES: int = 36
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS + 1:
		var part: float = float(ring) / RINGS
		# Хобот: долго узкий, под тучей резко расходится.
		var radius: float = (FOOT + 7.0 * part + (TOP - FOOT - 7.0) * pow(part, 4.5)) * wide
		for side in SIDES + 1:
			var angle: float = TAU * side / SIDES
			tool.set_uv(Vector2(float(side) / SIDES, part))
			tool.set_normal(Vector3(cos(angle), 0.0, sin(angle)))
			tool.add_vertex(Vector3(cos(angle) * radius, part * HEIGHT, sin(angle) * radius))
	for ring in RINGS:
		for side in SIDES:
			var a: int = ring * (SIDES + 1) + side
			var b: int = a + SIDES + 1
			for index: int in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	return tool.commit()


## Пыль и обломки: рождаются кольцом у земли, летят по кругу и вверх.
func _make_particles(amount: int, life: float, size: float, color: Color, shape: Mesh) -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	process.emission_ring_axis = Vector3.UP
	process.emission_ring_radius = 7.5 if shape == null else 5.0
	process.emission_ring_inner_radius = 2.0
	process.emission_ring_height = 1.0
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 3.0 if shape == null else 7.0
	process.initial_velocity_max = 7.0 if shape == null else 13.0
	process.gravity = Vector3(0, 1.5 if shape == null else -3.0, 0)
	process.orbit_velocity_min = 0.35
	process.orbit_velocity_max = 0.6
	process.radial_velocity_min = -1.5
	process.radial_velocity_max = 1.0
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -260.0 if shape else -40.0
	process.angular_velocity_max = 260.0 if shape else 40.0
	process.scale_min = 0.6
	process.scale_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color.WHITE)
	fade.set_color(2, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.set_meta(Toaster.KEEP, true)
	var look: Material = material
	if shape == null:
		# Клуб пыли: тот же дым, что у взрывов, с рваными краями.
		look = MobSmoke.create_material(color, 0.6)
		look.set_shader_parameter("use_ground", 0.35)
		look.set_shader_parameter("soft", 0.7)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		shape = quad
	else:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 0.8
	shape.surface_set_material(0, look)
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = life
	particles.preprocess = life
	particles.process_material = process
	particles.draw_pass_1 = shape
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 70, 80))
	particles.position.y = 0.6
	add_child(particles)
	return particles
