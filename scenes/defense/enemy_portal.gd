@tool
class_name EnemyPortal
extends Marker3D
## Портал, из которого выходят мобы. Горит, только когда открыт:
## по нему видно, откуда придёт следующая волна.

## Как назвать это направление на экране, например «север».
@export var title: String = "север"
## Дальний портал за зданием: такие открываются последними.
@export var is_rear: bool = false

## Ворота дальше этого от центра карты вырастают во столько раз.
const GRAND_RANGE: float = 250.0
const GRAND: float = 4.5

var is_open: bool = false
var _power: float = 0.0


func _ready() -> void:
	add_to_group("enemy_portals")
	# Дальние ворота у края карты огромные: из них выходят гиганты.
	if not Engine.is_editor_hint() and (global_position * Vector3(1, 0, 1)).length() > GRAND_RANGE:
		$Model.scale *= GRAND
		$Light.position *= GRAND
		$Light.omni_range *= GRAND * 0.7
		$Title.position *= GRAND
		$Title.pixel_size *= GRAND * 0.6
	$Title.text = title.to_upper()
	_show(0.0)


func _process(delta: float) -> void:
	var target: float = float(is_open)
	if _power != target:
		_show(move_toward(_power, target, delta * 1.2))


func _show(power: float) -> void:
	_power = power
	var field: GeometryInstance3D = $Model.find_child("Field")
	field.visible = power > 0.01
	field.set_instance_shader_parameter("power", power)
	$Title.visible = power > 0.01
	$Light.visible = power > 0.01
	$Light.light_energy = 6.0 * power
