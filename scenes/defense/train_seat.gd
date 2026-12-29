class_name TrainSeat
extends Node
## Место наводчика бронепоезда. Клавиша J: игрок издалека садится за главный
## калибр, целится мышью, ЛКМ стреляет, W и S меняют ход поезда. Герой остаётся
## на месте и беззащитен: ранили — наводчик возвращается в тело.
## Кто сидит и куда попал выстрел, решает ведущий бой (ArmoredTrain).

const GROUP: StringName = &"train_seat"
const EYE_HEIGHT: float = 7.5
const FOV: float = 62.0
const ZOOM_FOV: float = 26.0
const AIM_LAYERS: int = 1 | 4
## Ступени хода, которые перебирают W и S.
const DRIVES: Array[float] = [-1.0, 0.0, 1.0, 2.0]
const DRIVE_NAMES: Array[String] = ["назад", "стоп", "вперёд", "полный ход"]

var is_seated: bool = false

var _yaw: float = 0.0
var _pitch: float = -0.3
var _drive: int = 2
var _health: int = 0
var _camera: Camera3D
var _layer: CanvasLayer
var _label: Label

@onready var _train: ArmoredTrain = get_parent()


func _ready() -> void:
	add_to_group(GROUP)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.far = 900.0
	_camera.top_level = true
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	_layer = CanvasLayer.new()
	_layer.visible = false
	add_child(_layer)
	_label = Label.new()
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.offset_top = -150.0
	_label.offset_bottom = -96.0
	_label.offset_left = -420.0
	_label.offset_right = 420.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 17)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	_layer.add_child(_label)
	_layer.add_child(TrainPanel.new(_train))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("train"):
		if is_seated:
			_train.request_seat(false)
		elif _can_sit():
			_train.request_seat(true)
		get_viewport().set_input_as_handled()
	elif not is_seated:
		return
	elif event.is_action_pressed("interact") or event.is_action_pressed("commander"):
		_train.request_seat(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var pace: float = deg_to_rad(0.1) * GameSettings.mouse_speed * (_camera.fov / FOV)
		_yaw -= event.screen_relative.x * pace
		_pitch = clampf(_pitch - event.screen_relative.y * pace, -1.35, 0.5)
	elif event.is_action_pressed("move_forward") or event.is_action_pressed("move_back"):
		_drive = clampi(_drive + (1 if event.is_action_pressed("move_forward") else -1), 0, DRIVES.size() - 1)
		_train.request_drive(DRIVES[_drive])


func _can_sit() -> bool:
	var hero: Player = Player.find_local(get_tree())
	var commander: Commander = get_tree().get_first_node_in_group("commander")
	return _train.rank > 0 and _train.gunner == 0 and hero != null and hero.health.is_alive() and hero.is_controlled() \
			and hero.vehicle == null and commander != null and commander.mode == Commander.Mode.HERO


## Зовёт ArmoredTrain у всех, когда место занято или свободно.
func gunner_changed() -> void:
	var is_mine: bool = _train.gunner != 0 and _train.gunner == multiplayer.get_unique_id()
	if is_mine and not is_seated:
		_enter()
	elif not is_mine and is_seated:
		_leave()


func _enter() -> void:
	var hero: Player = Player.find_local(get_tree())
	var commander: Commander = get_tree().get_first_node_in_group("commander")
	if hero == null or commander == null:
		_train.request_seat(false)
		return
	is_seated = true
	_drive = 2
	_health = hero.health.current
	# Смотрим туда же, куда смотрел герой.
	var look: Vector3 = -hero.get_view_basis().z
	_yaw = atan2(-look.x, -look.z)
	_pitch = -0.3
	commander.set_controlled(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_camera.make_current()
	_layer.show()
	get_tree().call_group("crosshair", "set_visible", true)


func _leave() -> void:
	is_seated = false
	_layer.hide()
	var hero: Player = Player.find_local(get_tree())
	var commander: Commander = get_tree().get_first_node_in_group("commander")
	if hero:
		hero.get_camera().make_current()
	if commander:
		commander.set_controlled(true)


func _quit() -> void:
	_train.request_seat(false)
	if is_seated:
		_leave()


func _exit_tree() -> void:
	if is_seated:
		_leave()


func _process(delta: float) -> void:
	if not is_seated:
		return
	var hero: Player = Player.find_local(get_tree())
	# Героя ранили или бой кончился: назад в тело.
	if hero == null or not hero.health.is_alive() or hero.health.current < _health or _train.rank <= 0:
		_quit()
		return
	# Пауза или ролик босса вернули управление герою: место надо освободить.
	var commander: Commander = get_tree().get_first_node_in_group("commander")
	if not _camera.current or (commander and commander.is_controlled()):
		_quit()
		return
	_health = hero.health.current
	var is_zoomed: bool = Input.is_action_pressed("aim")
	_camera.fov = lerpf(_camera.fov, ZOOM_FOV if is_zoomed else FOV, minf(delta * 10.0, 1.0))
	_camera.global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)), _train.get_car_place(0) + Vector3.UP * EYE_HEIGHT)
	if Input.is_action_pressed("shoot") and _train.shot_wait <= 0.0 and not _train.is_halted() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Сначала просьба: ведущий бой сам проверяет срок.
		_train.request_fire(_find_point())
		_train.shot_wait = ArmoredTrain.SHOT_INTERVAL
	var wait: String = tr("рельсы взорваны, %d с") % ceili(_train.halt_time) if _train.is_halted() else tr("готов") if _train.shot_wait <= 0.0 else "%.1f" % _train.shot_wait
	_label.text = tr("БРОНЕПОЕЗД   главный калибр: %s   ход: %s\nЛКМ огонь   ПКМ прицел   W / S ход   J выйти") % [wait, tr(DRIVE_NAMES[_drive])]


## Куда смотрит наводчик: первая преграда или точка вдали.
func _find_point() -> Vector3:
	var from: Vector3 = _camera.global_position
	var to: Vector3 = from - _camera.global_basis.z * ArmoredTrain.SHOT_RANGE
	var query := PhysicsRayQueryParameters3D.create(from, to, AIM_LAYERS)
	var hit: Dictionary = _camera.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else to
