class_name BossArrival
extends RefCounted
## Эффекты появления боссов: столб света, огненный след, ударная волна, пыль.
## Всё это только вид, на выделенном сервере ничего не создаётся.

const HOT := Color(1.0, 0.45, 0.1)
const RED := Color(1.0, 0.12, 0.05)


static func is_shown() -> bool:
	return Network.mode != Network.Mode.SERVER


## Светящийся материал без теней: его видно и днём, и сквозь дым.
static func make_glow(color: Color, power: float = 3.0) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.albedo_color = color * power
	glow.albedo_color.a = 1.0
	glow.disable_fog = true
	glow.set_meta(Toaster.KEEP, true)
	return glow


## Столб света с неба: показывает, куда упадёт босс. Гаснет сам.
static func show_beam(parent: Node, point: Vector3, color: Color, time: float, radius: float = 1.1) -> void:
	if not is_shown():
		return
	var beam := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = radius * 0.35
	shape.bottom_radius = radius
	shape.height = 140.0
	shape.radial_segments = 16
	shape.cap_top = false
	shape.cap_bottom = false
	beam.mesh = shape
	var glow: StandardMaterial3D = make_glow(color, 1.6)
	beam.material_override = glow
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)
	beam.global_position = point + Vector3.UP * 70.0
	beam.reset_physics_interpolation()
	beam.scale = Vector3(0.05, 1.0, 0.05)
	var tween: Tween = beam.create_tween()
	tween.tween_property(beam, "scale", Vector3.ONE, 0.25)
	tween.tween_property(beam, "scale", Vector3(1.6, 1.0, 1.6), maxf(time - 0.45, 0.05))
	tween.tween_property(beam, "scale", Vector3(0.01, 1.0, 0.01), 0.2)
	tween.tween_callback(beam.queue_free)


## Огненный след падающего тела: раскалённый щит снизу и хвост вверх.
static func add_trail(body: Node3D, size: float) -> Node3D:
	if not is_shown():
		return null
	var trail := Node3D.new()
	body.add_child(trail)
	var shield := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = size
	dome.height = size * 1.1
	dome.is_hemisphere = true
	dome.radial_segments = 20
	dome.rings = 8
	shield.mesh = dome
	shield.material_override = make_glow(HOT, 2.6)
	shield.rotation.x = PI
	shield.position.y = size * 0.35
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.add_child(shield)
	for i in 3:
		var tail := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = size * (0.95 - i * 0.22)
		cone.top_radius = 0.02
		cone.height = size * (9.0 + i * 7.0)
		cone.radial_segments = 14
		cone.cap_top = false
		cone.cap_bottom = false
		tail.mesh = cone
		tail.material_override = make_glow(HOT.lerp(Color(1.0, 0.9, 0.6), i * 0.4), 0.9 + i * 0.5)
		tail.position.y = cone.height * 0.5 + size * 0.3
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trail.add_child(tail)
	var light := OmniLight3D.new()
	light.light_color = HOT
	light.light_energy = 9.0
	light.omni_range = size * 14.0
	light.shadow_enabled = false
	trail.add_child(light)
	return trail


## Кольцо ударной волны по земле.
static func send_ring(parent: Node, point: Vector3, reach: float, color: Color, time: float = 0.7) -> void:
	if not is_shown():
		return
	var ring := MeshInstance3D.new()
	var shape := TorusMesh.new()
	shape.inner_radius = 0.82
	shape.outer_radius = 1.0
	shape.rings = 40
	shape.ring_segments = 6
	ring.mesh = shape
	var glow: StandardMaterial3D = make_glow(color, 2.2)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = glow
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = point + Vector3.UP * 0.35
	ring.reset_physics_interpolation()
	ring.scale = Vector3(1.0, 0.6, 1.0)
	var tween: Tween = ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(reach, 0.25, reach), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(glow, "albedo_color", Color(color.r, color.g, color.b, 0.0), time).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)


## Вспышка света на месте удара.
static func flash(parent: Node, point: Vector3, color: Color, reach: float, time: float = 0.7) -> void:
	if not is_shown():
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 14.0
	light.omni_range = reach
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = point + Vector3.UP * 3.0
	var tween: Tween = light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, time)
	tween.tween_callback(light.queue_free)


## Пыль и обломки кольцом вокруг точки.
static func kick_dust(parent: Node, point: Vector3, radius: float, count: int, size: float) -> void:
	if not is_shown():
		return
	for i in count:
		var angle: float = TAU * i / count + randf() * 0.4
		Blast.burst(parent, point + Vector3(sin(angle), 0.0, cos(angle)) * radius * randf_range(0.75, 1.1), size * randf_range(0.7, 1.2))


## Своего героя рядом отбрасывает: движение каждый игрок считает сам.
static func shove_hero(tree: SceneTree, point: Vector3, reach: float, power: float) -> void:
	if not is_shown():
		return
	var hero: Player = Player.find_local(tree)
	if hero == null or not hero.health.is_alive() or hero.is_inside:
		return
	var away: Vector3 = (hero.global_position - point) * Vector3(1, 0, 1)
	var share: float = 1.0 - away.length() / reach
	if share <= 0.0:
		return
	hero.velocity += (away.normalized() if away.length() > 0.1 else Vector3.FORWARD) * power * share + Vector3.UP * power * 0.55 * share
