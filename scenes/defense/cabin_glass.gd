class_name CabinGlass
extends StaticBody3D
## Стекло рубки: держит только героя (слой 5). Выстрелы и способности идут насквозь.

const LAYER: int = 16

var is_up: bool = false
var _open_time: float = 0.0


## Раздвинуть стекло на время: крюк-кошка тянет героя прямо сквозь него.
func open_for(time: float) -> void:
	_open_time = time
	_refresh()


func set_up(value: bool) -> void:
	is_up = value
	_refresh()


func _refresh() -> void:
	collision_layer = LAYER if is_up and _open_time <= 0.0 else 0


func _physics_process(delta: float) -> void:
	if _open_time > 0.0:
		_open_time -= delta
		_refresh()
