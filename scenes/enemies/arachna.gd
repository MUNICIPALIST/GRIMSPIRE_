class_name Arachna
extends Boss
## Арахна — босс-паук. Шесть ног шагают сами: каждая ступня стоит на земле,
## пока тело не уйдёт далеко, потом переступает.
## 1 — щит держат два кокона на брюхе, из них лезут пауки;
## 2 — импульс отключает башни, а по земле идёт волна;
## 3 — прыгает на героя и водит лазером.

const EMP_RANGE: float = 24.0
const EMP_TIME: float = 7.0
const JUMP_TIME: float = 1.25
const JUMP_RADIUS: float = 5.0
## Устройство ног в размерах модели: плечо, бедро и голень.
const HIP_X: float = 0.12
const HIP_Z: Array[float] = [-0.12, 0.0, 0.12]
const THIGH: float = 0.26
const SHIN: float = 0.37
const FOOT_X: Array[float] = [0.4, 0.47, 0.4]
const FOOT_Z: Array[float] = [-0.34, 0.02, 0.36]
const STEP_TIME: float = 0.2
const STEP_LENGTH: float = 0.13
const STEP_HEIGHT: float = 0.13
## Ступня ищет землю не дальше этого от уровня тела, в метрах при обычном росте: на ящики не лезет.
const REACH_UP: float = 1.3
## Корпус на пружине: жёсткость и затухание, и на сколько проседает за каждую поднятую лапу.
const SPRING: float = 70.0
const DAMPING: float = 9.0
const SAG: float = 0.011

var _jump_wait: float = 6.0
var _jump_left: float = 0.0
var _emp_wait: float = 4.0
var _ring_wait: float = 5.0
## Кольцо плевков: снарядов по кругу и радиус круга.
const RING_SHOTS: int = 8
const RING_RADIUS: float = 7.5
var _legs: Array[Dictionary] = []
## Узел, в котором лежат тело и ноги: его качает походка, клипы его не трогают.
var _rig: Node3D
var _rig_drop: float = 0.0
var _rig_speed: float = 0.0
var _rig_lean: Vector2 = Vector2.ZERO
var _last_way: Vector3 = Vector3.ZERO
var _was_in_air: bool = false


func _init() -> void:
	boss_name = "АРАХНА"
	shield_word = "коконы"
	shield_shout = "КОКОН ЛОПНУЛ"
	intro_hint = "Щит держат два светящихся кокона на брюхе. Заходи сзади"
	phase_shouts = ["ФАЗА 2: ОНА ГЛУШИТ БАШНИ!", "ФАЗА 3: ОНА ПРЫГАЕТ — ОТБЕГАЙ!"]
	parts = [Vector3(-1.17, 3.06, 2.88), Vector3(1.17, 3.06, 2.88), Vector3(-0.85, 3.6, -1.7), Vector3(0.85, 3.6, -1.7)]
	arrival = Arrival.BURROW
	part_names = ["EggL", "EggR", "GunL", "GunR"]
	part_radius = 0.8
	escorts = ["swarmer", "swarmer", "swarmer", "swarmer", "swarmer", "swarmer"]
	can_dash = false


func _prepare_model() -> void:
	super()
	_find_legs()


## В энциклопедии ноги просто стоят: шагать там некому.
func pose_model(shown: Node3D) -> void:
	_model = shown
	_find_legs()
	var body: Vector3 = _model.get_node(_path_to_hips()).position - Vector3(0, 0.28, 0)
	for leg: Dictionary in _legs:
		_bend(leg, leg.home, body)


func _find_legs() -> void:
	_rig = _model.find_child("Hips", true, false).get_parent()
	for i in 6:
		var side: float = -1.0 if i < 3 else 1.0
		var row: int = i % 3
		_legs.append({
			"thigh": _model.find_child("Thigh%s%d" % ["L" if i < 3 else "R", row], true, false),
			"shin": _model.find_child("Shin%s%d" % ["L" if i < 3 else "R", row], true, false),
			"hip": Vector3(side * HIP_X, 0.27, HIP_Z[row]),
			"home": Vector3(side * FOOT_X[row], 0.0, FOOT_Z[row]),
			# Ноги шагают тройками, как у жука.
			"group": (row + (0 if i < 3 else 1)) % 2,
			"foot": Vector3.INF, "from": Vector3.ZERO, "ground": 0.0, "step": 1.0,
		})


