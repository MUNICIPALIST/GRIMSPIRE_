class_name NukeBlast
extends Node3D
## Ядерный взрыв: белая вспышка, огненный шар, волна по земле и гриб,
## который растёт, остывает и медленно тает. Только картинка и тряска.
## Урон наносит снаряд, см. MortarShell.

const SHADER: Shader = preload("res://scenes/defense/nuke_cloud.gdshader")
const RINGS: Array[Array] = [[0.12, 5, 5.0, 2.4], [0.3, 7, 10.5, 2.1]]
## Высота ножки гриба и ширина шапки, в метрах.
const STEM: float = 48.0
const CAP: float = 21.0
## Сколько секунд гриб стоит, прежде чем растаять.
const LIFE: float = 16.0
## Ближе этого вспышка слепит игрока.
const FLASH_RANGE: float = 160.0
## Радиус выжженного круга, м.
const SCAR_RADIUS: float = 15.0
## В этом круге пропадают вещи вида карты (ежи, шпили, вывески).
const STYLE_RADIUS: float = 18.0
## Сколько жара остаётся в складках остывшего гриба.
const EMBERS: float = 0.4


static func show_at(parent: Node, point: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	var nuke := NukeBlast.new()
	parent.add_child(nuke)
	nuke.global_position = point


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var middle: Vector3 = global_position
	Blast.burst(get_parent(), middle, 5.0)
	CameraShake.add(get_viewport().get_camera_3d(), middle, 4.0)
	_shine(middle)
	GroundMarks.add_nuke_scar(self, middle, SCAR_RADIUS)
	get_tree().call_group("map_style", "nuke_at", middle, STYLE_RADIUS)
	var tween: Tween = create_tween().set_parallel()
	for ring: Array in RINGS:
		for i: int in ring[1]:
			var spot: Vector3 = middle + (Vector3.FORWARD * ring[2]).rotated(Vector3.UP, TAU * (i + randf() * 0.4) / ring[1])
			tween.tween_callback(Blast.burst.bind(get_parent(), spot, ring[3])).set_delay(ring[0] + randf() * 0.08)
	# Второй толчок: волна дошла до игрока.
	tween.tween_callback(func() -> void: CameraShake.add(get_viewport().get_camera_3d(), middle, 2.0)).set_delay(0.7)
	if not Toaster.is_on:
		_blind(middle)
		_burn_ball()
		_grow_mushroom()
		_send_wave()
		_send_halo()
		# Огонь ещё долго рвётся в ножке гриба.
		for i in 7:
			tween.tween_callback(Blast.burst.bind(get_parent(), middle + Vector3(randf_range(-3.0, 3.0), 4.0 + i * 5.0, randf_range(-3.0, 3.0)), 2.6)).set_delay(0.5 + i * 0.28)
	tween.chain().tween_interval(LIFE + 4.0)
	tween.chain().tween_callback(queue_free)


func _make_part(mesh: Mesh, roll: float, bumps: float, grain: float = 3.0) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_meta(Toaster.KEEP, true)
	material.set_shader_parameter("grain", grain)
	material.set_shader_parameter("roll", roll)
	material.set_shader_parameter("bumps", bumps)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	add_child(part)
	return part


## Остывает и тает: сначала огонь уходит в складки, потом дым редеет.
func _cool(part: MeshInstance3D, delay: float, burn: float) -> void:
	var material: ShaderMaterial = part.material_override
	# Числа шейдера меняем сами, одной дорожкой по времени: до первой записи их нет,
	# и обычная анимация свойства не запускается.
	create_tween().tween_method(func(time: float) -> void:
		var heat: float = lerpf(1.0, EMBERS, clampf((time - delay) / burn, 0.0, 1.0))
		# Последние угли в складках гаснут, пока дым редеет.
		heat *= 1.0 - clampf((time - LIFE + 3.0) / 3.0, 0.0, 1.0)
		material.set_shader_parameter("heat", heat)
		material.set_shader_parameter("fade", 1.0 - clampf((time - LIFE) / 4.0, 0.0, 1.0)), 0.0, LIFE + 4.0, LIFE + 4.0)


func _grow_mushroom() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 72
	ball.rings = 36
	# Огненный шар у земли: вспухает и уходит вверх шапкой.
	var cap: MeshInstance3D = _make_part(ball, 0.16, 0.34, 3.4)
	var grow: Tween = create_tween().set_parallel()
	grow.tween_property(cap, "scale", Vector3(CAP, CAP * 0.6, CAP), 3.6).from(Vector3.ONE * 3.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	grow.tween_property(cap, "position:y", STEM, 4.5).from(4.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_cool(cap, 0.9, 9.0)
	# Воротник под шапкой: дым заворачивается вниз.
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.55
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 72
	ring_mesh.ring_segments = 24
	var collar: MeshInstance3D = _make_part(ring_mesh, -0.22, 0.26, 3.6)
	grow.tween_property(collar, "scale", Vector3(CAP * 1.05, CAP * 0.55, CAP * 1.05), 3.6).from(Vector3.ONE * 2.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	grow.tween_property(collar, "position:y", STEM - CAP * 0.28, 4.5).from(3.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_cool(collar, 0.5, 5.0)
	# Ножка тянется за шапкой.
	var tube := CylinderMesh.new()
	tube.top_radius = 0.55
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 48
	tube.rings = 40
	tube.cap_top = false
	tube.cap_bottom = false
	var stem: MeshInstance3D = _make_part(tube, 0.5, 0.42, 2.6)
	grow.tween_method(func(high: float) -> void:
		stem.scale = Vector3(CAP * 0.36, high, CAP * 0.36)
		stem.position.y = high * 0.5, 2.0, STEM, 4.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_cool(stem, 0.3, 4.0)
	# Пыль у подножия расползается по земле.
	var skirt: MeshInstance3D = _make_part(ring_mesh, 0.1, 0.3, 3.2)
	skirt.position.y = 1.2
	grow.tween_property(skirt, "scale", Vector3(CAP * 1.7, 5.0, CAP * 1.7), 6.0).from(Vector3(3.0, 1.5, 3.0)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_cool(skirt, 0.0, 2.2)


## Ударная волна: светлое кольцо быстро бежит по земле.
func _send_wave() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(1.0, 0.85, 0.65, 0.7)
	material.set_meta(Toaster.KEEP, true)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 64
	var wave := MeshInstance3D.new()
	wave.mesh = torus
	wave.material_override = material
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave.position.y = 0.6
	add_child(wave)
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(wave, "scale", Vector3(85.0, 6.0, 85.0), 1.6).from(Vector3(2.0, 2.0, 2.0)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(material, "albedo_color:a", 0.0, 1.6).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(wave.queue_free)


## Вспышка освещает всю округу, а огонь гриба ещё долго подсвечивает землю.
func _shine(middle: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.55)
	light.omni_range = 150.0
	light.omni_attenuation = 0.6
	add_child(light)
	light.global_position = middle + Vector3.UP * 9.0
	var tween: Tween = create_tween()
	tween.tween_property(light, "light_energy", 9.0, 0.5).from(60.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(light, "position:y", 16.0, 0.5)
	# Дальше светит уже шапка: свет поднимается за ней и краснеет.
	tween.tween_property(light, "light_energy", 0.0, 9.0)
	tween.parallel().tween_property(light, "position:y", STEM * 0.7, 4.0)
	tween.parallel().tween_property(light, "light_color", Color(1.0, 0.4, 0.12), 3.0)
	tween.tween_callback(light.queue_free)


func _make_glow(mesh: Mesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	material.set_meta(Toaster.KEEP, true)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


## Первые мгновения: слепящий шар, который раздувается и гаснет, пока под ним растёт гриб.
func _burn_ball() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var ball: MeshInstance3D = _make_glow(mesh, Color(1.0, 0.9, 0.7, 1.0))
	ball.position.y = 3.0
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(ball, "scale", Vector3.ONE * CAP * 0.8, 0.9).from(Vector3.ONE * 2.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(ball.material_override, "albedo_color", Color(1.0, 0.35, 0.05, 0.0), 1.5).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ball.queue_free)


## Белое кольцо пара вокруг ножки: поднимается вместе с шапкой и расходится.
func _send_halo() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.93
	torus.outer_radius = 1.0
	torus.rings = 64
	for i in 2:
		var halo: MeshInstance3D = _make_glow(torus, Color(0.9, 0.92, 1.0, 0.0))
		var high: float = STEM * (0.42 + 0.22 * i)
		var wide: float = CAP * (1.5 - 0.3 * i)
		var tween: Tween = create_tween().set_parallel()
		tween.tween_property(halo, "scale", Vector3(wide, 2.5, wide), 5.0).from(Vector3(4.0, 1.0, 4.0)).set_delay(0.8 + i * 0.5).set_ease(Tween.EASE_OUT)
		tween.tween_property(halo, "position:y", high, 4.0).from(high * 0.5).set_delay(0.8 + i * 0.5).set_ease(Tween.EASE_OUT)
		tween.tween_property(halo.material_override, "albedo_color:a", 0.22, 1.0).set_delay(0.8 + i * 0.5)
		tween.tween_property(halo.material_override, "albedo_color:a", 0.0, 4.0).set_delay(3.5 + i * 0.5)
		tween.chain().tween_callback(halo.queue_free)


## Вспышка слепит тех, кто рядом: экран белеет и медленно возвращается.
func _blind(middle: Vector3) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var power: float = clampf(1.0 - camera.global_position.distance_to(middle) / FLASH_RANGE, 0.0, 1.0)
	# Взрыв за спиной слепит слабее.
	if camera.is_position_behind(middle):
		power *= 0.45
	if power < 0.05:
		return
	var layer := CanvasLayer.new()
	layer.layer = 90
	var cover := ColorRect.new()
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.color = Color(1.0, 0.96, 0.88, minf(power * 1.2, 0.92))
	layer.add_child(cover)
	add_child(layer)
	var tween: Tween = create_tween()
	tween.tween_interval(0.12)
	tween.tween_property(cover, "color:a", 0.0, 0.5 + power * 1.1).set_ease(Tween.EASE_OUT)
	tween.tween_callback(layer.queue_free)
