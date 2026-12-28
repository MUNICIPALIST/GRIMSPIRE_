extends SceneTree
## Записывает места космических построек карты в scenes/defense/space_spots.gd.
## По этому списку игрок ставит модели, а сервер — короба для врагов.
## Запускай после перестановки построек на карте:
##   godot_console --headless --path . --script deploy/bake_space.gd -- defense
## Виды карт: defense, dam, bases, four.

const FILE: String = "res://scenes/defense/space_spots.gd"


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var kind: String = OS.get_cmdline_user_args()[0]
	MapStyle.is_baking = true
	Network.set_kind(kind)
	Network.mode = Network.Mode.SOLO
	Network.open_level(self)
	await create_timer(1.0).timeout
	for i in 400:
		await physics_frame
	var style: Node = current_scene.get_node("Style")
	var numbers := PackedFloat32Array()
	for node: Node in style.get_children():
		if not node is MeshInstance3D or not node.has_meta("space"):
			continue
		var size: float = node.scale.x
		var box: AABB = node.mesh.get_aabb()
		var middle: Vector3 = box.get_center() * size
		numbers.append_array([node.position.x, node.position.y, node.position.z, node.rotation.y, size, float(node.get_meta("space")),
				middle.x, middle.y, middle.z, box.size.x * size, box.size.y * size, box.size.z * size])
	var all: Dictionary = {}
	for key: String in SpaceSpots.SPOTS:
		all[key] = SpaceSpots.SPOTS[key]
	all[kind] = numbers
	var text: String = "class_name SpaceSpots\n## Места космических построек на каждой карте. Файл пишет deploy/bake_space.gd,\n## руками не правь. На постройку 12 чисел: место (3), поворот, размер, вид,\n## середина модели (3), размеры модели (3).\n\nconst SPOTS: Dictionary[String, Array] = {\n"
	var keys: Array = all.keys()
	keys.sort()
	for key: String in keys:
		var parts: PackedStringArray = []
		for number: float in all[key]:
			parts.append(String.num(snappedf(number, 0.001)))
		text += "\t\"%s\": [%s],\n" % [key, ", ".join(parts)]
	text += "}\n"
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	print("BAKED %s: %d построек" % [kind, numbers.size() / 12])
	quit()
