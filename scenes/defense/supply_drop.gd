class_name SupplyDrop
extends Node3D
## Груз с неба. Чтобы открыть, постой рядом. Чем дольше ждёшь, тем больше
## риск: груз пропадает, а враги тем временем идут к базе.
## Кто стоит рядом, решает сервер, остальные только показывают.

const MODEL: PackedScene = preload("res://assets/models/shared/supply_pod.glb")
const RING: Shader = preload("res://scenes/defense/range_ring.gdshader")
const LAND_SOUND: AudioStream = preload("res://assets/audio/cover_break.wav")
const RADIUS: float = 3.0
const OPEN_TIME: float = 3.0
## Сколько секунд груз летит с неба: сначала падает с огненным хвостом, потом тормозит двигателем.
const FALL_TIME: float = 3.4
const FALL_HEIGHT: float = 150.0
## С какой высоты и на какой доле пути включается торможение.
const BRAKE_HEIGHT: float = 24.0
const BRAKE_PART: float = 0.42
const LIFE_TIME: float = 40.0
## Дальний груз ждёт дольше: до него ещё добежать.
const EXTRA_TIME: float = 30.0
const COLOR := Color(1.0, 0.78, 0.25)

var reward: int = 0

var _life_time: float = LIFE_TIME
var _time: float = 0.0
var _opened: float = 0.0
var _is_over: bool = false
var _pod: Node3D
var _title: Label3D
var _ring: MeshInstance3D
var _trail: Node3D
var _flame: JetFlame
## На сколько земля под грузом выше его точки.
var _ground: float = 0.0


static func launch(parent: Node, id: int, point: Vector3, value: int) -> void:
	var drop := SupplyDrop.new()
	# По имени игроки понимают, о каком грузе говорит сервер.
	drop.name = "Supply%d" % id
	drop.reward = value
	drop.position = point
	parent.add_child(drop)


func _ready() -> void:
	add_to_group("supplies")
	if position.length() > 45.0:
		_life_time += EXTRA_TIME
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if Network.mode == Network.Mode.SERVER:
		return
	_pod = MODEL.instantiate()
	add_child(_pod)
	_pod.position.y = FALL_HEIGHT
	_trail = BossArrival.add_trail(_pod, 1.5)
	_flame = JetFlame.create(0.5, 3.4, Color(1.0, 0.6, 0.2))
	# Струя смотрит вдоль +Z, а тормозить надо вниз.
	_flame.rotation.x = PI / 2.0
	_flame.position.y = 0.15
	_flame.set_power(0.0)
	_pod.add_child(_flame)
	_find_ground.call_deferred()
	_title = Label3D.new()
	_title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_title.fixed_size = true
	_title.pixel_size = 0.0009
	_title.font_size = 34
	_title.outline_size = 12
	_title.no_depth_test = true
	_title.modulate = COLOR
	_title.position.y = 2.6
	add_child(_title)
	_ring = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	var look := ShaderMaterial.new()
	look.shader = RING
	look.set_shader_parameter("color", COLOR)
	plane.material = look
	_ring.mesh = plane
	_ring.scale = Vector3.ONE * RADIUS
	_ring.position.y = 0.06
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_add_beam()


## Столб света: груз видно через всю карту.
func _add_beam() -> void:
	var beam := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.22
	tube.height = 50.0
	tube.cap_top = false
	tube.cap_bottom = false
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.albedo_color = Color(COLOR, 0.16)
	tube.material = glow
	beam.mesh = tube
	beam.position.y = 26.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)


