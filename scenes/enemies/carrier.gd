class_name Carrier
extends WarMachine
## Носитель: огромный четырёхногий шагоход-ангар. Сам идёт к базе и бьёт с неба,
## а из бортовых ангаров раз за разом выпускает дронов и вертолёты.
## Модель `carrier.glb` делает скрипт deploy/carrier/carrier.py (Blender), броню рисует
## carrier_metal.gdshader. Ноги шагают сами, как у Арахны:
## ступня стоит, пока корпус не уйдёт вперёд, потом переступает.

const MODEL: PackedScene = preload("res://assets/models/monsters/carrier.glb")
const SHADER: Shader = preload("res://scenes/enemies/carrier_metal.gdshader")
const LAUNCH_SOUND: AudioStream = preload("res://assets/audio/rocket_salvo.wav")
## Высота корпуса над землёй и длины ног, в метрах.
const BODY: float = 6.3
const THIGH: float = 3.0
const SHIN: float = 3.7
const HIP := Vector3(1.9, 5.5, 3.1)
const FOOT := Vector3(2.7, 0.0, 3.3)
const STEP_TIME: float = 0.6
const STEP_LENGTH: float = 1.5
const STEP_HEIGHT: float = 1.2
## Вылеты: пауза, сколько машин за раз, сколько своих в небе и сколько всего за жизнь.
const LAUNCH_GAP: float = 9.0
const LAUNCH_COUNT: int = 3
const BROOD_LIMIT: int = 9
const LAUNCH_TOTAL: int = 30

static var _looks: Dictionary = {}

var _legs: Array[Dictionary] = []
var _hull: Node3D
var _launch_wait: float = 5.0
var _launched: int = 0
var _flights: int = 0
var _brood: Array[Robot] = []


func _add_parts(shown: Node3D) -> void:
	_build(shown)
	for leg: Dictionary in _legs:
		_bend(leg, leg.home)


## Под носителем ломается всё: круг и сила за один шаг (0,4 с).
const CRUSH_RADIUS: float = 6.0
const CRUSH_POWER: float = 26.0

var _crush_wait: float = 0.0

## Броня: держит эту долю урона, пока не кончится запас (доля от здоровья).
const ARMOR_SHARE: float = 0.6
const ARMOR_STOCK: float = 0.5
## Электрощит: столько секунд держится и столько отдыхает. Рядом бьёт током.
const SHIELD_TIME: float = 6.0
const SHIELD_PAUSE: float = 14.0
const SHIELD_SIZE := Vector3(8.8, 8.4, 12.8)
const SHOCK_REACH: float = 2.5
const SHIELD_SHADER: Shader = preload("res://scenes/enemies/electric_shield.gdshader")
## Падение: сколько секунд валится и сколько лежит остов.
const FALL_TIME: float = 1.7
const WRECK_TIME: float = 9.0
const FALL_RADIUS: float = 9.0
const FALL_DAMAGE: int = 6

var _armor: float = -1.0
var _armor_rest: float = 0.0
var _has_armor: bool = true
var _shield_wait: float = 8.0
var _shield_ball: MeshInstance3D
var _shield_look: ShaderMaterial
var _shield_lamp: OmniLight3D
var _shield_power: float = 0.0
var _shock_wait: float = 0.0


## Пока броня цела, большую часть урона берёт она. Сбитая — отлетает листами.
func take_damage(amount: int) -> void:
	if Network.is_host() and _has_armor and amount > 0:
		if _armor < 0.0:
			_armor = health.maximum * ARMOR_STOCK
		var held: float = minf(amount * ARMOR_SHARE, _armor)
		_armor -= held
		_armor_rest += amount - held
		amount = floori(_armor_rest + 0.001)
		_armor_rest = maxf(_armor_rest - amount, 0.0)
		if _armor <= 0.0:
			_has_armor = false
			_shed_armor.rpc()
	super(amount)


@rpc("authority", "call_local", "reliable")
func _shed_armor() -> void:
	_has_armor = false
	if Network.mode == Network.Mode.SERVER or _hull == null:
		return
	for side: float in [-1.0, 1.0]:
		for along: float in [-3.0, 0.0, 3.0]:
			var point: Vector3 = _hull.global_transform * Vector3(side * 2.3, 0.4, along)
			Debris.throw_plates(get_parent(), point, 5, 2.2, Color(0.2, 0.2, 0.21), _hull.global_basis.x * side * 6.0 + Vector3.UP * 4.0)
			Impact.burst(get_tree(), point, _hull.global_basis.x * side, 2.0)
	Blast.burst(get_parent(), _hull.global_position, 1.6)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 1.0)
	get_tree().call_group("hud", "show_news", tr("Броня носителя сбита"), Color(1.0, 0.7, 0.3))


