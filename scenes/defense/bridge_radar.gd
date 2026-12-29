class_name BridgeRadar
extends RefCounted
## Голограмма над пультом: точки врагов вокруг базы. Рисует её шейдер,
## сюда приходят только места врагов.

const SHADER: Shader = preload("res://scenes/defense/bridge_radar.gdshader")
const MAX_POINTS: int = 40
const RANGE: float = 90.0


## Круглая карта на столе посреди рубки.
static func create_table(color: Color) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5 * 2.42, 1.5)
	var table := MeshInstance3D.new()
	table.mesh = quad
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("is_table", true)
	material.set_shader_parameter("tint", color)
	table.material_override = material
	table.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return table


static func update(mesh: MeshInstance3D, tree: SceneTree, center: Vector3, yaw: float, team: int) -> void:
	var points := PackedVector3Array()
	points.resize(MAX_POINTS)
	var count: int = 0
	for robot: Robot in tree.get_nodes_in_group("enemies"):
		if count == MAX_POINTS or robot.team == team or robot.is_cloaked or not robot.health.is_alive():
			continue
		var offset: Vector3 = (robot.global_position - center).rotated(Vector3.UP, -yaw) / RANGE
		# Третье число — размер точки.
		points[count] = Vector3(offset.x, offset.z, 1.0 if robot.is_head_deadly else 2.0)
		count += 1
	var material: ShaderMaterial = mesh.material_override
	material.set_shader_parameter("points", points)
	material.set_shader_parameter("count", count)
