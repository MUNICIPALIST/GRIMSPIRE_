class_name Bulwark
extends Monster
## Враг с куполом. Зеркальщик гасит выстрелы супер-башен по всем, кто под куполом,
## Бастион режет вдвое любой урон. Сам купол не пробить: надо убить того, кто его несёт.
## Обычные башни и оружие героя по зеркальщику работают как всегда.

const WARD_STEP: float = 0.4
const DOME_SHADER: Shader = preload("res://scenes/enemies/aura_dome.gdshader")

## Радиус купола.
@export var aura_range: float = 11.0
## Зеркало: под куполом не действуют супер-башни. Иначе — щит оракула для всех рядом.
@export var is_mirror: bool = true
@export var aura_color := Color(0.85, 0.9, 1.0)

var _ward_step: float = 0.0
var _dome: MeshInstance3D


func _ready() -> void:
	super()
	if is_mirror:
		add_to_group("mirrors")
	# По этой группе башни обрывают свои лучи на куполе.
	add_to_group("aura_domes")
	if Network.mode != Network.Mode.SERVER:
		_add_dome()


func _physics_process(delta: float) -> void:
	super(delta)
	if state == State.DEAD:
		if _dome:
			_dome.visible = false
		return
	if is_mirror or not Network.is_host():
		return
	_ward_step -= delta
	if _ward_step <= 0.0:
		_ward_step = WARD_STEP
		for other: Robot in get_tree().get_nodes_in_group("enemies"):
			if other.team == team and not other is Boss and not other is Bulwark and other.health.is_alive() and other.global_position.distance_to(global_position) < aura_range:
				other.ward(WARD_STEP * 2.5)


## Полусфера над землёй: видно, кого накрыло.
func _add_dome() -> void:
	var ball := SphereMesh.new()
	ball.radius = aura_range
	ball.height = aura_range
	ball.is_hemisphere = true
	ball.radial_segments = 48
	ball.rings = 16
	var _dome_look := ShaderMaterial.new()
	_dome_look.shader = DOME_SHADER
	_dome_look.set_shader_parameter("tint", aura_color)
	_dome_look.set_shader_parameter("power", 1.0)
	_dome_look.set_shader_parameter("radius", aura_range)
	_dome_look.set_shader_parameter("mirror", 1.0 if is_mirror else 0.0)
	ball.material = _dome_look
	_dome = MeshInstance3D.new()
	_dome.mesh = ball
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dome.set_meta(Toaster.KEEP, true)
	add_child(_dome)