## Щит у носителя — шар, голубая плёнка на корпусе не нужна.
func _has_ward_film() -> bool:
	return false


## Шар щита и ток рядом с ним. Только у игроков.
func _show_shield(delta: float) -> void:
	var is_on: bool = is_warded and state != State.DEAD
	if _shield_ball == null:
		if not is_on:
			return
		_shield_look = ShaderMaterial.new()
		_shield_look.shader = SHIELD_SHADER
		_shield_look.set_shader_parameter("tint", Color(0.4, 0.8, 1.0))
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.material = _shield_look
		_shield_ball = MeshInstance3D.new()
		_shield_ball.mesh = ball
		_shield_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shield_ball.set_meta(Toaster.KEEP, true)
		_shield_ball.scale = SHIELD_SIZE
		# Шар накрывает носителя целиком, вместе с ногами.
		_shield_ball.position.y = -2.4
		_hull.add_child(_shield_ball)
		_shield_lamp = OmniLight3D.new()
		_shield_lamp.light_color = Color(0.55, 0.85, 1.0)
		_shield_lamp.omni_range = 26.0
		_hull.add_child(_shield_lamp)
	_shield_power = move_toward(_shield_power, 1.0 if is_on else 0.0, delta * 1.6)
	_shield_ball.visible = _shield_power > 0.0
	_shield_look.set_shader_parameter("power", _shield_power)
	_shield_lamp.light_energy = _shield_power * (2.6 + 0.6 * sin(Time.get_ticks_msec() * 0.004))
	_shock_wait -= delta
	if not is_on or _shock_wait > 0.0:
		return
	_shock_wait = 1.0
	var hero: Player = Player.find_local(get_tree())
	if hero == null or hero.team == team or not hero.health.is_alive() or hero.is_inside:
		return
	# Шар вытянут вдоль корпуса: меряем в его же размерах.
	var place: Vector3 = _shield_ball.global_transform.affine_inverse() * hero.get_aim_point()
	if place.length() < 1.0 + SHOCK_REACH / SHIELD_SIZE.x:
		hero.take_damage(1, Player.Source.OTHER, get_title())
		Impact.burst(get_tree(), hero.get_aim_point(), Vector3.UP, 1.4)


# --- Гибель ---

## Носитель не лопается, а валится: ноги подламываются, корпус падает носом вперёд и давит всё под собой.
func _die() -> void:
	state = State.DEAD
	_flash_material.next_pass = null
	get_tree().call_group("menders", "remember", self)
	$CollisionShape3D.set_deferred("disabled", true)
	$Visual/Hitbox.queue_free()
	_walk_sound.stop()
	_charge_sound.stop()
	if Network.is_host():
		var timer: SceneTreeTimer = get_tree().create_timer(FALL_TIME, false)
		timer.timeout.connect(_crash)
		var gone: Tween = create_tween()
		gone.tween_interval(FALL_TIME + WRECK_TIME)
		gone.tween_callback(queue_free)
	if Network.mode == Network.Mode.SERVER or _hull == null:
		return
	if _shield_ball:
		_shield_ball.visible = false
		_shield_lamp.light_energy = 0.0
	# Куда завалится: набок, в случайную сторону.
	var roll: float = [-1.0, 1.0].pick_random() * randf_range(0.2, 0.42)
	var from: float = _hull.position.y
	var fall := func(part: float) -> void: _show_fall(part, from, roll)
	var tween: Tween = create_tween()
	tween.tween_method(fall, 0.0, 1.0, FALL_TIME)
	tween.tween_callback(_show_crash)
	# Пока падает, в корпусе рвётся боекомплект.
	for i in 4:
		var blast: SceneTreeTimer = get_tree().create_timer(0.12 + i * 0.36, false)
		blast.timeout.connect(func() -> void:
			if is_instance_valid(_hull):
				Blast.burst(get_parent(), _hull.global_transform * Vector3(randf_range(-2.0, 2.0), randf_range(-0.5, 1.5), randf_range(-4.0, 4.0)), randf_range(0.9, 1.5)))


