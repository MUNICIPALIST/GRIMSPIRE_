class_name Artillery
extends Tank
## Самоходная гаубица. Бьёт навесом через всю карту: мышь влево и вправо —
## направление, вверх и вниз — дальность. ПКМ показывает цель сверху.
## Вблизи беззащитна: пулемёта нет, а ближе MIN_RANGE снаряд не положить.

const MIN_RANGE: float = 28.0
const MAX_RANGE: float = 320.0
## Взгляд героя вверх и вниз задаёт дальность: от этого наклона до этого.
const NEAR_PITCH: float = -0.55
const FAR_PITCH: float = 0.3
## Скорость снаряда вдоль земли: от неё зависит время полёта.
const SHELL_PACE: float = 62.0
const MIN_FLIGHT: float = 2.6
const MAX_FLIGHT: float = 4.6
## Разброс залпа, метров.
const SCATTER: float = 10.0
const TOP_HEIGHT: float = 85.0
## Колесо мыши в виде сверху: ниже и выше этого камера не уходит, шаг — доля высоты.
const TOP_LOW: float = 45.0
const TOP_HIGH: float = 280.0
const TOP_STEP: float = 0.18
## Подсказка наводчику: точек на дуге и сколько первых отрезков проверяем на преграду.
const ARC_POINTS: int = 32
const ARC_CHECKS: int = 12
const GUIDE_COLOR := Color(1.0, 0.62, 0.2)
const BLOCK_COLOR := Color(1.0, 0.16, 0.1)
const WHISTLE: AudioStream = preload("res://assets/audio/bomb_drop.wav")

## Куда ляжет снаряд.
var spot: Vector3
var _top: Camera3D
var _is_top: bool = false
var _top_wish: float = TOP_HEIGHT
var _top_height: float = TOP_HEIGHT
## Снаряд упрётся в стену или крышу рядом с машиной.
var is_blocked: bool = false
var _guide: Node3D
var _ring: MeshInstance3D
var _arc: MultiMeshInstance3D
var _pole: MeshInstance3D
var _guide_look: StandardMaterial3D


func _find_slots() -> void:
	_slots = [Slot.HEAVY, Slot.MISSILE]


func get_mark() -> Vector3:
	return spot if _has_hero() else Vector3.INF


## Дальность и время полёта рядом с меткой.
func get_mark_text() -> String:
	var way: float = Vector2(spot.x - global_position.x, spot.z - global_position.z).length()
	if is_blocked:
		return tr("ПРЕГРАДА: отъедь от стены")
	return tr("%d м   %.1f с") % [roundi(way), _get_flight(way)]


func _get_flight(way: float) -> float:
	return clampf(way / SHELL_PACE, MIN_FLIGHT, MAX_FLIGHT)


## Скорость, с которой снаряд из точки from упадёт в точку to.
func _get_push(from: Vector3, to: Vector3) -> Vector3:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var time: float = _get_flight(flat.length())
	return flat / time + Vector3.UP * ((to.y - from.y) / time + HeroShell.GRAVITY * time * 0.5)


func _find_spot(hero: Player) -> void:
	var yaw: float = hero.get_view_yaw()
	var pitch: float = hero.get_view_basis().get_euler().x
	var reach: float = lerpf(MIN_RANGE, MAX_RANGE, pow(clampf(inverse_lerp(NEAR_PITCH, FAR_PITCH, pitch), 0.0, 1.0), 1.6))
	var flat: Vector3 = hero.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * reach
	var limit: float = Network.get_map_radius() - 4.0
	if Vector2(flat.x, flat.z).length() > limit:
		flat = flat * Vector3(1, 0, 1) * (limit / Vector2(flat.x, flat.z).length())
	var ground: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(flat.x, 150.0, flat.z), Vector3(flat.x, -20.0, flat.z), Player.WORLD_LAYER))
	spot = ground.position if ground else Vector3(flat.x, 0.0, flat.z)


