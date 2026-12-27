class_name TurretModel
extends Node3D
## Внешний вид башни: поворот, откат ствола, вращение, свечение, дым.
## Ничего не решает, только показывает. Подвижные части — узлы внутри .glb:
## Yaw (крутится вбок), Pitch (вверх-вниз), Recoil (откат), Spin (вращение).

const MODELS: Dictionary[Turret.Kind, PackedScene] = {
	Turret.Kind.GUN: preload("res://assets/models/turrets/gun.glb"),
	Turret.Kind.RAIL: preload("res://assets/models/turrets/rail.glb"),
	Turret.Kind.MORTAR: preload("res://assets/models/turrets/mortar.glb"),
	Turret.Kind.CRYO: preload("res://assets/models/turrets/cryo.glb"),
	Turret.Kind.LASER: preload("res://assets/models/turrets/laser.glb"),
	Turret.Kind.TESLA: preload("res://assets/models/turrets/tesla.glb"),
	Turret.Kind.ROCKET: preload("res://assets/models/turrets/rocket.glb"),
	Turret.Kind.DOOM: preload("res://assets/models/turrets/rail.glb"),
	Turret.Kind.STORM: preload("res://assets/models/turrets/tesla.glb"),
	Turret.Kind.ORBITAL: preload("res://assets/models/turrets/mortar.glb"),
}
## Супер-башня собрана из обычной: крупнее, со своим свечением. Ведёт себя как её основа.
const BASES: Dictionary[Turret.Kind, Turret.Kind] = {
	Turret.Kind.DOOM: Turret.Kind.RAIL, Turret.Kind.STORM: Turret.Kind.TESLA, Turret.Kind.ORBITAL: Turret.Kind.MORTAR,
}
const SUPER_COLORS: Dictionary[Turret.Kind, Color] = {
	Turret.Kind.DOOM: Color(1.0, 0.25, 0.12), Turret.Kind.STORM: Color(0.7, 0.5, 1.0), Turret.Kind.ORBITAL: Color(1.0, 0.65, 0.2),
}
const SUPER_SCALE: float = 1.4
const EFFECTS: PackedScene = preload("res://scenes/defense/turret_effects.tscn")
## На сколько метров отъезжает ствол при выстреле и за сколько возвращается.
const RECOIL: Dictionary[Turret.Kind, float] = {
	Turret.Kind.GUN: 0.07, Turret.Kind.RAIL: 0.38, Turret.Kind.MORTAR: 0.42, Turret.Kind.CRYO: 0.05,
	Turret.Kind.LASER: 0.0, Turret.Kind.TESLA: 0.0, Turret.Kind.ROCKET: 0.16,
}
const RECOIL_TIME: Dictionary[Turret.Kind, float] = {
	Turret.Kind.GUN: 0.12, Turret.Kind.RAIL: 0.9, Turret.Kind.MORTAR: 1.1, Turret.Kind.CRYO: 0.3,
	Turret.Kind.LASER: 0.1, Turret.Kind.TESLA: 0.1, Turret.Kind.ROCKET: 0.5,
}
## Скорость вращения стволов и кольца, радиан в секунду.
const SPIN_SPEED: float = 26.0
const GLOW: float = 2.0
const BEAM: Material = preload("res://scenes/defense/laser_ray.tres")

var is_active: bool = false
## Заряд от 0 до 1: у рельсы по нему одна за другой загораются катушки.
var charge: float = 0.0
## Башню глушат: она тёмная и искрит.
var is_stunned: bool = false

var _kind: Turret.Kind
var _spin_velocity: float = 0.0
var _recoil_start: float = 0.0
var _yaw: Node3D
var _pitch: Node3D
var _recoil: Node3D
var _spin: Node3D
var _muzzle: Node3D
var _effects: Node3D
var _coils: Array[StandardMaterial3D] = []
var _beam: MeshInstance3D
var _beam_time: float = 0.0
var _spark_time: float = 0.0


