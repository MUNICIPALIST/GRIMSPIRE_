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
var _surge: bool = false
## Сколько боссов уже вышло за этот всплеск.
var queue: int = 0
var _rest := Vector3.ZERO
var _range_rest: float = 0.0
var _surge_tween: Tween


func is_surging() -> bool:
	return _surge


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


## Из ворот выходит босс: на время они вырастают под его рост и разгораются.
func surge(time: float, tall: float) -> void:
	var model: Node3D = $Model
	# Размер покоя запоминаем один раз: второй босс из тех же ворот застал бы их раздутыми.
	if _rest == Vector3.ZERO:
		_rest = model.scale
		_range_rest = $Light.omni_range
	if _surge_tween:
		_surge_tween.kill()
	var rest: Vector3 = _rest
	var field: MeshInstance3D = model.find_child("Field") as MeshInstance3D
	var own: float = (field.get_aabb().size.y if field else 5.0) * rest.y
	var grow: float = clampf(tall / maxf(own, 0.5), 1.0, 5.0)
	_surge = true
	_show(1.0)
	var light: OmniLight3D = $Light
	var range_rest: float = _range_rest
	var tween: Tween = create_tween()
	_surge_tween = tween
	tween.tween_property(model, "scale", rest * grow, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(light, "light_energy", 22.0, 0.9)
	tween.parallel().tween_property(light, "omni_range", range_rest * grow * 1.5, 0.9)
	tween.tween_interval(maxf(time - 1.7, 0.1))
	tween.tween_property(model, "scale", rest, 0.8).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(light, "omni_range", range_rest, 0.8)
	tween.tween_callback(func() -> void:
		_surge = false
		_show(float(is_open)))


func _process(delta: float) -> void:
	if _surge:
		return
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