## Ствол смотрит туда, куда полетит снаряд, а не туда, куда глядит герой.
func _turn_gun(_wish: Vector2, delta: float) -> Vector2:
	if not _has_hero():
		return _aim
	if _hero.is_local:
		_find_spot(_hero)
	var push: Vector3 = _get_push(_get_pivot(_hero), spot).normalized()
	return Vector2(rotate_toward(_aim.x, atan2(-push.x, -push.z), TURRET_TURN * delta), move_toward(_aim.y, clampf(asin(push.y), 0.0, 1.2), delta * 1.5))


func _get_muzzle(hero: Player) -> Vector3:
	return _get_pivot(hero) + _get_aim_way() * 5.6


func _get_heavy_shot(_index: int) -> Array[Vector3]:
	var from: Vector3 = _get_muzzle(_hero)
	return [from, _get_push(from, spot)]


## Залп: несколько снарядов ложатся вокруг цели.
func _update_missiles(hero: Player, delta: float) -> void:
	if _missile_left == 0:
		missile_ready = minf(missile_ready + delta / missile_reload, 1.0)
		if missile_ready < 1.0 or not _is_pulled(hero, Slot.MISSILE):
			return
		_missile_left = missile_count
		_missile_wait = 0.0
	_missile_wait -= delta
	if _missile_wait > 0.0:
		return
	_missile_wait = missile_gap
	_missile_left -= 1
	missile_ready = float(_missile_left) / missile_count
	var from: Vector3 = _get_muzzle(hero)
	var push: Vector3 = _get_push(from, spot + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * SCATTER)
	_launch_missile(from, push, null, true)
	if Network.is_online():
		_show_missile.rpc(from, push, NodePath())


func _launch_missile(from: Vector3, way: Vector3, target: Robot, is_real: bool) -> void:
	super(from, way, target, is_real)
	_kick = 0.7
	if Network.mode != Network.Mode.SERVER:
		Blast.burst(get_parent(), _muzzle.global_position, 0.4)
		_whistle(from, way)


## Выстрел главного калибра: ствол откатывается далеко, из дула вырывается огонь, водителя трясёт.
func _launch(from: Vector3, way: Vector3, index: int, is_real: bool) -> void:
	super(from, way, index, is_real)
	_kick = 1.35
	if Network.mode == Network.Mode.SERVER:
		return
	var along: Vector3 = way.normalized()
	Blast.burst(get_parent(), from + along * 1.2, 0.9)
	Blast.burst(get_parent(), from + along * 3.0, 0.5)
	if is_real:
		CameraShake.add(_hero.get_camera(), global_position, 0.6)
	_whistle(from, way)


## Свист падающего снаряда слышен у цели за секунду до взрыва.
func _whistle(from: Vector3, push: Vector3) -> void:
	var time: float = (push.y + sqrt(push.y * push.y + 4.0 * HeroShell.GRAVITY)) / HeroShell.GRAVITY
	var place: Vector3 = from + Vector3(push.x, 0.0, push.z) * time
	place.y = from.y - 2.0
	var lead: float = 1.2
	if time < lead + 0.3:
		return
	get_tree().create_timer(time - lead, false).timeout.connect(func() -> void:
		# За время полёта бой мог закончиться.
		if not is_inside_tree() or get_tree().current_scene == null:
			return
		var sound := AudioStreamPlayer3D.new()
		sound.stream = WHISTLE
		sound.bus = &"SFX"
		sound.unit_size = 26.0
		sound.max_distance = 140.0
		sound.pitch_scale = randf_range(0.5, 0.6)
		get_tree().current_scene.add_child(sound)
		sound.global_position = place
		sound.play()
		sound.finished.connect(sound.queue_free))


# --- Подсказка наводчику: дуга полёта и круг поражения на земле ---