func setup(kind: Turret.Kind) -> void:
	_kind = BASES.get(kind, kind)
	# Поворачиваем сами каждый кадр физики, интерполяция делает это плавным.
	var model: Node3D = MODELS[kind].instantiate()
	add_child(model)
	if kind in BASES:
		dress_super(model, kind)
	_yaw = model.find_child("Yaw")
	_pitch = model.find_child("Pitch")
	_recoil = model.find_child("Recoil")
	_spin = model.find_child("Spin")
	_muzzle = model.find_child("Muzzle")
	_recoil_start = _recoil.position.z
	for i in 5:
		var coil := model.find_child("Coil%d" % (i + 1)) as MeshInstance3D
		# На сервере материалов нет: там катушкам светиться нечем.
		var glow: StandardMaterial3D = _own_glow(coil) if coil else null
		if glow:
			_coils.append(glow)
	if kind == Turret.Kind.LASER and Network.mode != Network.Mode.SERVER:
		_beam = MeshInstance3D.new()
		var ray := CylinderMesh.new()
		ray.top_radius = 1.0
		ray.bottom_radius = 1.0
		ray.height = 1.0
		ray.radial_segments = 8
		ray.rings = 1
		_beam.mesh = ray
		_beam.material_override = BEAM
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.top_level = true
		_beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_beam.hide()
		add_child(_beam)
	_effects = EFFECTS.instantiate()
	_muzzle.add_child(_effects)
	_effects.get_node("Casings").reparent(_pitch, false)
	_pitch.get_node("Casings").position = Vector3(0.3, -0.05, -0.1)
	_effects.get_node("Smoke").reparent(self, false)
	_play_build()


func point(yaw: float, pitch: float) -> void:
	_yaw.rotation.y = yaw
	_pitch.rotation.x = pitch


func get_muzzle() -> Vector3:
	return _muzzle.global_position


## Пулемёту нужно раскрутить стволы, прежде чем стрелять.
func is_ready_to_fire() -> bool:
	return _kind != Turret.Kind.GUN or _spin_velocity > SPIN_SPEED * 0.7


