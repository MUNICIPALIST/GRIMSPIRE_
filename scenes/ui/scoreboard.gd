class_name Scoreboard
extends Node
## Таблица игроков: держи клавишу ` (она же Ё). Кто в бою, сколько врагов сбил,
## сколько раз погиб и какая у него задержка до сервера.
##
## Каждый игрок считает свои числа сам и раз в секунду шлёт их серверу,
## сервер собирает таблицу и рассылает всем. В одиночной игре в ней одна строка.

const SEND_TIME: float = 1.0
const COLUMNS: Array[String] = ["Игрок", "Сбито", "В голову", "Гибелей", "Пинг"]
const WIDTHS: Array[float] = [300.0, 90.0, 110.0, 110.0, 90.0]
const ROW: float = 34.0

## Строки таблицы: место, имя, команда, сбито, в голову, гибелей, пинг, жив ли.
var rows: Array = []

var _session: Session
var _hero: Player
var _kills: int = 0
var _heads: int = 0
var _deaths: int = 0
var _time: float = 0.0
var _wave: int = 0
var _net := NetStats.new()
## Сервер: что прислал каждый игрок.
var _reports: Dictionary[int, PackedInt32Array] = {}
var _view: Control


func _init(session: Session) -> void:
	name = "Scoreboard"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_session = session


func _ready() -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.theme = load("res://scenes/ui/menu_theme.tres")
	_view.visible = false
	_view.draw.connect(_draw_table)
	layer.add_child(_view)


func _process(delta: float) -> void:
	_time -= delta
	if _time <= 0.0:
		_time = SEND_TIME
		_tick()
	if _view:
		var is_held: bool = Input.is_physical_key_pressed(KEY_QUOTELEFT) and not get_tree().paused
		if is_held != _view.visible:
			_view.visible = is_held
		if is_held:
			_view.queue_redraw()


func _tick() -> void:
	if Network.mode == Network.Mode.SERVER:
		if not _session.multiplayer.get_peers().is_empty():
			_show.rpc(_collect())
		return
	_watch_hero()
	# Новый бой на той же карте: счёт с нуля.
	var wave: int = _session.waves.wave if _session.waves else 0
	if wave < _wave:
		_kills = 0
		_heads = 0
		_deaths = 0
	_wave = wave
	if Network.mode == Network.Mode.CLIENT:
		_net.refresh(get_tree())
		if _net.is_connected:
			_report.rpc_id(1, _kills, _heads, _deaths, _net.ping)
	else:
		_reports[1] = PackedInt32Array([_kills, _heads, _deaths, -1])
		rows = _collect()


## Свои числа считаем по сигналам своего героя.
func _watch_hero() -> void:
	var hero: Player = Player.find_local(get_tree())
	if hero == _hero or hero == null:
		return
	_hero = hero
	hero.hit_confirmed.connect(func(is_kill: bool, is_head: bool) -> void:
		_kills += int(is_kill)
		_heads += int(is_kill and is_head))
	hero.health.died.connect(func() -> void: _deaths += 1)


func _collect() -> Array:
	var table: Array = []
	var seen: Array[int] = []
	for hero: Player in get_tree().get_nodes_in_group("player"):
		var numbers: PackedInt32Array = _reports.get(hero.peer_id, PackedInt32Array([0, 0, 0, -1]))
		seen.append(hero.peer_id)
		table.append([hero.slot, hero.get_title(), hero.team, numbers[0], numbers[1], numbers[2], numbers[3], hero.health.is_alive()])
	for id: int in _reports.keys():
		if id not in seen:
			_reports.erase(id)
	table.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3] if a[3] != b[3] else a[0] < b[0])
	return table


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _report(kills: int, heads: int, deaths: int, ping: int) -> void:
	if multiplayer.is_server():
		_reports[multiplayer.get_remote_sender_id()] = PackedInt32Array([clampi(kills, 0, 99999), clampi(heads, 0, 99999), clampi(deaths, 0, 9999), clampi(ping, 0, 9999)])


@rpc("authority", "call_remote", "unreliable_ordered")
func _show(table: Array) -> void:
	rows = table


func _draw_table() -> void:
	var font: Font = _view.get_theme_default_font()
	var size: Vector2 = _view.size
	var width: float = 0.0
	for part: float in WIDTHS:
		width += part
	var height: float = 96.0 + ROW * maxi(rows.size(), 1) + 16.0
	var corner := Vector2((size.x - width) * 0.5 - 20.0, maxf((size.y - height) * 0.32, 20.0))
	_view.draw_rect(Rect2(corner, Vector2(width + 40.0, height)), Color(0.02, 0.02, 0.025, 0.88))
	_view.draw_rect(Rect2(corner, Vector2(width + 40.0, 2.0)), Color.WHITE)
	var x: float = corner.x + 20.0
	var y: float = corner.y + 34.0
	var waves: WaveManager = _session.waves
	var title: String = tr(Network.KINDS[Network.get_kind()].title) if Network.KINDS.has(Network.get_kind()) and waves is DefenseWaves else tr("Арена")
	_view.draw_string(font, Vector2(x, y), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
	var notes: String = tr(Difficulty.LEVELS[Difficulty.level].title)
	if not Network.is_bases:
		notes = tr("Волна %d") % waves.wave + "  ·  " + notes
	if waves is DefenseWaves:
		notes += "  ·  %d:%02d" % [int(waves.fight_time) / 60, int(waves.fight_time) % 60]
	notes += "  ·  " + tr("Игроков: %d") % rows.size()
	_view.draw_string(font, Vector2(x, y), notes, HORIZONTAL_ALIGNMENT_RIGHT, width, 15, Color(1, 1, 1, 0.65))
	y += 34.0
	var column: float = x
	for i in COLUMNS.size():
		_view.draw_string(font, Vector2(column + (12.0 if i == 0 else 0.0), y), tr(COLUMNS[i]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT, WIDTHS[i] - 12.0, 13, Color(1, 1, 1, 0.5))
		column += WIDTHS[i]
	y += 10.0
	var my_slot: int = _hero.slot if is_instance_valid(_hero) else -1
	for row: Array in rows:
		var is_me: bool = row[0] == my_slot
		var ink: Color = Color.BLACK if is_me else (Color.WHITE if row[7] else Color(1, 1, 1, 0.4))
		if is_me:
			_view.draw_rect(Rect2(x, y, width, ROW - 4.0), Color.WHITE)
		if Network.is_bases:
			_view.draw_rect(Rect2(x, y, 4.0, ROW - 4.0), Team.COLORS[row[2] % Team.COLORS.size()])
		var texts: Array[String] = [str(row[1]) + ("" if row[7] else "  ✕"), str(row[3]), str(row[4]), str(row[5]), tr("%d мс") % row[6] if row[6] >= 0 else "—"]
		column = x
		for i in texts.size():
			var color: Color = ink
			if i == 4 and row[6] >= 0 and not is_me:
				color = NetStats.get_color(row[6], 0.0)
			_view.draw_string(font, Vector2(column + (12.0 if i == 0 else 0.0), y + 21.0), texts[i], HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT, WIDTHS[i] - 12.0, 17, color)
			column += WIDTHS[i]
		y += ROW
