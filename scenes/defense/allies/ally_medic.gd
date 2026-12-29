class_name AllyMedic
extends AllyUnit
## Ремонтный дрон: летит к самому побитому и чинит его зелёным лучом.
## Чинит башни, отряд и технику, героям возвращает здоровье.

## Столько ждёт у того, до кого не дотянуться.
const PATIENCE: float = 3.0
const REACH: float = 11.0
const INTERVAL: float = 0.5
## Доля запаса прочности за один раз.
const SHARE: float = 0.025
## Героя лечит реже: у него всего десять здоровья.
const HERO_WAIT: float = 1.5
const GLOW := Color(0.25, 1.0, 0.45)

static var _green: StandardMaterial3D

var _patient: Node3D
var _wait: float = 0.0
var _hero_wait: float = 0.0
var _arms: Array[Node3D] = []
var _work: float = 0.0

## Сколько секунд ремонтник висит рядом без дела.
var _idle: float = 0.0
var _given_up: Node3D
var _give_up_until: int = 0


func _init() -> void:
	super()
	kind = Kind.MEDIC
	base_health = 50
	radius = 1.2
	hover = 5.0
	top_speed = 17.0
	var ball := SphereShape3D.new()
	ball.radius = 1.0
	_shape.shape = ball


## Раненый с наибольшей бедой: доля потерь важнее, но далеко за мелочью не летит.
func _find_patient() -> Node3D:
	var best: Node3D = null
	var best_score: float = 0.06
	var post: Vector3 = squad.get_anchor()
	var leash: float = 60.0 if squad.order != Allies.Order.ATTACK else squad.get_leash()
	for node: Node3D in get_tree().get_nodes_in_group("turrets") + squad.units + get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("rovers"):
		var lost: float = _get_lost(node)
		if lost <= 0.0 or node == self or (node == _given_up and Time.get_ticks_msec() < _give_up_until) or _flat(_get_place(node) - post).length() > leash:
			continue
		var score: float = lost - _get_place(node).distance_to(global_position) * 0.004 + (0.15 if node == _patient else 0.0) + (0.2 if node is Player else 0.0)
		if score > best_score and not squad.is_treated(node, self):
			best_score = score
			best = node
	return best


func get_patient() -> Node3D:
	return _patient if is_instance_valid(_patient) and health.is_alive() else null


## Какую долю прочности потерял. Ноль — чинить нечего.
static func _get_lost(node: Node3D) -> float:
	if node is Rover:
		return 1.0 - float(node.armor) / node.max_armor if node.is_owned and not node.is_broken else 0.0
	if node.team != Team.BLUE or not node.health.is_alive() or (node is Player and (node.is_inside or node.vehicle != null)):
		return 0.0
	return 1.0 - float(node.health.current) / node.health.maximum


static func _get_place(node: Node3D) -> Vector3:
	return node.global_position + Vector3.UP * 1.2 if node is Rover else node.get_aim_point()


func _act(delta: float) -> void:
	_wait -= delta
	_hero_wait -= delta
	if not is_instance_valid(_patient) or _get_lost(_patient) <= 0.0:
		_patient = null
	# Не дотянуться (высоко в небе или под крышей): на время берём другого.
	_idle = _idle + delta if _patient and _flat(_get_place(_patient) - global_position).length() < REACH else 0.0
	if _idle > PATIENCE:
		_idle = 0.0
		_given_up = _patient
		_give_up_until = Time.get_ticks_msec() + SKIP_TIME
		_patient = null
	if _wait > 0.0 or _patient == null:
		pass
	elif global_position.distance_to(_get_place(_patient)) < REACH:
		_wait = INTERVAL
		_idle = 0.0
		_heal()
		squad.send_shot(self, [_get_place(_patient)])
	var turn: float = Time.get_ticks_msec() * 0.00035 + PI * index
	if _patient:
		var place: Vector3 = _get_place(_patient)
		_fly(place + Vector3(cos(turn), 0.0, sin(turn)) * 4.0, place, delta)
		_aim_at(place, global_position, 6.0, delta)
	else:
		_fly(squad.get_anchor() + Vector3(cos(turn), 0.0, sin(turn)) * (squad.get_guard_ring() * 0.8), Vector3.INF, delta)
		aim = Vector2(yaw, 0.0)


## Пациента выбираем там же, где обычные бойцы ищут врага: раз в полсекунды.
func _find_prey() -> Robot:
	_patient = _find_patient()
	return null


func _heal() -> void:
	var share: float = SHARE * power
	if _patient is Rover:
		_patient.mend(ceili(_patient.max_armor * share))
	elif _patient is Player:
		if _hero_wait <= 0.0:
			_hero_wait = HERO_WAIT / power
			# Лечение не сбивает герою его собственное восстановление.
			var regen: float = _patient.regen_wait
			_patient.health.restore_part(1)
			_patient.regen_wait = regen
	else:
		_patient.health.restore_part(ceili(_patient.health.maximum * share))


func _build(root: Node3D) -> void:
	var parts: Dictionary[String, MeshInstance3D] = AllyDrone.take_parts(root, "Medic")
	paint(root)
	_arms = [parts["MedicArmL"], parts["MedicArmR"]]


## Огни у ремонтника зелёные, а не синие.
static func paint(root: Node3D) -> void:
	if _green == null:
		_green = TowerLook.get_looks(Team.BLUE)["glow"].duplicate()
		_green.albedo_color = GLOW.darkened(0.7)
		_green.emission = GLOW
		_green.set_meta(Toaster.KEEP, true)
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(i).resource_name == "glow":
				part.set_surface_override_material(i, _green)


func _animate(delta: float) -> void:
	_work = move_toward(_work, 0.0, delta)
	var time: float = Time.get_ticks_msec() * 0.001
	for i in _arms.size():
		# За работой руки вытянуты и подрагивают, без дела поджаты к брюху.
		var wish: float = sin(time * 13.0 + i * 2.0) * 0.12 if _work > 0.0 else 0.38
		_arms[i].rotation.x = lerpf(_arms[i].rotation.x, wish, 1.0 - exp(-7.0 * delta))


func show_shot(points: PackedVector3Array) -> void:
	if _model == null:
		return
	_work = 0.8
	for arm: Node3D in _arms:
		Lightning.strike(squad, arm.to_global(Vector3(0, -0.29, -0.95)), points[0], GLOW, 0.035)


func _leave_wreck() -> void:
	Debris.throw_plates(get_parent(), global_position, 4, 0.6, Color(0.2, 0.22, 0.25))
	MobHusk.leave(_model, get_parent(), 1.4, false, true)
