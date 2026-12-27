class_name MatchSetup
extends PanelContainer
## Окно «Новый бой на сервере» в меню паузы: карта, сложность и стартовые
## кредиты. Бой создаёт сервер, все игроки переходят в него вместе.

const MONEY: Array = [["Обычные", 1.0], ["Втрое больше", 3.0], ["В 10 раз больше", 10.0]]

var _kind: String
var _level: int
var _money: float = 1.0


func _ready() -> void:
	hide()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.text = "Новый бой на сервере"
	title.theme_type_variation = &"HeaderMedium"
	box.add_child(title)
	_kind = Network.get_kind()
	_level = Difficulty.level
	var kinds: Array = Network.KINDS.keys()
	_add_row(box, "Карта", kinds.map(func(kind: String) -> String: return Network.KINDS[kind].title), kinds.find(_kind), func(i: int) -> void: _kind = kinds[i])
	_add_row(box, "Сложность", Difficulty.LEVELS.map(func(row: Dictionary) -> String: return row.title), _level, func(i: int) -> void: _level = i)
	_add_row(box, "Кредиты в начале", MONEY.map(func(row: Array) -> String: return row[0]), 0, func(i: int) -> void: _money = MONEY[i][1])
	var note := Label.new()
	note.text = "Текущий бой закончится, все игроки перейдут в новый"
	note.modulate.a = 0.6
	box.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	var create := Button.new()
	create.text = "Создать бой"
	create.pressed.connect(_create)
	buttons.add_child(create)
	var back := Button.new()
	back.text = "Назад"
	back.pressed.connect(hide)
	buttons.add_child(back)


func _add_row(box: VBoxContainer, title: String, names: Array, chosen: int, on_pick: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 170
	label.modulate.a = 0.6
	row.add_child(label)
	var group := ButtonGroup.new()
	for i in names.size():
		var button := Button.new()
		button.text = names[i]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = i == chosen
		button.theme_type_variation = &"Choice"
		button.pressed.connect(on_pick.bind(i))
		row.add_child(button)


func _create() -> void:
	var session: Session = get_tree().get_first_node_in_group("session")
	if session:
		session.request_new_match(_kind, _level, _money)
	hide()
