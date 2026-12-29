class_name AllyTank
extends AllyUnit
## Танк отряда: едет по карте проходов, бьёт из пушки разрывным и строчит из пулемёта.
## По летающим из пушки не попасть, для них — только пулемёт.

const REACH: float = 52.0
const GUN_REACH: float = 30.0
const RELOAD: float = 2.6
const SHELL_DAMAGE: float = 16.0
const SHELL_BLAST: float = 4.2
const SHELL_SPEED: float = 46.0
const GUN_INTERVAL: float = 0.22
const GUN_DAMAGE: float = 1.0
const TURN: float = 1.5
const TURRET_TURN: float = 1.9
## Меньше танка игрока: иначе не разойдётся с башнями.
const SIZE: float = 0.72
const TURRET := Vector3(0.0, 1.4, -0.15)
const PITCH := Vector3(0.0, 0.4, -1.3)
const REPATH: float = 2.4
const MODEL: PackedScene = preload("res://assets/models/vehicles/tank.glb")
const CANNON: AudioStream = preload("res://assets/audio/tank_cannon.wav")
const GUN: AudioStream = preload("res://assets/audio/rover_shoot.wav")

static var _paints: Dictionary[Material, ShaderMaterial] = {}

var _reload: float = 1.5
var _gun_wait: float = 0.0
var _look_wait: float = 0.0
var _target: Robot
var _path := PackedVector3Array()
var _next: int = 0
var _path_wait: float = 0.0
var _path_goal := Vector3.INF
var _speed: float = 0.0
var _up := Vector3.UP
var _stuck: float = 0.0
var _turret: Node3D
var _barrels: Node3D
var _muzzle: Node3D
var _barrel_home: float = 0.0
var _tracks: TankTracks
var _last_yaw: float = 0.0
var _kick: float = 0.0


func _init() -> void:
	super()
	kind = Kind.TANK
	base_health = 240
	radius = 2.2
	is_flying = false
	top_speed = 7.5
	var box := BoxShape3D.new()
	box.size = Vector3(2.7, 2.0, 4.4)
	_shape.shape = box
	_shape.position.y = 1.1


## В здание танк не заезжает.
func _can_chase(robot: Robot) -> bool:
	return robot.is_flying or not Building.covers(get_tree(), robot.global_position, 0.5)


## Гоняется за наземными, летающих сбивает попутно.
func _get_taste(robot: Robot) -> float:
	return 6.0 if robot.is_flying else 1.0


func _get_eye() -> Vector3:
	return global_position + Vector3.UP * 1.8 * SIZE


func _act(delta: float) -> void:
	_reload -= delta
	_gun_wait -= delta
	_look_wait -= delta
	var eye: Vector3 = _get_eye()
	if _look_wait <= 0.0:
		_look_wait = randf_range(0.9, 1.1) * 0.3
		_target = _find_target(REACH, eye)
	if not is_instance_valid(_target) or not _target.health.is_alive():
		_target = null
	if is_instance_valid(_prey) and _prey.health.is_alive() and _flat(_prey.global_position - global_position).length() < 25.0:
		_watch_blind(_target != null, delta)
	else:
		_blind = 0.0
	_drive(_get_goal(), delta)
	if _target == null:
		aim = Vector2(rotate_toward(aim.x, yaw, TURRET_TURN * delta), move_toward(aim.y, 0.0, delta))
		return
	var point: Vector3 = _target.get_aim_point()
	var gap: float = eye.distance_to(point)
	if not _target.is_flying:
		point += _flat(_target.velocity) * gap / SHELL_SPEED
	if _aim_at(point, eye, TURRET_TURN, delta) > 0.07:
		return
	if _reload <= 0.0 and not _target.is_flying:
		_reload = RELOAD
		var ground: Vector3 = _target.global_position + _flat(point - _target.get_aim_point())
		squad.send_shot(self, [ground, Vector3(maxf(gap / SHELL_SPEED, 0.12), 0, 0)])
	elif _gun_wait <= 0.0 and gap < GUN_REACH:
		_gun_wait = GUN_INTERVAL
		squad.send_shot(self, [_shoot(_target, eye, GUN_DAMAGE)])


## Куда ехать: на рубеж для стрельбы, а без врагов — на своё место.
func _get_goal() -> Vector3:
	if _prey and is_instance_valid(_prey) and _prey.health.is_alive() and not _prey.is_flying:
		var gap: float = _flat(_prey.global_position - global_position).length()
		if gap < REACH * 0.6 and _target:
			return global_position
		return _prey.global_position
	return squad.get_ground_post(self)


