@tool
extends Node3D
## Припорашивает снегом все модели внутри себя. Работает и в редакторе.

@export var snow: Material


func _ready() -> void:
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = snow
	if Engine.is_editor_hint():
		return
	# Фонарные столбы твёрдые только для героя: врагам и карте проходов они не мешают.
	for child: Node in get_children():
		if "Lantern" not in child.name or child is Light3D or not child is Node3D:
			continue
		var body := StaticBody3D.new()
		body.collision_layer = 16
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var pole := CylinderShape3D.new()
		pole.radius = 0.2
		pole.height = 4.0
		shape.shape = pole
		shape.position = Vector3.UP * 2.0
		body.add_child(shape)
		child.add_child(body)
