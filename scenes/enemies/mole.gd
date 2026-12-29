class_name Mole
extends WarMachine
## Крот: идёт под землёй, где его почти не ранить, и вылезает у самой дорогой башни.
## Пока бур в башне, она не стреляет. На виду он хрупкий: это время его бить.
## Если у команды есть бронепоезд, крот может заложить заряд под рельсы: поезд встанет.
## Модель — `counter_kit.glb` (deploy/air/counter.py).

const KIT: String = "res://assets/models/monsters/counter_kit.glb"
## Какую долю урона он получает под землёй.
const BURIED_SHARE: float = 0.3
const RISE_TIME: float = 1.1
## Сколько остаётся наверху после боя, прежде чем снова зарыться.
const UP_TIME: float = 2.2
const DEPTH: float = 3.0
## Подрыв рельсов: сколько закладывает и на сколько секунд встаёт поезд.
const MINE_TIME: float = 3.5
const HALT_TIME: float = 16.0
const RAIL_GAP: float = 5.0
const RAIL_CHANCE: float = 0.5
const STUN: float = 1.6

var _rig: Node3D
var _drill: Node3D
var _mound: MeshInstance3D
var _clods: CPUParticles3D
var _depth: float = 0.0
var _up_time: float = UP_TIME
var _rise_time: float = 0.0
var _mine_time: float = 0.0
var _wants_rail: bool = randf() < RAIL_CHANCE
var _buried_rest: float = 0.0


func _add_parts(shown: Node3D) -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	shown.add_child(_rig)
	if Network.mode == Network.Mode.SERVER:
		return
	var kit: Node = (load(KIT) as PackedScene).instantiate()
	add_kit_part(kit, "Mole", _rig)
	_drill = Node3D.new()
	_drill.position = (kit.get_node("Drill") as Node3D).position
	_rig.add_child(_drill)
	add_kit_part(kit, "Drill", _drill)
	kit.free()


func _physics_process(delta: float) -> void:
	super(delta)
	if state != State.DEAD and not Network.is_host():
		_set_buried(_motion.net_flags & FLAG_CLOAK != 0)


func take_damage(amount: int) -> void:
	if Network.is_host() and is_cloaked:
		_buried_rest += amount * BURIED_SHARE
		amount = floori(_buried_rest + 0.001)
		_buried_rest = maxf(_buried_rest - amount, 0.0)
	super(amount)


func _think(delta: float) -> void:
	if _rise_time > 0.0:
		_rise_time -= delta
		_move(Vector3.ZERO, delta)
		return
	if _mine_time > 0.0:
		_mine_time -= delta
		_move(Vector3.ZERO, delta)
		if _mine_time <= 0.0:
			_up_time = UP_TIME
			_blow_rail.rpc(global_position)
			var struck: ArmoredTrain = ArmoredTrain.find(get_tree())
			if struck:
				struck.halt(HALT_TIME)
		return
	if _wants_rail and absf(Vector2(global_position.x, global_position.z).length() - SkyLife.RAIL_RADIUS) < RAIL_GAP:
		_wants_rail = false
		var train: ArmoredTrain = ArmoredTrain.find(get_tree())
		if train and train.rank > 0 and not train.is_halted():
			_set_buried(false)
			_mine_time = MINE_TIME
			_show_mining.rpc()
			return
	super(delta)
	if state == State.ATTACK:
		_up_time = UP_TIME
		if is_cloaked:
			_set_buried(false)
			_rise_time = RISE_TIME
	else:
		_up_time -= delta
		if _up_time <= 0.0 and not is_cloaked and state == State.CHASE and is_on_floor():
			_set_buried(true)


func _is_waiting() -> bool:
	return _rise_time > 0.0 or _mine_time > 0.0 or super()


## Упёрся в щит: вылезает и бурит его на виду, иначе его было бы нечем достать.
func _strike_dome(dome: EnergyDome, point: Vector3) -> void:
	_set_buried(false)
	_up_time = UP_TIME
	super(dome, point)


## К башне спешит так же, как остальные к базе: иначе он приходил бы последним.
func _get_hurry() -> float:
	var chosen: PhysicsBody3D = _target
	_target = goal
	var factor: float = super()
	_target = chosen
	return factor


## Самая дорогая башня. Те, что под щитом, пропускаем: бур об него сломается.
## Пропускаем и те, к которым нет дороги: на крыше контейнера или на помосте.
func _choose_target() -> void:
	var best: Turret = null
	var best_score: float = -INF
	for turret: Turret in get_tree().get_nodes_in_group("turrets"):
		if turret.team == team or turret.is_mounted or not turret.health.is_alive() or _is_under_dome(turret.get_foot()) or not _has_road(turret.get_foot()):
			continue
		var score: float = turret.spent - global_position.distance_to(turret.get_foot())
		if score > best_score:
			best = turret
			best_score = score
	if best:
		_target = best
	else:
		super()


func _has_road(foot: Vector3) -> bool:
	var map: RID = _agent.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	var near: Vector3 = NavigationServer3D.map_get_closest_point(map, foot)
	return absf(near.y - foot.y) < 1.2 and Vector2(near.x - foot.x, near.z - foot.z).length() < attack_range + 1.0


