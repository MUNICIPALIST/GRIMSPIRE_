class_name TrainPanel
extends Control
## Модули бронепоезда над подсказкой наводчика: что куплено, какой ступени и когда
## выстрелит снова. Чего нет, показано серым.

const CELL := Vector2(128, 44)
const GAP: float = 6.0
const GREY := Color(0.664, 0.664, 0.664)
const BACK := Color(0.049, 0.049, 0.049, 0.72)

var _train: ArmoredTrain
var _font: Font = ThemeDB.fallback_font


func _init(train: ArmoredTrain) -> void:
	_train = train


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	var width: float = 6.0 * CELL.x + 5.0 * GAP
	offset_left = -width * 0.5
	offset_right = width * 0.5
	offset_top = -206.0
	offset_bottom = offset_top + CELL.y


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


## Строки: название, ступень, сколько ступеней всего, готовность от 0 до 1 (минус один — перезарядки нет).
func get_cells() -> Array[Array]:
	var ring: int = _train.get_part("train_ring")
	var lance: int = _train.get_part("train_lance")
	return [
		["Калибр", _train.get_part("train_shot") + 1, ArmoredTrain.SHOT_DAMAGE.size(), 1.0 - _train.shot_wait / ArmoredTrain.SHOT_INTERVAL],
		["Борта", _train.get_part("train_guns"), ArmoredTrain.GUNS.size() - 1, -1.0],
		["Залп", ring, 1, 1.0 - _train.ring_wait / ArmoredTrain.RING_INTERVAL],
		["Рельса", lance, 1, 1.0 - _train.lance_wait / ArmoredTrain.LANCE_INTERVAL],
		["Поле", _train.get_part("train_field"), 1, -1.0],
		["Скорость", 1, 1, clampf(absf(_train.speed) / (SkyLife.TRAIN_SPEED * ArmoredTrain.DRIVE_HIGH), 0.0, 1.0)],
	]


func _draw() -> void:
	var cells: Array[Array] = get_cells()
	for i in cells.size():
		var title: String = cells[i][0]
		var level: int = cells[i][1]
		var steps: int = cells[i][2]
		var ready: float = cells[i][3]
		var left: float = i * (CELL.x + GAP)
		draw_rect(Rect2(Vector2(left, 0.0), CELL), BACK)
		draw_string(_font, Vector2(left + 9.0, 18.0), tr(title), HORIZONTAL_ALIGNMENT_LEFT, 74, 14, Color.WHITE if level > 0 else GREY)
		if level <= 0:
			draw_string(_font, Vector2(left + 9.0, 36.0), tr("не куплено"), HORIZONTAL_ALIGNMENT_LEFT, CELL.x - 18.0, 12, GREY)
			continue
		# Ступени — квадратики справа от названия.
		if steps > 1:
			for step in steps:
				draw_rect(Rect2(left + CELL.x - 9.0 - (steps - step) * 10.0, 9.0, 7.0, 7.0), Color.WHITE if step < level else Color(1, 1, 1, 0.16))
		if title == "Скорость":
			draw_string(_font, Vector2(left + 70.0, 18.0), "%d %s" % [roundi(_train.speed * 3.6), tr("км/ч")], HORIZONTAL_ALIGNMENT_RIGHT, CELL.x - 79.0, 13, Color.WHITE)
		if ready < 0.0:
			draw_string(_font, Vector2(left + 9.0, 36.0), tr("работает сам"), HORIZONTAL_ALIGNMENT_LEFT, CELL.x - 18.0, 12, GREY)
			continue
		draw_rect(Rect2(left + 9.0, 28.0, CELL.x - 18.0, 6.0), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(left + 9.0, 28.0, (CELL.x - 18.0) * clampf(ready, 0.0, 1.0), 6.0), Color.WHITE if ready >= 1.0 or title == "Скорость" else GREY)
