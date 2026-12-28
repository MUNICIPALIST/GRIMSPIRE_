class_name Salvage
extends Node3D
## Обломки босса: подойди к остову и нажми E — команда получит кредиты.
## Есть ли обломки и кто их забрал, решает сервер (DefenseWaves._ask_salvage),
## этот узел только показывает метку и ловит нажатие.

const RANGE: float = 9.0
const COLOR := Color(1.0, 0.78, 0.25)

var id: int = 0
var reward: int = 0

var _title: Label3D
var _ring: MeshInstance3D


static func create(parent: Node, new_id: int, point: Vector3, value: int) -> void:
	var salvage := Salvage.new()
	# По имени игроки понимают, о каких обломках говорит сервер.
	salvage.name = "Salvage%d" % new_id
	salvage.id = new_id
	salvage.reward = value
	salvage.position = point
	parent.add_child(salvage)


func _ready() -> void:
	add_to_group("salvages")
	if Network.mode == Network.Mode.SERVER:
		set_process(false)
		set_process_unhandled_input(false)
		return
	_title = Label3D.new()
	_title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_title.no_depth_test = true
	_title.fixed_size = true
	_title.pixel_size = 0.0011
	_title.font_size = 30
	_title.outline_size = 8
	_title.modulate = COLOR
	_title.position.y = 5.0
	add_child(_title)
	_ring = MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = RANGE - 0.12
	mesh.outer_radius = RANGE
	mesh.rings = 48
	mesh.ring_segments = 4
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(COLOR, 0.45)
	look.set_meta(Toaster.KEEP, true)
	mesh.material = look
	_ring.mesh = mesh
	_ring.scale.y = 0.2
	_ring.position.y = 0.15
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _process(_delta: float) -> void:
	var is_near: bool = _find_taker() != null
	_ring.visible = is_near
	_title.text = (tr("E — собрать обломки: +%d") if is_near else tr("ОБЛОМКИ +%d")) % reward


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and _find_taker():
		get_tree().call_group("wave_manager", "request_salvage", id)
		get_viewport().set_input_as_handled()


func _find_taker() -> Player:
	var hero: Player = Player.find_local(get_tree())
	if hero and hero.is_controlled() and hero.health.is_alive() and hero.vehicle == null and is_near(hero.global_position):
		return hero
	return null


func is_near(point: Vector3) -> bool:
	return ((point - global_position) * Vector3(1, 0, 1)).length() < RANGE + 1.0 and absf(point.y - global_position.y) < 30.0


## Обломки забрали: метка пропадает, ближний остов уходит в землю.
func take() -> void:
	for husk: Node3D in get_tree().get_nodes_in_group("boss_husks"):
		if husk.get_child_count() > 0 and (husk.get_child(0) as Node3D).global_position.distance_to(global_position) < RANGE * 2.0:
			husk.fade()
	if Network.mode != Network.Mode.SERVER:
		Blast.burst(get_parent(), global_position + Vector3.UP * 1.5, 0.5, Blast.Look.PLASMA)
	queue_free()