## Стоит на ногах, поэтому обычные шаги не нужны: их звук даёт каждая ступня.
func _stomp(_delta: float) -> void:
	pass


## Ноги считаются на шаге физики, вместе с телом: между шагами движок сглаживает их разом,
## и ступни не дрожат.
func _physics_process(delta: float) -> void:
	super(delta)
	if _visual.visible and Network.mode != Network.Mode.SERVER:
		_move_legs(delta)


func _move_legs(delta: float) -> void:
	var frame: Transform3D = _model.global_transform
	var size: float = frame.basis.get_scale().x
	var is_dead: bool = state == State.DEAD
	var in_air: bool = _visual.position.y > 0.6
	# Чем быстрее идёт (для своего роста), тем чаще шаг: иначе лапа не успевает и её тащит по земле.
	var pace: float = Vector2(velocity.x, velocity.z).length() * 9.0 / size
	var step_time: float = STEP_TIME * clampf(1.9 / maxf(pace, 0.1), 0.5, 1.0)
	var lead: Vector3 = Vector3(velocity.x, 0, velocity.z) * step_time * 1.7
	for leg: Dictionary in _legs:
		var home: Vector3 = frame * leg.home
		if in_air or is_dead:
			# В полёте и после гибели ноги поджаты.
			var tucked: Vector3 = frame * (leg.home * Vector3(0.62, 1, 0.62) + Vector3.UP * (0.02 if is_dead else -0.06))
			leg.foot = tucked if leg.foot == Vector3.INF else leg.foot.lerp(tucked, minf(delta * 14.0, 1.0))
			leg.ground = home.y
			leg.step = 1.0
		else:
			var is_lost: bool = leg.foot == Vector3.INF or _was_in_air
			var gap: float = 0.0 if is_lost else ((leg.foot - home) * Vector3(1, 0, 1)).length()
			if is_lost or gap > size * 0.6:
				leg.ground = _find_ground(home, size)
				leg.foot = Vector3(home.x, leg.ground, home.z)
				leg.step = 1.0
			elif leg.step >= 1.0 and gap > size * STEP_LENGTH and _can_step(leg.group):
				leg.from = leg.foot
				leg.step = 0.0
				leg.ground = _find_ground(home + lead, size)
			if leg.step < 1.0:
				leg.step = minf(leg.step + delta / step_time, 1.0)
				var to: Vector3 = home + lead * (1.0 - leg.step)
				to.y = leg.ground
				leg.foot = leg.from.lerp(to, smoothstep(0.0, 1.0, leg.step)) + Vector3.UP * sin(leg.step * PI) * STEP_HEIGHT * size
				if leg.step >= 1.0:
					_put_foot(leg.foot)
	_sway(delta, frame, size, in_air or is_dead)
	var body: Vector3 = _rig.get_node("Hips").position - Vector3(0, 0.28, 0)
	var inside: Transform3D = _rig.global_transform.affine_inverse()
	for leg: Dictionary in _legs:
		_bend(leg, inside * leg.foot, body)


## Высота земли под ступнёй. Слишком высокое и слишком низкое не считается: нога встаёт вровень с телом.
func _find_ground(point: Vector3, size: float) -> float:
	var reach: float = REACH_UP * size / 9.0
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * reach, point + Vector3.DOWN * reach, 1 | 32)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else point.y