## part от 0 до 1: сначала подламываются передние ноги и нос клюёт, потом корпус рушится на землю.
func _show_fall(part: float, from: float, roll: float) -> void:
	var drop: float = pow(part, 2.4)
	_hull.position.y = lerpf(from, 1.7, drop)
	_hull.rotation.x = -0.34 * sin(minf(part * 1.25, 1.0) * PI) - 0.07 * drop
	_hull.rotation.z = roll * drop
	_hull.position.z = -1.6 * drop
	var frame_inverse: Transform3D = _model.global_transform.affine_inverse()
	for leg: Dictionary in _legs:
		# Бедро опускается вместе с корпусом, передние ноги сдают раньше задних.
		var lead: float = clampf(part * (1.5 if leg.hip.z < 0.0 else 1.0), 0.0, 1.0)
		var hip: Vector3 = leg.hip
		leg.hip = Vector3(hip.x * (1.0 + 0.25 * drop), lerpf(HIP.y, 1.3, pow(lead, 2.0)), hip.z)
		var foot: Vector3 = frame_inverse * leg.foot if leg.foot != Vector3.INF else leg.home
		foot.x += signf(hip.x) * 1.6 * drop
		_bend(leg, foot)
		leg.hip = hip


## Удар о землю: у всех вид, у сервера урон.
func _show_crash() -> void:
	if not is_instance_valid(_hull):
		return
	var point: Vector3 = _hull.global_position * Vector3(1, 0, 1) + Vector3.UP * global_position.y
	Blast.burst(get_parent(), point + Vector3.UP * 1.5, 4.2)
	for i in 3:
		Debris.throw_plates(get_parent(), _hull.global_transform * Vector3(0.0, 0.5, (i - 1) * 3.6), 9, 2.6, Color(0.16, 0.16, 0.17), Vector3.UP * 7.0)
	GroundMarks.add_crater(self, point, 5.0)
	CameraShake.add(get_viewport().get_camera_3d(), point, 2.4)
	get_tree().call_group("map_style", "shake_at", point, FALL_RADIUS * 0.4)
	MapStyle.add_smoke(_hull, Vector3(0.0, 1.0, 1.5), Color(0.05, 0.05, 0.05, 0.8), 3.2, 1.6)
	MapStyle.add_smoke(_hull, Vector3(0.6, 1.0, -3.0), Color(0.08, 0.06, 0.05, 0.7), 2.4, 1.3)
	# Пока остов лежит, герой сквозь него не проходит.
	BossHusk.add_solid(self, _model)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.45, 0.12)
	fire.omni_range = 16.0
	fire.light_energy = 4.0
	fire.position.y = 1.5
	_hull.add_child(fire)
	# Остов догорает и уходит в землю.
	var sink: Tween = create_tween()
	sink.tween_interval(WRECK_TIME - 2.5)
	sink.tween_property(_model, "position:y", _model.position.y - 5.0, 2.3).set_ease(Tween.EASE_IN)


func _crash() -> void:
	var point: Vector3 = global_position - _visual.global_basis.z.normalized() * 1.6
	get_tree().call_group("map_ruin", "hurt_at", point + Vector3.UP, FALL_RADIUS, 260.0)
	Cover.hurt_all(get_tree(), point, FALL_RADIUS, 1000)
	Team.hurt_by_mob(get_tree(), point, FALL_RADIUS, team, FALL_DAMAGE, get_title())
	for other: Robot in get_tree().get_nodes_in_group("enemies"):
		if other != self and other.health.is_alive() and not other.is_flying and other.global_position.distance_to(point) < FALL_RADIUS * 0.7:
			hurt_from(Hurt.OTHER, other, FALL_DAMAGE * 4)


func _physics_process(delta: float) -> void:
	super(delta)
	if not Network.is_host() or state == State.DEAD or state == State.IDLE:
		return
	_crush_wait -= delta
	if _crush_wait <= 0.0:
		# Носитель не обходит ящики и стены, а давит их.
		_crush_wait = 0.4
		Cover.hurt_all(get_tree(), global_position, CRUSH_RADIUS, 1000)
		get_tree().call_group("map_ruin", "hurt_at", global_position + Vector3.UP, CRUSH_RADIUS, CRUSH_POWER)
	_shield_wait -= delta
	if _shield_wait <= 0.0:
		_shield_wait = SHIELD_TIME + SHIELD_PAUSE / Difficulty.get_value("rate")
		ward(SHIELD_TIME)
	_launch_wait -= delta * Difficulty.get_value("rate")
	if _launch_wait <= 0.0:
		_launch_wait = LAUNCH_GAP
		_launch()