func set_level(level: int) -> void:
	for i in [2, 3]:
		var part: Node3D = _pitch.find_child("L%d" % i)
		if part == null:
			continue
		if level >= i and not part.visible:
			# Новая деталь выезжает с лёгким перелётом.
			part.scale = Vector3.ONE * 0.01
			create_tween().tween_property(part, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		part.visible = level >= i


## Непрерывный луч лазера. Гаснет сам, если его перестали показывать.
func show_beam(end: Vector3, heat: float) -> void:
	_beam_time = 0.3
	if _beam == null:
		return
	var from: Vector3 = get_muzzle()
	var way: Vector3 = end - from
	if way.length() < 0.1:
		return
	var width: float = lerpf(0.022, 0.075, heat)
	var up: Vector3 = way.normalized()
	var side: Vector3 = up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	_beam.global_transform = Transform3D(Basis(side * width, way, side.cross(up) * width), from + way * 0.5)
	_beam.show()
	if randf() < 0.5:
		Impact.burst(get_tree(), end, -up)


func set_damaged(value: bool) -> void:
	get_node("Smoke").emitting = value


func fire() -> void:
	if _kind in [Turret.Kind.LASER, Turret.Kind.TESLA]:
		return
	_recoil.position.z = _recoil_start + RECOIL[_kind]
	var back: Tween = create_tween()
	back.tween_property(_recoil, "position:z", _recoil_start, RECOIL_TIME[_kind]).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _kind == Turret.Kind.CRYO:
		_effects.get_node("Frost").restart()
		return
	if _kind in [Turret.Kind.RAIL, Turret.Kind.MORTAR]:
		CameraShake.add(get_viewport().get_camera_3d(), get_muzzle(), 0.22)
	var flash: MeshInstance3D = _effects.get_node("Flash")
	var light: OmniLight3D = _effects.get_node("Light")
	var size: float = 0.5 if _kind == Turret.Kind.GUN else 1.5
	flash.visible = true
	flash.rotation.z = randf() * TAU
	flash.scale = Vector3.ONE * size
	light.visible = true
	light.light_energy = 3.0 * size
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(flash, "scale", Vector3.ONE * 0.01, 0.09)
	tween.tween_property(light, "light_energy", 0.0, 0.12)
	tween.chain().tween_callback(flash.hide)
	tween.tween_callback(light.hide)
	if _kind in [Turret.Kind.MORTAR, Turret.Kind.ROCKET]:
		_effects.get_node("Puff").restart()


func _physics_process(delta: float) -> void:
	if _beam_time > 0.0:
		_beam_time -= delta
		if _beam_time <= 0.0 and _beam:
			_beam.hide()
	if is_stunned:
		_spark_time -= delta
		if _spark_time <= 0.0 and Network.mode != Network.Mode.SERVER:
			_spark_time = randf_range(0.1, 0.4)
			var top: Vector3 = global_position + Vector3.UP * 1.3
			Lightning.strike(self, top + Vector3(randf_range(-0.7, 0.7), randf_range(-0.6, 0.6), randf_range(-0.7, 0.7)), top + Vector3(randf_range(-0.7, 0.7), randf_range(-0.6, 0.6), randf_range(-0.7, 0.7)), Color(0.7, 0.4, 1.0))
	if _spin:
		# Крио вертится всегда, пулемёт — только в бою и по инерции.
		var target: float = SPIN_SPEED if is_active else (0.0 if _kind == Turret.Kind.GUN else 1.2)
		if _kind != Turret.Kind.GUN:
			target = 0.0 if is_stunned else minf(target, 9.0)
		_spin_velocity = lerpf(_spin_velocity, target, 1.0 - exp(-(5.0 if is_active else 1.4) * delta))
		_spin.rotate_z(_spin_velocity * delta)
	for i in _coils.size():
		var lit: float = clampf(charge * _coils.size() - i, 0.0, 1.0)
		_coils[i].emission_energy_multiplier = lerpf(0.15, GLOW * 1.8, lit)
	if _kind == Turret.Kind.GUN:
		_pitch.get_node("Casings").emitting = is_active and is_ready_to_fire()


## Делает из обычной модели супер-башню: крупнее, тёмный металл, цветное свечение и венец.
static func dress_super(model: Node3D, kind: Turret.Kind) -> void:
	model.scale = Vector3.ONE * SUPER_SCALE
	if Network.mode == Network.Mode.SERVER:
		return
	var color: Color = SUPER_COLORS[kind]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if material == null:
				continue
			material = material.duplicate()
			if material.emission_enabled or material.resource_name == "t_glow":
				material.albedo_color = color
				material.emission = color
				material.resource_name = "t_glow"
			else:
				material.albedo_color = material.albedo_color.darkened(0.45)
				material.metallic = maxf(material.metallic, 0.85)
				material.roughness = minf(material.roughness, 0.4)
			mesh.set_surface_override_material(i, material)
	# Венец: два светящихся обруча над башней, видно издалека.
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color
	glow.emission_enabled = true
	glow.emission = color
	glow.emission_energy_multiplier = 3.0
	glow.set_meta(Toaster.KEEP, true)
	for i in 2:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = [0.62, 0.9][i]
		torus.outer_radius = [0.68, 0.94][i]
		torus.rings = 32
		torus.ring_segments = 6
		torus.material = glow
		ring.mesh = torus
		ring.name = "Crown%d" % i
		ring.position.y = [2.05, 0.2][i]
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(ring)
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = 1.6
	lamp.omni_range = 7.0
	lamp.position.y = 1.6
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 45.0
	lamp.distance_fade_length = 10.0
	model.add_child(lamp)


## Башня собирается: вырастает из площадки.
func _play_build() -> void:
	scale = Vector3(1.0, 0.05, 1.0)
	var tween: Tween = create_tween()
	tween.tween_property(self, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Своя копия светящегося материала: катушки горят порознь.
func _own_glow(mesh: MeshInstance3D) -> StandardMaterial3D:
	for i in mesh.mesh.get_surface_count():
		# Супер-башня уже перекрасила свечение: берём её цвет, а не исходный.
		var material := (mesh.get_surface_override_material(i) if mesh.get_surface_override_material(i) else mesh.mesh.surface_get_material(i)) as StandardMaterial3D
		if material and material.resource_name == "t_glow":
			material = material.duplicate()
			mesh.set_surface_override_material(i, material)
			return material
	return null