func _make_guide() -> void:
	_guide = Node3D.new()
	_guide.top_level = true
	add_child(_guide)
	_guide_look = StandardMaterial3D.new()
	_guide_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guide_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_guide_look.no_depth_test = true
	_guide_look.albedo_color = Color(GUIDE_COLOR, 0.8)
	_guide_look.set_meta(Toaster.KEEP, true)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.955
	torus.outer_radius = 1.0
	torus.rings = 72
	torus.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = _guide_look
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide.add_child(_ring)
	# Тонкий столб света над целью: её видно и из-за домов.
	var beam := CylinderMesh.new()
	beam.top_radius = 0.05
	beam.bottom_radius = 0.16
	beam.height = 26.0
	var pole := MeshInstance3D.new()
	pole.mesh = beam
	pole.material_override = _guide_look
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide.add_child(pole)
	_pole = pole
	var dot := SphereMesh.new()
	dot.radius = 0.28
	dot.height = 0.56
	dot.radial_segments = 8
	dot.rings = 4
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = dot
	many.instance_count = ARC_POINTS
	_arc = MultiMeshInstance3D.new()
	_arc.multimesh = many
	_arc.material_override = _guide_look
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.custom_aabb = AABB(Vector3(-400, -50, -400), Vector3(800, 400, 800))
	_guide.add_child(_arc)


func _update_guide() -> void:
	var from: Vector3 = _get_muzzle(_hero)
	var push: Vector3 = _get_push(from, spot)
	var time: float = _get_flight(Vector2(spot.x - from.x, spot.z - from.z).length())
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var last: Vector3 = from
	is_blocked = false
	for i in ARC_POINTS:
		var t: float = time * (i + 1.0) / (ARC_POINTS + 1.0)
		var point: Vector3 = from + push * t + Vector3.DOWN * HeroShell.GRAVITY * t * t * 0.5
		_arc.multimesh.set_instance_transform(i, Transform3D(Basis(), point))
		if i < ARC_CHECKS and not is_blocked:
			is_blocked = not space.intersect_ray(PhysicsRayQueryParameters3D.create(last, point, Player.WORLD_LAYER)).is_empty()
		last = point
	# Круг показывает, где достанет взрыв; у залпа он шире на разброс.
	var is_salvo: bool = _slots[slot] == Slot.MISSILE
	var reach: float = (missile.blast_radius * 0.6 + SCATTER) if is_salvo else heavy.blast_radius
	_ring.global_transform = Transform3D(Basis.from_scale(Vector3(reach, 2.5, reach)), spot + Vector3.UP * 0.3)
	_pole.global_position = spot + Vector3.UP * 13.0
	_guide_look.albedo_color = Color(BLOCK_COLOR if is_blocked else GUIDE_COLOR, 0.8)


func _physics_process(delta: float) -> void:
	super(delta)
	if Network.mode == Network.Mode.SERVER:
		return
	var is_aiming: bool = _has_hero() and _hero.is_local and not is_broken
	if is_aiming and _guide == null:
		_make_guide()
	if _guide:
		_guide.visible = is_aiming
		if is_aiming:
			_update_guide()
	# Вид сверху на цель: только у водителя и пока зажат прицел.
	var wants: bool = _has_hero() and _hero.is_local and zoom > 0.5 and not is_broken
	if wants != _is_top:
		_is_top = wants
		if wants:
			if _top == null:
				_top = Camera3D.new()
				_top.top_level = true
				_top.fov = 55.0
				_top.far = 900.0
				add_child(_top)
			_top.make_current()
		elif _top and _top.current:
			_top.clear_current()
			if _has_hero():
				_hero.get_camera().make_current()
	if _is_top:
		_top_height = lerpf(_top_height, _top_wish, minf(delta * 9.0, 1.0))
		var yaw: float = _hero.get_view_yaw()
		_top.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5), spot + Vector3.UP * _top_height)
		_top.reset_physics_interpolation()


## В виде сверху колесо отдаляет и приближает карту, а не меняет снаряд.
func _unhandled_input(event: InputEvent) -> void:
	if _is_top and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var turn: float = 1.0 + TOP_STEP if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1.0 / (1.0 + TOP_STEP)
		_top_wish = clampf(_top_wish * turn, TOP_LOW, TOP_HIGH)
		get_viewport().set_input_as_handled()
		return
	super(event)


func _release() -> void:
	if _top and _top.current:
		_top.clear_current()
		if is_instance_valid(_hero):
			_hero.get_camera().make_current()
	_is_top = false
	super()
