class_name Nemesis
extends WarMachine
## Немезида: мини-босс, который учится прямо в бою. Каждые семь секунд она смотрит,
## чем её ранили сильнее всего, и закрывается от этого: проходит только десятая часть.
## Если её продолжают бить тем же, она на три секунды раскрывается: и одному герою хватит терпения.
## Цвет ядра и надпись говорят, от чего. Значит, пора бить другим.

const SHIFT_TIME: float = 7.0
const OPEN_TIME: float = 3.0
const CLOSED_SHARE: float = 0.1
## Четыре бита: от чего закрыта, на единицу больше.
const CLOSED_SHIFT: int = 16
const OPEN_COLOR := Color(1.0, 0.12, 0.05)
const SPIN: Array[Vector3] = [Vector3(0.0, 1.3, 0.35), Vector3(0.9, 0.2, 0.5), Vector3(0.25, 0.7, -0.45)]
const RINGS: Array[String] = ["RingA", "RingB", "RingC"]

## От чего закрыта (Robot.Hurt), минус один — открыта всему.
var closed: int = -1

var _hurts := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
var _shift_wait: float = SHIFT_TIME
var _closed_rest: float = 0.0
var _rings: Array[Node3D] = []
var _core_node: Node3D
var _glow: StandardMaterial3D
var _label: Label3D


func _add_parts(shown: Node3D) -> void:
	if Network.mode == Network.Mode.SERVER:
		return
	_glow = Carrier._get_looks()["glow"].duplicate()
	_glow.set_meta(Toaster.KEEP, true)
	var kit: Node = (load(Mole.KIT) as PackedScene).instantiate()
	_core_node = Node3D.new()
	shown.add_child(_core_node)
	add_kit_part(kit, "Core", _core_node, _glow)
	_rings.clear()
	for i in RINGS.size():
		var ring_node := Node3D.new()
		ring_node.rotation = Vector3(0.5 * i, 0.0, 0.9 * i)
		shown.add_child(ring_node)
		add_kit_part(kit, RINGS[i], ring_node, _glow)
		_rings.append(ring_node)
	kit.free()


func _physics_process(delta: float) -> void:
	super(delta)
	if state == State.DEAD:
		return
	if not Network.is_host():
		_close((_motion.net_flags >> CLOSED_SHIFT & 15) - 1)
		return
	_shift_wait -= delta
	if _shift_wait > 0.0:
		return
	_shift_wait = SHIFT_TIME
	var best: int = -1
	for i in Hurt.OTHER:
		if _hurts[i] > (_hurts[best] if best >= 0 else 0.0):
			best = i
	_hurts.fill(0.0)
	if best == closed and closed >= 0:
		_shift_wait = OPEN_TIME
		_close(-1)
	elif best >= 0:
		_close(best)


func _get_flags(is_warning: bool) -> int:
	return super(is_warning) | (closed + 1) << CLOSED_SHIFT


## Считаем и то, что щит задержал: иначе она открывалась бы сразу после переключения.
func take_damage(amount: int) -> void:
	if Network.is_host():
		_hurts[hurt_by] += amount
		if hurt_by == closed:
			_closed_rest += amount * CLOSED_SHARE
			amount = floori(_closed_rest + 0.001)
			_closed_rest = maxf(_closed_rest - amount, 0.0)
	super(amount)


func _close(by: int) -> void:
	if by == closed:
		return
	closed = clampi(by, -1, Hurt.OTHER - 1)
	if Network.mode == Network.Mode.SERVER or _glow == null:
		return
	var color: Color = FoeLab.COLORS[closed] if closed >= 0 else OPEN_COLOR
	var tween: Tween = create_tween()
	tween.tween_property(_glow, "emission", color, 0.4)
	_glow.albedo_color = color * 0.15
	if _label == null:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.fixed_size = true
		_label.pixel_size = 0.001
		_label.font_size = 36
		_label.outline_size = 12
		_label.no_depth_test = true
		_label.position.y = 3.6
		_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		add_child(_label)
	_label.text = tr("ЗАКРЫТА: %s") % tr(FoeLab.NAMES[closed]) if closed >= 0 else tr("ОТКРЫТА: БЕЙ!")
	_label.modulate = color
	BossArrival.send_ring(get_parent(), global_position, 9.0, color, 0.5)
	_charge_sound.play()


func _move_parts(delta: float, _speed: float, _turned: float) -> void:
	for i in _rings.size():
		_rings[i].rotate_object_local(Vector3.UP, SPIN[i].y * delta * 1.6)
		_rings[i].rotate_x(SPIN[i].x * delta)
		_rings[i].rotate_z(SPIN[i].z * delta)
	if _core_node:
		_core_node.rotate_y(delta * 0.6)
		_core_node.scale = Vector3.ONE * (1.0 + sin(_age * 3.0) * 0.04)


func _show_death() -> void:
	if _label:
		_label.hide()
	super()
