class_name RoverView
extends Control
## Приборы машины справа внизу, на месте оружия: броня, форсаж, нагрев пулемёта и скорость.

const SIZE := Vector2(330, 150)
const ROW: float = 21.0

var _rover: Rover
var _font: Font = ThemeDB.fallback_font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -SIZE.x - 14.0
	offset_right = -14.0
	offset_top = -SIZE.y - 14.0
	offset_bottom = -14.0
	hide()


func show_rover(rover: Rover) -> void:
	_rover = rover
	visible = rover != null


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_rover):
		return
	var rows: Array[Array] = _rover.get_rows()
	var weapons: Array[Array] = _rover.get_weapons()
	var count: int = rows.size() + weapons.size()
	var top: float = SIZE.y - 18.0 - count * ROW
	draw_rect(Rect2(0.0, top, SIZE.x, SIZE.y - top), Color(0.049, 0.049, 0.049, 0.72))
	for i in rows.size():
		var y: float = top + 9.0 + i * ROW
		draw_string(_font, Vector2(12, y + 13), tr(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, 80, 14, Color(0.734, 0.734, 0.734))
		draw_rect(Rect2(98, y + 2, 140, 11), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(98, y + 2, 140 * clampf(rows[i][1], 0.0, 1.0), 11), rows[i][2])
	# Оружие: выбранное — белая плашка с чёрным текстом.
	for i in weapons.size():
		var y: float = top + 15.0 + (rows.size() + i) * ROW
		var is_chosen: bool = i == _rover.slot
		if is_chosen:
			draw_rect(Rect2(6, y - 2, 88, 19), Color.WHITE)
		draw_string(_font, Vector2(12, y + 13), "%d  %s" % [i + 1, tr(weapons[i][0])], HORIZONTAL_ALIGNMENT_LEFT, 80, 14, Color.BLACK if is_chosen else Color(0.734, 0.734, 0.734))
		draw_rect(Rect2(98, y + 2, 140, 11), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(98, y + 2, 140 * clampf(weapons[i][1], 0.0, 1.0), 11), weapons[i][2] if is_chosen else Color(weapons[i][2], 0.5))
	draw_string(_font, Vector2(246, top + 40), "%d" % roundi(_rover.get_speed() * 3.6), HORIZONTAL_ALIGNMENT_CENTER, 80, 32, Color.WHITE)
	draw_string(_font, Vector2(246, top + 58), tr("км/ч"), HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color(0.664, 0.664, 0.664))
	_draw_mark()
	_draw_lock()
	_draw_garage(top)


## Гараж над приборами: четыре улучшения, покупаются клавишами 1–4.
func _draw_garage(top: float) -> void:
	var grey := Color(0.664, 0.664, 0.664)
	if not _rover.is_garage_open:
		draw_string(_font, Vector2(12, top - 8.0), tr("G — гараж"), HORIZONTAL_ALIGNMENT_LEFT, 200, 13, grey)
		return
	var height: float = 30.0 + Rover.UPGRADES.size() * 24.0
	var y: float = top - height - 6.0
	draw_rect(Rect2(0.0, y, SIZE.x, height), Color(0.049, 0.049, 0.049, 0.86))
	draw_string(_font, Vector2(12, y + 19.0), tr("ГАРАЖ"), HORIZONTAL_ALIGNMENT_LEFT, 120, 15, Color.WHITE)
	draw_string(_font, Vector2(130, y + 19.0), tr("G — закрыть"), HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 142.0, 13, grey)
	for i in Rover.UPGRADES.size():
		var row: float = y + 30.0 + i * 24.0
		var rank: int = _rover.ranks[i]
		var price: int = _rover.get_upgrade_price(i)
		draw_string(_font, Vector2(12, row + 14.0), "%d  %s" % [i + 1, tr(Rover.UPGRADES[i].title)], HORIZONTAL_ALIGNMENT_LEFT, 120, 14, Color.WHITE)
		for step in Rover.UPGRADE_PRICES.size():
			draw_rect(Rect2(128.0 + step * 16.0, row + 4.0, 12.0, 10.0), Color.WHITE if step < rank else Color(1, 1, 1, 0.14))
		draw_string(_font, Vector2(180, row + 14.0), tr(Rover.UPGRADES[i].text), HORIZONTAL_ALIGNMENT_LEFT, 96, 12, grey)
		draw_string(_font, Vector2(270, row + 14.0), ("%d" % price) if price > 0 else tr("макс."), HORIZONTAL_ALIGNMENT_RIGHT, SIZE.x - 282.0, 14, Color.WHITE if price > 0 else grey)


## Рамка захвата ракет: сходится к цели и краснеет, когда захват готов.
func _draw_lock() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if not is_instance_valid(_rover.lock) or camera == null:
		return
	var point: Vector3 = _rover.lock.get_aim_point()
	if camera.is_position_behind(point):
		return
	var place: Vector2 = get_global_transform().affine_inverse() * camera.unproject_position(point)
	var is_ready: bool = _rover.lock_part >= 1.0
	var half: float = lerpf(46.0, 20.0, _rover.lock_part)
	var color: Color = Color(1.0, 0.25, 0.2) if is_ready else Color(1, 1, 1, 0.85)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at: Vector2 = place + corner * half
		draw_line(at, at - Vector2(corner.x * 10.0, 0.0), color, 2.0)
		draw_line(at, at - Vector2(0.0, corner.y * 10.0), color, 2.0)
	if is_ready:
		draw_string(_font, place + Vector2(-50, half + 18.0), tr("ЗАХВАТ"), HORIZONTAL_ALIGNMENT_CENTER, 100, 13, color)


## Круг там, куда попадёт снаряд или бомба.
func _draw_mark() -> void:
	var point: Vector3 = _rover.get_mark()
	var camera: Camera3D = get_viewport().get_camera_3d()
	if not point.is_finite() or camera == null or camera.is_position_behind(point):
		return
	var place: Vector2 = get_global_transform().affine_inverse() * camera.unproject_position(point)
	QuickDraw.ring(self, place, 13.0, Color(1.0, 0.75, 0.3, 0.9))
	QuickDraw.dot(self, place, 2.0, Color(1.0, 0.75, 0.3, 0.9))
	var text: String = _rover.get_mark_text()
	if text:
		draw_string(_font, place + Vector2(-70, 34), text, HORIZONTAL_ALIGNMENT_CENTER, 140, 14, Color(1.0, 0.75, 0.3))