## Корпус держится на ногах: клонится по земле под ступнями, проседает, пока лапы в воздухе,
## клюёт при разгоне и пружинит после прыжка.
func _sway(delta: float, frame: Transform3D, size: float, is_free: bool) -> void:
	var step: float = minf(delta, 0.04)
	if is_free:
		_was_in_air = true
		_rig_drop = lerpf(_rig_drop, 0.0, minf(step * 6.0, 1.0))
		_rig_speed = 0.0
		_rig_lean = _rig_lean.lerp(Vector2.ZERO, minf(step * 6.0, 1.0))
	else:
		if _was_in_air:
			# Приземлилась: корпус по инерции идёт вниз.
			_was_in_air = false
			_rig_speed = -0.75
		var wish: float = 0.0
		var pitch: float = 0.0
		var roll: float = 0.0
		for leg: Dictionary in _legs:
			var height: float = (leg.ground - frame.origin.y) / size
			wish += height / 6.0 - (SAG if leg.step < 1.0 else 0.0)
			pitch -= height * signf(leg.home.z) / 4.0 / absf(FOOT_Z[0])
			roll += height * signf(leg.home.x) / 6.0 / FOOT_X[0]
			# Поднятая лапа не держит: корпус кренится в её сторону.
			if leg.step < 1.0:
				roll -= signf(leg.home.x) * 0.012
		_rig_speed += ((wish - _rig_drop) * SPRING - _rig_speed * DAMPING) * step
		_rig_drop = clampf(_rig_drop + _rig_speed * step, -0.11, 0.12)
		# Разгон: нос вверх, торможение: нос вниз.
		var way: Vector3 = _visual.global_basis.orthonormalized().inverse() * Vector3(velocity.x, 0, velocity.z)
		pitch -= clampf((way.z - _last_way.z) / maxf(step, 0.001) * 0.012, -0.1, 0.1)
		_last_way = way
		_rig_lean = _rig_lean.lerp(Vector2(clampf(pitch, -0.3, 0.3), clampf(roll, -0.3, 0.3)), minf(step * 7.0, 1.0))
	_rig.position = Vector3(0, _rig_drop, 0)
	_rig.rotation = Vector3(_rig_lean.x, 0, _rig_lean.y)


## Другая тройка сейчас в воздухе — ждём, пока встанет.
func _can_step(group: int) -> bool:
	return not _legs.any(func(leg: Dictionary) -> bool: return leg.group != group and leg.step < 0.75)


func _put_foot(point: Vector3) -> void:
	CameraShake.add(get_viewport().get_camera_3d(), point, 0.16)
	GroundMarks.add_step(self, point, randf() * TAU, 1.6)
	if not _walk_sound.playing:
		_walk_sound.play(randf() * 0.5)


## Сгибает ногу так, чтобы её конец оказался в нужной точке, а колено — сверху.
func _bend(leg: Dictionary, foot: Vector3, body: Vector3) -> void:
	var hip: Vector3 = leg.hip + body
	var way: Vector3 = foot - hip
	var length: float = clampf(way.length(), 0.13, THIGH + SHIN - 0.004)
	var forward: Vector3 = way.normalized()
	var flat: Vector3 = Vector3(way.x, 0, way.z).normalized()
	# Ступня ровно под бедром или тело сплющено (выход из ворот): оси сгиба нет.
	if flat.length_squared() < 0.5 or not way.is_finite():
		return
	var axis: Vector3 = flat.cross(Vector3.UP).normalized()
	var bend: float = acos(clampf((THIGH * THIGH + length * length - SHIN * SHIN) / (2.0 * THIGH * length), -1.0, 1.0))
	var thigh_way: Vector3 = forward.rotated(axis, bend)
	var knee: Vector3 = hip + thigh_way * THIGH
	var shin_way: Vector3 = (hip + forward * length - knee).normalized()
	var thigh := Transform3D(Basis(thigh_way, axis.cross(thigh_way), axis), hip)
	var shin := Transform3D(Basis(shin_way, axis.cross(shin_way), axis), knee)
	leg.thigh.transform = thigh
	leg.shin.transform = thigh.affine_inverse() * shin


## Ракетницы ставим на ровный корпус: иначе они навсегда остались бы с его наклоном.
func _add_pods() -> void:
	var lean: Transform3D = _rig.transform
	_rig.transform = Transform3D.IDENTITY
	super()
	_rig.transform = lean


func _get_pod_home() -> Node3D:
	return _model.find_child("Hips", true, false)


func _path_to_hips() -> NodePath:
	return _model.get_path_to(_model.find_child("Hips", true, false))


# --- Удары ---