func _is_under_dome(point: Vector3) -> bool:
	for dome: EnergyDome in get_tree().get_nodes_in_group("domes"):
		if dome.team != team and dome.is_up() and dome.global_position.distance_to(point) < dome.radius:
			return true
	return false


func _shoot() -> void:
	super()
	if _target is Turret:
		_grind.rpc(_target.get_foot())


## Бур в башне: она молчит, летят искры.
@rpc("authority", "call_local", "unreliable")
func _grind(foot: Vector3) -> void:
	for turret: Turret in get_tree().get_nodes_in_group("turrets"):
		if turret.team != team and turret.get_foot().distance_to(foot) < 1.0:
			turret.stun(STUN)
	if Network.mode != Network.Mode.SERVER:
		var way: Vector3 = (global_position - foot).normalized()
		Impact.burst(get_tree(), foot + way * 1.2 + Vector3.UP, way, 2.0)


@rpc("authority", "call_local", "reliable")
func _show_mining() -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	_charge_sound.play()
	DangerZone.show_at(get_parent(), global_position, 4.0, MINE_TIME)
	get_tree().call_group("hud", "show_news", tr("КРОТ минирует рельсы! Убей его, или поезд встанет"), Color(1.0, 0.8, 0.25))


@rpc("authority", "call_local", "reliable")
func _blow_rail(point: Vector3) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	Blast.burst(get_parent(), point + Vector3.UP * SkyLife.RAIL_HEIGHT * 0.5, 3.0)
	Blast.burst(get_parent(), point + Vector3.UP, 2.0)
	CameraShake.add(get_viewport().get_camera_3d(), point, 1.0)


## Зарылся или вылез. Поле «невидим» то же, что у фантома: башни видят бугор только вблизи.
func _set_buried(value: bool) -> void:
	if value == is_cloaked:
		return
	is_cloaked = value
	set_collision_mask_value(2, not value)
	if Network.mode == Network.Mode.SERVER:
		return
	if value:
		for child: Node in get_children():
			if child is HealthBar:
				child.hide()
	GroundMarks.add_crater(self, global_position, 1.6)
	Blast.burst(get_parent(), global_position + Vector3.UP * 0.3, 0.7)


func _move_parts(delta: float, speed: float, _turned: float) -> void:
	if _rig == null:
		return
	_depth = move_toward(_depth, 1.0 if is_cloaked else 0.0, delta / RISE_TIME * 1.4)
	_rig.position.y = -DEPTH * _depth
	# Лезет из земли носом вверх.
	_rig.rotation.x = sin(_depth * PI) * (0.55 if not is_cloaked else -0.45)
	if _drill:
		_drill.rotate_z((5.0 if state != State.ATTACK else 16.0) * delta)
	if _mound == null:
		_make_mound()
	_mound.visible = _depth > 0.05
	_mound.scale = Vector3(1.0, 0.85 + sin(_age * 9.0) * 0.12, 1.0) * maxf(_depth, 0.05)
	_mound.rotation.y = _visual.rotation.y
	_clods.emitting = _depth > 0.3 and absf(speed) > 0.5 or _rise_time > 0.0


func _make_mound() -> void:
	# Краска камней карты: у каждого вида местности бугор своего цвета.
	var look: Material = load("res://scenes/defense/rock_small.tres")
	var ball := SphereMesh.new()
	ball.radius = 1.5
	ball.height = 1.5
	ball.is_hemisphere = false
	ball.radial_segments = 9
	ball.rings = 4
	ball.material = look
	_mound = MeshInstance3D.new()
	_mound.mesh = ball
	add_child(_mound)
	# Комья вокруг: гладкий бугор издали читался как дыра.
	var lump := SphereMesh.new()
	lump.radius = 0.45
	lump.height = 0.7
	lump.radial_segments = 6
	lump.rings = 2
	lump.material = look
	for i in 14:
		var piece := MeshInstance3D.new()
		piece.mesh = lump
		var angle: float = TAU * i / 14.0
		piece.position = Vector3(sin(angle), 0.0, cos(angle)) * randf_range(0.9, 1.6) + Vector3.UP * randf_range(0.0, 0.35)
		piece.rotation = Vector3(randf(), randf() * TAU, randf())
		piece.scale = Vector3.ONE * randf_range(0.5, 1.2)
		_mound.add_child(piece)
	var clod := BoxMesh.new()
	clod.size = Vector3.ONE * 0.2
	clod.material = look
	_clods = CPUParticles3D.new()
	_clods.mesh = clod
	_clods.amount = 18
	_clods.lifetime = 0.8
	_clods.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_clods.emission_sphere_radius = 1.1
	_clods.direction = Vector3.UP
	_clods.spread = 45.0
	_clods.initial_velocity_min = 2.0
	_clods.initial_velocity_max = 5.0
	_clods.scale_amount_min = 0.4
	_clods.scale_amount_max = 1.5
	_clods.emitting = false
	add_child(_clods)


func _show_death() -> void:
	is_cloaked = false
	if _rig:
		_rig.position.y = 0.0
		_rig.rotation.x = 0.0
	if _mound:
		_mound.hide()
		_clods.emitting = false
	super()