func _physics_process(delta: float) -> void:
	if _is_over:
		return
	var was_falling: bool = _time < FALL_TIME
	_time += delta
	if was_falling:
		if _pod:
			_show_fall(minf(_time / FALL_TIME, 1.0))
		if _time >= FALL_TIME and _pod:
			_show_landing()
		return
	var is_near: bool = get_tree().get_nodes_in_group("player").any(func(hero: Player) -> bool:
		return hero.health.is_alive() and hero.global_position.distance_to(global_position) < RADIUS)
	_opened = clampf(_opened + (delta if is_near else -delta * 0.5), 0.0, OPEN_TIME)
	if _title:
		_title.text = "Открываю… %d%%" % roundi(_opened / OPEN_TIME * 100.0) if _opened > 0.0 else "ГРУЗ +%d\n%d с" % [reward, ceili(_life_time - _time)]
		_ring.scale = Vector3.ONE * RADIUS * (1.0 - 0.6 * _opened / OPEN_TIME)
	if not Network.is_host():
		return
	if (get_parent() as DefenseWaves).outcome != WaveManager.Outcome.NONE:
		_is_over = true
		_finish.rpc(false)
	elif _opened >= OPEN_TIME:
		_is_over = true
		(get_parent() as DefenseWaves).take_supply(reward)
		_finish.rpc(true)
	elif _time > _life_time and not is_near:
		_is_over = true
		_finish.rpc(false)


## Земля под грузом: уступ или плита могут быть выше его точки.
func _find_ground() -> void:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 2.5, global_position + Vector3.DOWN * 3.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if hit and hit.normal.y > 0.7:
		_ground = hit.position.y - global_position.y
		_ring.position.y = _ground + 0.06
		_title.position.y = _ground + 2.6


## share — пройденная доля пути. Сначала груз падает с хвостом пламени,
## у земли включает двигатель и садится мягко.
func _show_fall(share: float) -> void:
	var fall_part: float = 1.0 - BRAKE_PART
	var height: float
	if share < fall_part:
		height = lerpf(FALL_HEIGHT, BRAKE_HEIGHT, share / fall_part)
		_pod.rotation = Vector3(0.22, share * 5.0, 0.12)
	else:
		var braked: float = (share - fall_part) / BRAKE_PART
		height = BRAKE_HEIGHT * pow(1.0 - braked, 2.0)
		_pod.rotation = Vector3(0.22, fall_part * 5.0, 0.12) * (1.0 - smoothstep(0.0, 0.6, braked))
		if _trail:
			_trail.queue_free()
			_trail = null
		_flame.set_power(1.7 - braked * 0.6)
	_pod.position.y = _ground + height


func _show_landing() -> void:
	var point: Vector3 = global_position + Vector3.UP * _ground
	_pod.position.y = _ground
	_pod.rotation = Vector3.ZERO
	_flame.set_power(0.0)
	BossArrival.send_ring(get_parent(), point, 7.0, COLOR, 0.6)
	# Вспышки мелкие: посадка мягкая, груз должен остаться на виду.
	BossArrival.kick_dust(get_parent(), point, 2.2, 4, 0.28)
	BossArrival.flash(get_parent(), point + Vector3.UP, COLOR, 9.0, 0.5)
	CameraShake.add(get_viewport().get_camera_3d(), point, 0.45)
	# Груз чуть проседает и встаёт.
	var tween: Tween = create_tween()
	tween.tween_property(_pod, "scale", Vector3(1.12, 0.82, 1.12), 0.07)
	tween.tween_property(_pod, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var sound := AudioStreamPlayer3D.new()
	sound.stream = LAND_SOUND
	sound.bus = &"SFX"
	sound.unit_size = 16.0
	sound.max_distance = 120.0
	sound.finished.connect(sound.queue_free)
	add_child(sound)
	sound.play()


@rpc("authority", "call_local", "reliable")
func _finish(is_taken: bool) -> void:
	_is_over = true
	if _pod and is_taken:
		var hero: Player = Player.find_local(get_tree())
		# Кто был рядом, получает ещё и полный магазин.
		if hero and hero.global_position.distance_to(global_position) < RADIUS + 1.0:
			hero.gun.give(999)
			get_tree().call_group("progress", "count", "supplies")
		get_tree().call_group("hud", "show_news", "Груз наш: +%d кредитов" % reward, COLOR)
		Debris.throw_plates(self, global_position + Vector3.UP, 5, 0.5, Color(0.72, 0.4, 0.06), Vector3.UP * 3.0)
	elif _pod:
		Blast.burst(get_parent(), global_position + Vector3.UP * 0.5, 0.6)
	# Обломки живут в уровне, поэтому сам груз можно убрать сразу.
	await get_tree().create_timer(0.1, false).timeout
	queue_free()