func _drive(goal: Vector3, delta: float) -> void:
	var map: RID = get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return
	_path_wait -= delta
	var is_there: bool = _flat(goal - global_position).length() < 2.5
	if not is_there and (_path_wait <= 0.0 or (_path_goal.distance_to(goal) > 12.0 and _path_wait < REPATH - 0.6)):
		_path_wait = REPATH + index * 0.3
		_path_goal = goal
		_path = NavigationServer3D.map_get_path(map, global_position, goal, true)
		_next = 1
	while _next < _path.size() and _flat(_path[_next] - global_position).length() < 1.6:
		_next += 1
	var wish: float = 0.0
	if not is_there and _next < _path.size():
		var way: Vector3 = _flat(_path[_next] - global_position).normalized()
		var friend: Vector3 = _find_friend(way)
		if friend != Vector3.ZERO:
			# Объезжаем с той стороны, куда ближе.
			var side := Vector3(-friend.z, 0.0, friend.x)
			way = side if side.dot(way) >= 0.0 else -side
		way = (way + _feel_walls()).normalized()
		var turn: float = angle_difference(yaw, atan2(-way.x, -way.z))
		yaw += clampf(turn, -TURN * delta, TURN * delta)
		# В крутой поворот — почти на месте, как гусеничный.
		wish = top_speed * clampf(cos(turn) * 1.3 - 0.3, 0.0, 1.0)
		if friend != Vector3.ZERO and Vector3(-sin(yaw), 0.0, -cos(yaw)).dot(friend) > 0.5:
			wish = 0.0
	_speed = move_toward(_speed, wish, (6.0 if wish > _speed else 12.0) * delta)
	var before: Vector3 = global_position
	velocity = Vector3(-sin(yaw), 0.0, -cos(yaw)) * _speed
	var place: Vector3 = global_position + velocity * delta
	# Стена базы растёт с уровнем: борт в неё не въезжает.
	var from_home: Vector3 = _flat(place - squad.core.global_position)
	var room: float = squad.core.radius + 2.6
	if from_home.length() < room and from_home.length() > 0.1:
		place += from_home.normalized() * minf(room - from_home.length(), 6.0 * delta)
	var ground: Dictionary = _feel_ground(place)
	if ground and ground.position.y - before.y < 0.9:
		place.y = lerpf(before.y, ground.position.y, 1.0 - exp(-12.0 * delta))
		global_position = place
	# Упёрся: возвращаемся на ближайшую точку карты проходов.
	_stuck = _stuck + delta if wish > 1.0 and global_position.distance_to(before) < 0.6 * delta else 0.0
	if _stuck > 2.5:
		_stuck = 0.0
		_path_wait = 0.0
		_snap()
		reset_physics_interpolation()


## Борта: у стены подворачивает от неё. Карта проходов рассчитана на бойцов поуже.
func _feel_walls() -> Vector3:
	var push := Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from: Vector3 = global_position + Vector3.UP * 0.9
	for side: float in [-1.0, 1.0]:
		var way := Vector3(-sin(yaw - side * 0.55), 0.0, -cos(yaw - side * 0.55))
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 3.4, FLOOR_LAYERS))
		if hit and hit.normal.y < 0.5:
			push += _flat(hit.normal).normalized() * (1.0 - from.distance_to(hit.position) / 3.4) * 1.4
	return push


## Герой или другой танк на пути: направление на него. Своих не давит.
func _find_friend(way: Vector3) -> Vector3:
	for node: Node3D in get_tree().get_nodes_in_group("player") + squad.units:
		if node == self or (node is AllyUnit and node.is_flying) or not node.health.is_alive():
			continue
		var gap: Vector3 = node.global_position - global_position
		# Два танка нос к носу: уступает тот, у кого номер больше.
		if node is AllyUnit and index < node.index:
			continue
		if absf(gap.y) < 2.5 and _flat(gap).length() < (4.0 if node is Player else 6.0) and way.dot(_flat(gap).normalized()) > 0.5:
			return _flat(gap).normalized()
	return Vector3.ZERO


func _feel_ground(place: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(place + Vector3.UP * 1.6, place + Vector3.DOWN * 4.0, FLOOR_LAYERS))


