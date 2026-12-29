class_name AllyPanel
extends CanvasLayer
## Отряд на экране: кто цел, кто вернётся и через сколько, какой приказ в силе.
## Видна, только пока в отряде кто-то есть.

const NAMES: Dictionary[AllyUnit.Kind, String] = {
	AllyUnit.Kind.DRONE: "Турели", AllyUnit.Kind.TANK: "Танки",
	AllyUnit.Kind.HELI: "Вертолёты", AllyUnit.Kind.MEDIC: "Ремонтники",
}
const ORDERS: Array[String] = ["Y  В атаку", "U  К базе", "I  За мной"]
const WIDTH: float = 236.0
const ROW: float = 17.0
const TOP: float = 8.0
const BAR := Vector2(28.0, 5.0)
const GAP: float = 5.0
const NAME_WIDTH: float = 92.0

var squad: Allies

var _box: Control
var _wait: float = 0.0
var _is_shown: bool = false


func _ready() -> void:
	add_to_group("player_ui")
	_box = Control.new()
	_box.position = Vector2(20, 330)
	_box.size = Vector2(WIDTH, 62)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_box.draw.connect(_draw_box)
	HudLayout.bind("squad", [_box])


func _process(delta: float) -> void:
	# Слой не трогаем: его прячет ролик босса.
	_is_shown = not squad.units.is_empty() and not ArmyPanel.is_window_open(get_tree())
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.1
		_box.queue_redraw()


func _draw_box() -> void:
	if not _is_shown:
		return
	var commander: Commander = get_tree().get_first_node_in_group("commander") as Commander
	var is_above: bool = commander != null and commander.mode == Commander.Mode.COMMAND
	var font: Font = _box.get_theme_default_font()
	var kinds: Array = NAMES.keys().filter(func(kind: int) -> bool: return squad.units.any(func(unit: AllyUnit) -> bool: return unit.kind == kind))
	var height: float = TOP * 2.0 + ROW * (kinds.size() + 1)
	var lean: float = minf(height * BrandLogo.SLANT, 26.0)
	QuickDraw.fill(_box, PackedVector2Array([Vector2.ZERO, Vector2(WIDTH + lean, 0), Vector2(WIDTH, height), Vector2(0, height)]), Color(0.035, 0.035, 0.04, minf(0.62 * HudLayout.plate / 0.55, 1.0)))
	var y: float = TOP + 12.0
	for kind: AllyUnit.Kind in kinds:
		_box.draw_string(font, Vector2(10, y), _box.tr(NAMES[kind]), HORIZONTAL_ALIGNMENT_LEFT, NAME_WIDTH, 13, Color(1, 1, 1, 0.85))
		var x: float = 10.0 + NAME_WIDTH
		for unit: AllyUnit in squad.units:
			if unit.kind != kind:
				continue
			if unit.health.is_alive():
				var part: float = float(unit.health.current) / unit.health.maximum
				_box.draw_rect(Rect2(Vector2(x, y - 7.0), BAR), Color(1, 1, 1, 0.18))
				_box.draw_rect(Rect2(Vector2(x, y - 7.0), Vector2(BAR.x * part, BAR.y)), Color(1, 1, 1, 0.95) if part > 0.35 else Color(1.0, 0.35, 0.25))
			else:
				_box.draw_string(font, Vector2(x, y), str(ceili(unit.return_time)), HORIZONTAL_ALIGNMENT_CENTER, BAR.x, 12, Color(1.0, 0.45, 0.35))
			x += BAR.x + GAP
		y += ROW
	for i in ORDERS.size():
		var is_on: bool = squad.order == i
		var text: String = _box.tr("I  К курсору" if is_above and i == Allies.Order.FOLLOW else ORDERS[i])
		_box.draw_string(font, Vector2(10.0 + i * 76.0, y), text, HORIZONTAL_ALIGNMENT_LEFT, 74, 12, Color.WHITE if is_on else Color(1, 1, 1, 0.45))
		if is_on:
			_box.draw_rect(Rect2(10.0 + i * 76.0, y + 3.0, minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 74.0), 1.5), Color.WHITE)