func _use_powers(delta: float) -> void:
	_jump_wait -= delta
	_emp_wait -= delta
	_ring_wait -= delta
	if _ring_wait <= 0.0:
		var caught: Player = _find_victim(60.0)
		_ring_wait = (15.0 if _phase == 1 else 10.0) / Difficulty.get_value("rate") if caught else 1.0
		if caught:
			_spit_ring.rpc(caught.global_position, _get_power(3))
	if _phase >= 2 and _emp_wait <= 0.0:
		_emp_wait = 16.0 / Difficulty.get_value("rate")
		_stagger_time = 0.8
		_launch_emp.rpc(global_position + Vector3.UP * 2.5)
	if _phase == 2 and _wave_wait <= 0.0:
		_wave_wait = WAVE_INTERVAL * 1.3 / Difficulty.get_value("rate")
		if _find_victim(WAVE_RANGE):
			_stagger_time = 0.6
			_launch_wave.rpc(global_position, _get_power(3))
	if _phase >= 3 and _laser_wait <= 0.0:
		var victim: Player = _find_victim(LASER_RANGE)
		_laser_wait = LASER_INTERVAL * 1.2 / Difficulty.get_value("rate") if victim else 1.0
		if victim:
			_stagger_time = BossLaser.WARNING + BossLaser.SWEEP
			_jump_wait = maxf(_jump_wait, _stagger_time + 1.0)
			_launch_laser.rpc(victim.global_position, [-1.0, 1.0].pick_random(), _get_power(2))
	elif _jump_wait <= 0.0:
		_jump_wait = (6.5 if _phase >= 3 else 12.0) / Difficulty.get_value("rate")
		var prey: Player = _find_victim(40.0)
		if prey and prey.global_position.distance_to(global_position) > 7.0:
			var point: Vector3 = NavigationServer3D.map_get_closest_point(_agent.get_navigation_map(), prey.global_position)
			# На крыши и ящики не прыгает: оттуда она «висела» в воздухе.
			if point.distance_to(prey.global_position) < 5.0 and absf(point.y - global_position.y) < 1.5:
				_jump.rpc(point)


## Кольцо кислоты вокруг героя, потом плевок в середину: выход один — прыжком наружу.
@rpc("authority", "call_local", "reliable")
func _spit_ring(center: Vector3, power: int) -> void:
	_play_once("Attack")
	for i in RING_SHOTS + 1:
		var angle: float = TAU * i / RING_SHOTS
		var point: Vector3 = center + (Vector3(cos(angle), 0, sin(angle)) * RING_RADIUS if i < RING_SHOTS else Vector3.ZERO)
		var time: float = 1.5 + i * 0.07 if i < RING_SHOTS else 2.9
		var shell: MortarShell = MortarShell.create()
		shell.is_real = Network.is_host()
		shell.team = team
		shell.hero_damage = power
		shell.shooter_title = get_title()
		shell.radius = 3.4
		shell.flight_time = time
		get_parent().add_child(shell)
		shell.launch(get_aim_point() + Vector3.UP * 1.5, point, 0)
		DangerZone.show_at(get_parent(), point, 3.4, time)


@rpc("authority", "call_local", "reliable")
func _launch_emp(point: Vector3) -> void:
	_play_once("Look")
	EmpWave.start(get_parent(), point, EMP_RANGE, EMP_TIME, team)


## Прыжок на героя: красный круг, полёт по дуге и удар.
@rpc("authority", "call_local", "reliable")
func _jump(point: Vector3) -> void:
	_play_once("Attack")
	DangerZone.show_at(get_parent(), point, JUMP_RADIUS, JUMP_TIME)
	_stagger_time = maxf(_stagger_time, JUMP_TIME + 0.5)
	var tween: Tween = create_tween()
	tween.tween_property(_visual, "position:y", 9.0, JUMP_TIME * 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_visual, "position:y", 0.0, JUMP_TIME * 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if Network.is_host():
		velocity = Vector3.ZERO
		var glide: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		glide.tween_property(self, "global_position", point + Vector3.UP * 0.1, JUMP_TIME)
	await tween.finished
	if state == State.DEAD:
		return
	Blast.burst(get_parent(), global_position, 2.2)
	CameraShake.add(get_viewport().get_camera_3d(), global_position, 0.9)
	Debris.throw_plates(get_parent(), global_position, 8, 1.4, Color(0.6, 0.62, 0.66), Vector3.UP * 5.0)
	if Network.is_host():
		Team.hurt_by_mob(get_tree(), global_position, JUMP_RADIUS, team, _get_power(5), get_title())
		Cover.hurt_all(get_tree(), global_position, JUMP_RADIUS, 1000)


## Ноги подламываются: туша оседает на брюхо и заваливается набок.
func _collapse(_body: AABB, side: float) -> void:
	var fall: Tween = create_tween().set_parallel()
	fall.tween_property(_visual, "scale:y", _visual.scale.y * 0.5, DEATH_FALL).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_property(_visual, "rotation:z", side * 0.2, DEATH_FALL)
	fall.tween_property(_visual, "rotation:x", 0.08, DEATH_FALL)