func _take_start() -> void:
	super()
	_snap()
	var ground: Dictionary = _feel_ground(global_position)
	if ground:
		global_position.y = ground.position.y
	_path.clear()
	_path_wait = 0.0
	_speed = 0.0
	reset_physics_interpolation()


## Ближайшая точка карты проходов. Далёкой не верим: пока карта строится, на ней
## есть только крыша базы.
func _snap() -> void:
	var map: RID = get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return
	var point: Vector3 = NavigationServer3D.map_get_closest_point(map, global_position)
	if point.distance_to(global_position) < 7.0:
		global_position = point


# --- Вид ---

func _build(root: Node3D) -> void:
	var model: Node3D = MODEL.instantiate()
	model.scale = Vector3.ONE * SIZE
	root.add_child(model)
	paint(model)
	var body: Node = model.find_child("Body")
	if body is CanvasItem or body is Node3D:
		body.set("visible", false)
	_turret = model.find_child("Yaw")
	_barrels = _turret.get_node("Pitch")
	_muzzle = _barrels.get_node("Muzzle")
	_barrel_home = _barrels.position.z
	_tracks = TankTracks.build(model)
	_last_yaw = yaw
	Team.add_ring(root, Team.BLUE, 2.3)


## Своя краска отряда: стальная с синевой, чтобы не путать ни с врагом, ни с машиной игрока.
static func paint(model: Node3D) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count() if part.mesh else 0:
			var source: Material = part.mesh.surface_get_material(i)
			if source is ShaderMaterial:
				if not _paints.has(source):
					var copy: ShaderMaterial = source.duplicate()
					copy.set_shader_parameter("camo", 1.0)
					copy.set_shader_parameter("camo_a", Color(0.2, 0.25, 0.31))
					copy.set_shader_parameter("camo_b", Color(0.075, 0.1, 0.14))
					copy.set_shader_parameter("camo_c", Color(0.03, 0.16, 0.3))
					copy.set_shader_parameter("mark", Color(0.1, 0.5, 0.85))
					copy.set_shader_parameter("dirt", 0.55)
					_paints[source] = copy
				part.set_surface_override_material(i, _paints[source])
			elif source is StandardMaterial3D:
				part.set_surface_override_material(i, TowerLook.get_looks(Team.BLUE)["glow"])


func _animate(delta: float) -> void:
	var ground: Dictionary = _feel_ground(global_position)
	if ground and ground.normal.y > 0.7:
		_up = _up.lerp(ground.normal, 1.0 - exp(-6.0 * delta)).normalized()
	var nose := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side: Vector3 = nose.cross(_up).normalized()
	_model.basis = Basis(side, _up, -_up.cross(side)).orthonormalized()
	var turned: float = angle_difference(_last_yaw, yaw)
	_last_yaw = yaw
	_tracks.roll(velocity.dot(nose) * delta / SIZE, turned)
	_kick = move_toward(_kick, 0.0, delta * 1.8)
	_turret.rotation.y = angle_difference(yaw, aim.x)
	_barrels.rotation.x = clampf(aim.y, -0.18, 0.6)
	_barrels.position.z = _barrel_home + _kick * _kick * 0.5


## Одна точка — очередь пулемёта, две — снаряд: место и время полёта.
func show_shot(points: PackedVector3Array) -> void:
	var from: Vector3 = _muzzle.global_position if _model else _get_eye()
	if points.size() == 1:
		if _model:
			_show_beam(_turret.to_global(Vector3(0.62, 0.75, -1.2)), points[0], 0.6)
			_play(GUN, -17.0, 1.1)
		return
	var shell: MortarShell = MortarShell.create()
	shell.source = Robot.Hurt.SQUAD
	shell.is_real = Network.is_host()
	shell.team = team
	shell.radius = SHELL_BLAST
	shell.flight_time = points[1].x
	shell.arc_height = 0.3
	squad.add_child(shell)
	shell.launch(from, points[0], get_damage(SHELL_DAMAGE))
	if _model:
		_kick = 1.0
		Blast.burst(squad, from, 0.4)
		_play(CANNON, -7.0, 1.1)


func _leave_wreck() -> void:
	Debris.throw_plates(get_parent(), global_position + Vector3.UP, 7, 1.1, Color(0.2, 0.24, 0.28), Vector3.UP * 4.0)
	MobHusk.leave(_model, get_parent(), 2.4, false, true)