## Выпускает звено. Счёт волны оно не меняет: это подмога сверх волны.
func _launch() -> void:
	var waves: DefenseWaves = get_tree().get_first_node_in_group("wave_manager") as DefenseWaves
	# Удалённый враг — уже не Robot: с точным типом фильтр падал с ошибкой.
	var alive: Array[Robot] = []
	for item: Variant in _brood:
		if is_instance_valid(item) and item.health.is_alive():
			alive.append(item)
	_brood = alive
	var room: int = mini(BROOD_LIMIT - _brood.size(), LAUNCH_TOTAL - _launched)
	if waves == null or room <= 0 or get_tree().get_nodes_in_group("enemies").size() >= DefenseWaves.LIVE_LIMIT - 10:
		return
	# Каждый третий вылет — боевой вертолёт, остальные — дроны.
	_flights += 1
	var is_heavy: bool = _flights % 3 == 0
	for i in 1 if is_heavy else mini(LAUNCH_COUNT, room):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var robot: Robot = waves.send_extra("gunship" if is_heavy else "drone", global_position + _visual.global_basis.x.normalized() * side * (3.0 + i))
		robot.team = team
		_brood.append(robot)
		_launched += 1
	_show_launch.rpc()


@rpc("authority", "call_local", "reliable")
func _show_launch() -> void:
	if Network.mode == Network.Mode.SERVER or _hull == null:
		return
	for side: float in [-1.0, 1.0]:
		Blast.burst(get_parent(), _hull.global_transform * Vector3(side * 2.4, -0.3, 0.0), 0.5)
	var sound := AudioStreamPlayer3D.new()
	sound.stream = LAUNCH_SOUND
	sound.bus = &"SFX"
	sound.unit_size = 22.0
	sound.max_distance = 160.0
	sound.pitch_scale = 0.7
	add_child(sound)
	sound.position.y = BODY
	sound.play()
	sound.finished.connect(sound.queue_free)


# --- Вид ---

func _move_parts(delta: float, speed: float, _turned: float) -> void:
	if _hull == null:
		return
	# Вошедший посреди боя застал бы погибшего носителя стоящим: прячем его.
	if not health.is_alive():
		_visual.hide()
		return
	_show_shield(delta)
	var frame: Transform3D = _model.global_transform
	var lead: Vector3 = Vector3(velocity.x, 0.0, velocity.z) * STEP_TIME * 1.1
	var lift: float = 0.0
	for leg: Dictionary in _legs:
		var home: Vector3 = frame * leg.home
		if leg.foot == Vector3.INF or leg.foot.distance_to(home) > STEP_LENGTH * 3.0:
			leg.foot = home
			leg.step = 1.0
		if leg.step >= 1.0 and leg.foot.distance_to(home) > STEP_LENGTH and _can_step(leg.group):
			leg.from = leg.foot
			leg.step = 0.0
		if leg.step < 1.0:
			leg.step = minf(leg.step + delta / STEP_TIME, 1.0)
			var to: Vector3 = home + lead * (1.0 - leg.step)
			leg.foot = leg.from.lerp(to, smoothstep(0.0, 1.0, leg.step)) + Vector3.UP * sin(leg.step * PI) * STEP_HEIGHT
			lift += sin(leg.step * PI)
			if leg.step >= 1.0:
				_put_foot(leg.foot)
		_bend(leg, frame.affine_inverse() * leg.foot)
	# Корпус чуть приседает на каждом шаге и покачивается на ходу.
	_hull.position.y = lerpf(_hull.position.y, BODY - lift * 0.12, minf(delta * 6.0, 1.0))
	_hull.rotation.z = lerpf(_hull.rotation.z, sin(Time.get_ticks_msec() * 0.0016) * 0.012 * clampf(absf(speed), 0.0, 1.0), minf(delta * 4.0, 1.0))


## Шагают накрест: пока одна пара в воздухе, другая стоит.
func _can_step(group: int) -> bool:
	return not _legs.any(func(leg: Dictionary) -> bool: return leg.group != group and leg.step < 0.8)


func _put_foot(point: Vector3) -> void:
	CameraShake.add(get_viewport().get_camera_3d(), point, 0.3)
	GroundMarks.add_step(self, point, randf() * TAU, 3.0)
	if not _walk_sound.playing:
		_walk_sound.play()


