class_name SpaceBlocks
extends StaticBody3D
## Космические постройки для врагов: невидимые короба на местах построек.
## Сами постройки рисует у каждого игрока MapStyle, а враги живут на сервере,
## где моделей нет. Поэтому места и размеры записаны заранее в SpaceSpots:
## по ним игрок ставит модели, а тот, кто ведёт бой, — эти короба.
## Короба входят в карту проходов, и враги постройки обходят.

## Сколько чисел на одну постройку в SpaceSpots.
const STEP: int = 12
## Короб чуть уже модели: у тарелок и опор широкий только верх.
const NARROW: float = 0.82

var _shapes: Array[CollisionShape3D] = []


## Список построек этой карты. Пустой, если для неё места не записаны.
static func get_spots() -> PackedFloat32Array:
	return PackedFloat32Array(SpaceSpots.SPOTS.get(Network.get_kind(), []))


func _init() -> void:
	name = "SpaceBlocks"
	# Слой 6: его видят только враги и карта проходов.
	collision_layer = 32
	collision_mask = 0
	add_to_group("navigation_source")
	add_to_group("space_blocks")
	var spots: PackedFloat32Array = get_spots()
	for i in spots.size() / STEP:
		var at: int = i * STEP
		var size := Vector3(spots[at + 9] * NARROW, maxf(spots[at + 10], 3.0), spots[at + 11] * NARROW)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		var turn := Basis(Vector3.UP, spots[at + 3])
		shape.transform = Transform3D(turn, Vector3(spots[at], spots[at + 1], spots[at + 2]) + turn * Vector3(spots[at + 6], size.y * 0.5, spots[at + 8]))
		add_child(shape)
		_shapes.append(shape)


## Постройку взорвали или починили: проход открыт или закрыт.
func set_open(index: int, is_open: bool) -> void:
	if index >= 0 and index < _shapes.size() and _shapes[index].disabled != is_open:
		_shapes[index].set_deferred("disabled", is_open)
		get_tree().call_group("navigation_area", "rebuild_later")
