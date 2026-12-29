class_name Siphon
extends WarMachine
## Иссушитель: останавливается вдали от щита и тянет из него энергию лучом.
## Полный щит любой ступени выпивает за двадцать секунд, а пока тянет, прикрывает
## своих рядом. Сам почти не дерётся: его надо убить первым.

const REACH: float = 26.0
## Какую долю полного запаса щита забирает за секунду.
const DRAIN: float = 0.05
const COVER_RANGE_SELF: float = 10.0
const STEP: float = 0.4
## Больше лучей один щит не пьют: лишние ищут другой или идут к базе.
const CROWD: int = 2
const BEAM_COLOR := Color(0.3, 0.85, 1.0)
const HOVER: float = 0.55

var _rig: Node3D
var _dish: Node3D
var _beam: MeshInstance3D
var _dome: EnergyDome
var _step_wait: float = randf() * STEP
var _drained: float = 0.0


func _add_parts(shown: Node3D) -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.position.y = HOVER
	shown.add_child(_rig)
	if Network.mode == Network.Mode.SERVER:
		return
	var kit: Node = (load(Mole.KIT) as PackedScene).instantiate()
	add_kit_part(kit, "Siphon", _rig)
	_dish = Node3D.new()
	_dish.position = (kit.get_node("Dish") as Node3D).position
	_rig.add_child(_dish)
	add_kit_part(kit, "Dish", _dish)
	kit.free()


## Ближайший чужой щит с запасом, до края которого достаёт луч. Купол способности героя не выпить.
func _find_dome() -> EnergyDome:
	var best: EnergyDome = null
	var best_gap: float = REACH
	for dome: EnergyDome in get_tree().get_nodes_in_group("domes"):
		if dome.team == team or dome.max_power <= 1 or not dome.is_up() or _is_crowded(dome):
			continue
		var gap: float = ((dome.global_position - global_position) * Vector3(1, 0, 1)).length() - dome.radius
		if gap < best_gap:
			best = dome
			best_gap = gap
	return best


func _is_crowded(dome: EnergyDome) -> bool:
	if not Network.is_host():
		return false
	var count: int = 0
	for other: Node in get_tree().get_nodes_in_group("enemies"):
		if other is Siphon and other != self and other.state != State.DEAD and other._dome == dome:
			count += 1
	return count >= CROWD


func _think(delta: float) -> void:
	if not is_instance_valid(_dome) or not _dome.is_up():
		_dome = null
	_step_wait -= delta
	if _step_wait <= 0.0:
		_step_wait += STEP
		_dome = _find_dome()
		if _dome:
			_drained += _dome.max_power * DRAIN * STEP
			var amount: int = floori(_drained)
			if amount > 0:
				_drained -= amount
				_dome.strike(amount, _get_touch())
			for other: Robot in get_tree().get_nodes_in_group("enemies"):
				if other != self and other.team == team and not other is Boss and not other is Siphon and other.health.is_alive() and other.global_position.distance_to(global_position) < COVER_RANGE_SELF:
					other.ward(STEP * 2.5)
	if _dome:
		state = State.CHASE
		_move(Vector3.ZERO, delta)
		_turn_to(_dome.global_position - global_position, delta)
		return
	super(delta)


func _is_waiting() -> bool:
	return _dome != null or super()


## Точка на поверхности купола, куда упирается луч.
func _get_touch() -> Vector3:
	var middle: Vector3 = _dome.global_position + Vector3.UP * maxf(_dome.radius * 0.35 - _dome.position.y, 0.0)
	return _dome.global_position + _dome.global_position.direction_to(global_position + (middle - _dome.global_position) * 2.0) * _dome.radius


func _move_parts(delta: float, _speed: float, _turned: float) -> void:
	if _rig == null:
		return
	_rig.position.y = HOVER + sin(_age * 2.2) * 0.12
	if not Network.is_host():
		_step_wait -= delta
		if _step_wait <= 0.0:
			_step_wait = STEP
			_dome = _find_dome()
	var is_on: bool = is_instance_valid(_dome) and _dome.is_up()
	if _beam == null and is_on:
		_make_beam()
	if _beam:
		_beam.visible = is_on
	if not is_on:
		_dish.rotation.y += delta * 0.5
		return
	var to: Vector3 = _get_touch()
	var from: Vector3 = _dish.global_position
	if from.distance_to(to) < 1.0:
		return
	_dish.look_at(to, Vector3.UP)
	from += from.direction_to(to) * 1.3
	var way: Vector3 = to - from
	var thick: float = 0.75 + sin(_age * 22.0) * 0.25
	_beam.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP).scaled_local(Vector3(thick, thick, way.length())), (from + to) * 0.5)


func _make_beam() -> void:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = BEAM_COLOR
	look.emission_enabled = true
	look.emission = BEAM_COLOR
	look.emission_energy_multiplier = 4.0
	look.set_meta(Toaster.KEEP, true)
	var box := BoxMesh.new()
	box.size = Vector3(0.16, 0.16, 1.0)
	box.material = look
	_beam = MeshInstance3D.new()
	_beam.mesh = box
	_beam.top_level = true
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_beam)


func _show_death() -> void:
	if _beam:
		_beam.hide()
	super()