## Сгибает ногу так, чтобы ступня встала в точку (в размерах модели), а колено ушло вперёд.
func _bend(leg: Dictionary, foot: Vector3) -> void:
	var hip: Vector3 = leg.hip
	var way: Vector3 = foot + Vector3.UP * 0.5 - hip
	var length: float = clampf(way.length(), 1.0, THIGH + SHIN - 0.02)
	var forward: Vector3 = way.normalized()
	var bend: float = acos(clampf((THIGH * THIGH + length * length - SHIN * SHIN) / (2.0 * THIGH * length), -1.0, 1.0))
	var thigh_way: Vector3 = forward.rotated(Vector3.RIGHT, bend)
	var knee: Vector3 = hip + thigh_way * THIGH
	var shin_way: Vector3 = (hip + forward * length - knee).normalized()
	leg.thigh.transform = Transform3D(_aim(thigh_way), hip)
	leg.shin.transform = Transform3D(_aim(shin_way), knee)
	leg.pad.position = hip + forward * length - Vector3.UP * 0.5


## Поворот, при котором ось X детали смотрит вдоль ноги.
func _aim(way: Vector3) -> Basis:
	var side: Vector3 = Vector3.RIGHT.slide(way).normalized()
	return Basis(way, side.cross(way), side)


func _build(root: Node3D) -> void:
	var kit: Node = MODEL.instantiate()
	_hull = Node3D.new()
	_hull.name = "Hull"
	_hull.position.y = BODY
	root.add_child(_hull)
	_take(kit, "Hull", _hull, false)
	# Ноги: бедро, голень и ступня. Левые — зеркальные.
	for i in 4:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var end: float = -1.0 if i < 2 else 1.0
		var thigh := Node3D.new()
		var shin := Node3D.new()
		var pad := Node3D.new()
		for part: Node3D in [thigh, shin, pad]:
			root.add_child(part)
		_take(kit, "Thigh", thigh, side < 0.0)
		_take(kit, "Shin", shin, side < 0.0)
		_take(kit, "Pad", pad, false)
		_legs.append({
			"thigh": thigh, "shin": shin, "pad": pad,
			"hip": Vector3(side * HIP.x, HIP.y, end * HIP.z),
			"home": Vector3(side * FOOT.x, 0.0, end * FOOT.z),
			"group": 0 if (i == 0 or i == 3) else 1,
			"foot": Vector3.INF, "from": Vector3.ZERO, "step": 1.0,
		})
	kit.free()


## Берёт деталь из модели и красит её. На выделенном сервере модели нет: остаётся пустой узел.
func _take(kit: Node, part_name: String, parent: Node3D, is_mirrored: bool) -> void:
	var source: MeshInstance3D = kit.get_node_or_null(part_name) as MeshInstance3D
	if source == null or source.mesh == null or Network.mode == Network.Mode.SERVER:
		return
	var part := MeshInstance3D.new()
	part.mesh = source.mesh
	if is_mirrored:
		part.scale.z = -1.0
	for i in part.mesh.get_surface_count():
		var look: Material = part.mesh.surface_get_material(i)
		part.set_surface_override_material(i, _get_looks().get(look.resource_name if look else "", _get_looks()["plate"]))
	parent.add_child(part)


## Четыре краски модели: броня, тёмные узлы, латунь и свет. Одни на всех носителей.
static func _get_looks() -> Dictionary:
	if not _looks.is_empty():
		return _looks
	# Краска и ширина листа. Броня — в две краски с красными метками.
	for row: Array in [["plate", Color(0.235, 0.245, 0.26), 1.15], ["dark", Color(0.07, 0.073, 0.08), 0.6], ["trim", Color(0.4, 0.19, 0.04), 50.0]]:
		var metal := ShaderMaterial.new()
		metal.shader = SHADER
		metal.set_shader_parameter("paint", row[1])
		metal.set_shader_parameter("panel", row[2])
		if row[0] == "plate":
			metal.set_shader_parameter("paint_b", Color(0.1, 0.108, 0.12))
			metal.set_shader_parameter("paint_c", Color(0.33, 0.045, 0.02))
			metal.set_shader_parameter("dirt", 1.0)
			metal.set_shader_parameter("share_b", 0.36)
			metal.set_shader_parameter("share_c", 0.07)
		_looks[row[0]] = metal
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.1, 0.01, 0.0)
	glow.emission_enabled = true
	glow.emission = RED_GLOW
	glow.emission_energy_multiplier = 5.0
	glow.set_meta(Toaster.KEEP, true)
	_looks["glow"] = glow
	return _looks
