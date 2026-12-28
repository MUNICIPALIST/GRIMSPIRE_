class_name WeaponWheel
extends Control
## Карусель оружия: держи X — купленное оружие встаёт по кругу. Выбор мышью
## (куда повёл, то и подсвечено), цифрой или колесом; отпустил X — оружие в руках.
## Короткое нажатие X остаётся ударом: его считает HeroMoves.

## Сколько держать X, чтобы открылась карусель, секунд. Короче — это удар.
const HOLD: float = 0.16
const RADIUS: float = 210.0
const INNER: float = 86.0
## Насколько надо увести мышь от центра, чтобы выбор сменился.
const REACH: float = 26.0
const STEPS: int = 10

var arsenal: Node
var _held: float = -1.0
var _aim := Vector2.ZERO
var _pick: int = -1
var _icons: Dictionary[int, Texture2D] = {}
var _show: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


static func is_open(tree: SceneTree) -> bool:
	var wheel: Node = tree.get_first_node_in_group("weapon_wheel")
	return wheel != null and wheel.visible


## Может ли карусель открыться: она есть и оружия больше одного.
## Если нет, удар срабатывает сразу по нажатию, как раньше.
static func is_ready(tree: SceneTree) -> bool:
	var wheel: WeaponWheel = tree.get_first_node_in_group("weapon_wheel") as WeaponWheel
	return wheel != null and wheel.arsenal.can_switch() and wheel.arsenal.get_owned().size() > 1


func _enter_tree() -> void:
	add_to_group("weapon_wheel")


func _process(delta: float) -> void:
	if _held < 0.0:
		return
	if not Input.is_action_pressed("melee") or not arsenal.can_switch():
		_close(visible and arsenal.can_switch())
		return
	_held += delta
	if not visible and _held >= HOLD and arsenal.get_owned().size() > 1:
		_pick = arsenal.get_index_now()
		_aim = Vector2.ZERO
		_show = 0.0
		show()
	if visible:
		_show = minf(_show + delta * 9.0, 1.0)
		queue_redraw()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("melee") and not event.is_echo() and arsenal.can_switch():
		_held = 0.0
		return
	if not visible:
		return
	var count: int = arsenal.get_owned().size()
	if event is InputEventMouseMotion:
		_aim = (_aim + event.relative).limit_length(RADIUS * 0.6)
		if _aim.length() > REACH:
			var step: float = TAU / count
			_pick = posmod(roundi((_aim.angle() + PI * 0.5) / step), count)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_pick = posmod(_pick - 1, count)
			MOUSE_BUTTON_WHEEL_DOWN:
				_pick = posmod(_pick + 1, count)
			MOUSE_BUTTON_LEFT:
				_close(true)
			MOUSE_BUTTON_RIGHT:
				_close(false)
		_aim = Vector2.ZERO
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		for i in HeroGear.WEAPONS.size():
			if event.is_action_pressed("slot_%d" % (i + 1)) and i in arsenal.get_owned():
				_pick = arsenal.get_owned().find(i)
				_close(true)
				get_viewport().set_input_as_handled()
				return


func _close(is_taken: bool) -> void:
	_held = -1.0
	if not visible:
		return
	hide()
	arsenal.hold_fire()
	if is_taken and _pick >= 0:
		arsenal.select(_pick)


func _get_icon(weapon: int) -> Texture2D:
	if weapon not in _icons:
		_icons[weapon] = arsenal.get_weapon_icon(weapon)
	return _icons[weapon]


func _draw() -> void:
	var owned: Array[int] = arsenal.get_owned()
	var count: int = owned.size()
	if count < 2:
		return
	var center: Vector2 = get_viewport_rect().size * 0.5 - global_position
	var grow: float = lerpf(0.86, 1.0, ease(_show, 0.35))
	var outer: float = RADIUS * grow
	var inner: float = INNER * grow
	var step: float = TAU / count
	var gap: float = 0.018 if count > 2 else 0.01
	var font: Font = get_theme_default_font()
	for i in count:
		var mid: float = -PI * 0.5 + step * i
		var is_picked: bool = i == _pick
		var from: float = mid - step * 0.5 + gap
		var points := PackedVector2Array()
		var far: float = outer + (10.0 if is_picked else 0.0)
		for k in STEPS + 1:
			points.append(center + Vector2.from_angle(from + (step - gap * 2.0) * k / STEPS) * far)
		for k in STEPS + 1:
			points.append(center + Vector2.from_angle(from + (step - gap * 2.0) * (STEPS - k) / STEPS) * inner)
		# Сектор — полоса из четырёхугольников: так он остаётся выпуклым по частям.
		var color: Color = Color(1, 1, 1, 0.94 * _show) if is_picked else Color(0.05, 0.05, 0.06, 0.78 * _show)
		for k in STEPS:
			QuickDraw.fill(self, PackedVector2Array([points[k], points[k + 1], points[STEPS * 2 - k], points[STEPS * 2 + 1 - k]]), color)
		var ink: Color = Color(0, 0, 0, _show) if is_picked else Color(1, 1, 1, _show)
		var place: Vector2 = center + Vector2.from_angle(mid) * (outer + inner) * 0.5
		var icon: Texture2D = _get_icon(owned[i])
		var side: float = clampf(step * (outer + inner) * 0.5 * 0.8, 64.0, 110.0)
		if icon:
			draw_texture_rect(icon, Rect2(place - Vector2(side, side) * 0.5 - Vector2(0, 8), Vector2(side, side)), false, Color(1, 1, 1, _show))
		var key: String = HeroGear.get_key(owned[i])
		var key_at: Vector2 = center + Vector2.from_angle(mid) * (inner + 15.0)
		draw_string(font, key_at + Vector2(-20, 5), key, HORIZONTAL_ALIGNMENT_CENTER, 40, 13, ink * Color(1, 1, 1, 0.7))
		if count <= 6:
			draw_string(font, place + Vector2(-70, side * 0.5 + 8), tr(HeroGear.WEAPONS[owned[i]].title), HORIZONTAL_ALIGNMENT_CENTER, 140, 12, ink)
	if _pick >= 0 and _pick < count:
		var data: WeaponData = HeroGear.WEAPONS[owned[_pick]]
		draw_string(font, center + Vector2(-INNER, -2), tr(data.title), HORIZONTAL_ALIGNMENT_CENTER, INNER * 2.0, 17, Color(1, 1, 1, _show))
		draw_string(font, center + Vector2(-INNER, 18), tr("отпусти X"), HORIZONTAL_ALIGNMENT_CENTER, INNER * 2.0, 11, Color(1, 1, 1, 0.55 * _show))
