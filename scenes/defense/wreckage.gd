class_name Wreckage
extends MultiMeshInstance3D
## Обломки одной поломки: куски той самой стены, контейнера или скалы.
## Срываются с места по очереди, снизу вверх, падают по дуге и остаются лежать,
## пока карту не починят. Все куски рисуются за один раз, а падение считает
## видеокарта (wreckage.gdshader), поэтому сотня обломков стоит как один предмет.
## Только вид: у каждого игрока обломки свои, на сервере их нет.

enum Kind { CONCRETE, METAL, STONE }

const SHADER: Shader = preload("res://scenes/defense/wreckage.gdshader")
const ROCK: Texture2D = preload("res://assets/textures/rock_face_03_albedo.jpg")
## Сколько кусков в одной поломке и сколько поломок лежит на карте.
const MAX_PIECES: int = 120
const MAX_COUNT: int = 48
## Точек в контуре куска.
const CORNERS: int = 7
const GRAVITY: float = 9.8
## С каким ускорением оседает рухнувшее здание: чуть медленнее свободного падения.
const SINK_SPEED: float = 7.0
const VIEW_RANGE: float = 110.0

static var _mesh: ArrayMesh
static var _alive: Array = []

## Где обломки лежат: по ней видно, не пропала ли под ними опора.
var rest_box: AABB
var _look: ShaderMaterial


## parts — коробки, из которых состояла вещь, в осях frame. blast — откуда ударило
## (Vector3.INF — неизвестно). ground отвечает, на какой высоте лежать куску.
## is_brief — крошка на несколько секунд: в счёт лежащих она не идёт и чужие куски не вытесняет.
## spread — здание оседает: куски срываются в течение этого времени, до того их не видно.
static func drop(parent: Node3D, parts: Array[AABB], frame: Transform3D, look: ShaderMaterial, blast: Vector3, ground: Callable, limit: int = MAX_PIECES, spread: float = 0.0, is_brief: bool = false) -> Wreckage:
	# «Тостер» заменил бы шейдер, и куски легли бы без падения: ему хватает куч.
	if Network.mode == Network.Mode.SERVER or Toaster.is_on or parts.is_empty():
		return null
	_alive = _alive.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	if not is_brief and _alive.size() >= MAX_COUNT:
		_alive.pop_front().fade_after(0.0)
	var node := Wreckage.new()
	parent.add_child(node)
	node._build(parts, frame, look, blast, ground, limit, spread)
	if not is_brief:
		_alive.append(node)
	return node


## Краска куска. Для стен берётся с самого здания, для вещей хватает цвета.
static func make_look(kind: Kind, color := Color(0.6, 0.6, 0.6), source: ShaderMaterial = null) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("kind", kind)
	look.set_shader_parameter("tint", color)
	if kind == Kind.STONE:
		look.set_shader_parameter("albedo_texture", ROCK)
	if source:
		for id: String in ["albedo_texture", "tint", "tile_size", "own_color", "repaint_share"]:
			var value: Variant = source.get_shader_parameter(id)
			if value != null:
				look.set_shader_parameter(id, value)
	return look


## Обломки уходят в землю через столько секунд.
func fade_after(seconds: float) -> void:
	_alive.erase(self)
	var tween: Tween = create_tween()
	tween.tween_interval(seconds)
	tween.tween_method(func(part: float) -> void: _look.set_shader_parameter("gone", part), 0.0, 1.0, 1.5)
	tween.tween_callback(queue_free)


func _build(parts: Array[AABB], frame: Transform3D, look: ShaderMaterial, blast: Vector3, ground: Callable, limit: int, spread: float) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visibility_range_end = VIEW_RANGE
	_look = look
	material_override = look
	var kind: int = look.get_shader_parameter("kind")
	var turn: Basis = frame.basis.orthonormalized()
	# Большую поломку показывают куски покрупнее и пореже.
	var share: float = minf(float(limit) / (parts.size() * 5.0), 1.0)
	var cut: int = 2 if share > 0.55 else 1
	var low: float = INF
	var middle := Vector3.ZERO
	for part: AABB in parts:
		low = minf(low, part.position.y)
		middle += part.get_center() / parts.size()
	middle = frame * middle
	# Кусков не хватит на все части: берём вразброс, а не подряд с одного края.
	if parts.size() * (cut * cut + 1) > limit:
		parts = parts.duplicate()
		parts.shuffle()
	var rows: Array[Array] = []
	var last: float = 0.0
	for index in parts.size():
		if rows.size() >= limit:
			break
		var part: AABB = parts[index]
		# Тонкая сторона куска стены становится толщиной плиты.
		var thin: int = part.size.min_axis_index()
		var wide: int = (thin + 1) % 3
		var long: int = (thin + 2) % 3
		var stand := Basis()
		stand[0] = Vector3.ZERO
		stand[0][wide] = 1.0
		stand[1] = Vector3.ZERO
		stand[1][thin] = 1.0
		stand[2] = stand[0].cross(stand[1])
		var from: Vector3 = frame * part.get_center()
		var push: Vector3 = _get_push(from, middle, blast)
		var start: float = (part.position.y - low) * 0.025 + randf() * 0.05
		if spread > 0.0:
			start = randf() * spread
			# К этому мигу стена успела опуститься.
			from.y = maxf(from.y - 0.5 * SINK_SPEED * start * start, (frame * Vector3.ZERO).y + 0.3)
		for a in cut:
			for b in cut:
				var size := Vector3.ZERO
				size[wide] = part.size[wide] / cut * randf_range(0.8, 1.15)
				size[long] = part.size[long] / cut * randf_range(0.8, 1.15)
				var spot: Vector3 = part.position + part.size * 0.5
				spot[wide] = part.position[wide] + part.size[wide] * (a + 0.5) / cut
				spot[long] = part.position[long] + part.size[long] * (b + 0.5) / cut
				var thick: float = clampf(part.size[thin], 0.05, 0.26) if kind != Kind.STONE else minf(size[wide], size[long]) * randf_range(0.5, 0.9)
				last = maxf(last, _add_row(rows, frame * spot + Vector3.UP * (from.y - (frame * part.get_center()).y), turn * stand, Vector3(size[wide], thick, size[long]), push, start + randf() * 0.04, ground))
		# Крошка вокруг больших плит.
		if cut == 2 or index % 3 == 0:
			var grit: float = randf_range(0.14, 0.38)
			last = maxf(last, _add_row(rows, from, turn * stand, Vector3(grit, grit * (0.6 if kind != Kind.METAL else 0.12), grit * randf_range(0.7, 1.2)), push * 1.6, start, ground))
	_fill(rows, last, spread > 0.0)


## Куда отлетает кусок: от взрыва, а если его не видно — наружу от середины.
func _get_push(from: Vector3, middle: Vector3, blast: Vector3) -> Vector3:
	var way: Vector3 = from - (blast if blast.is_finite() else middle)
	way.y = 0.0
	var near: float = 1.0
	if blast.is_finite():
		near = clampf(1.6 - way.length() / 8.0, 0.4, 1.6)
	return (way.normalized() if way.length() > 0.2 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)) * near


## Запоминает кусок: где лёг, откуда упал, как кувыркался. Возвращает, когда он остановится.
func _add_row(rows: Array[Array], from: Vector3, stand: Basis, size: Vector3, push: Vector3, start: float, ground: Callable) -> float:
	var to: Vector3 = from + push * randf_range(0.5, 2.4) + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
	to.y = minf(ground.call(to), from.y)
	# Узкий верх уцелевшей стены кусок не удержит: соскальзывает на землю рядом.
	var beside: Vector3 = to + push.normalized() * 0.9
	beside.y = minf(ground.call(Vector3(beside.x, from.y, beside.z)), from.y)
	if beside.y < to.y - 0.4:
		to = beside
	var fall: float = maxf(from.y - to.y, 0.1)
	var time: float = sqrt(2.0 * fall / GRAVITY) + randf_range(0.12, 0.35)
	# Плита ложится почти плашмя, каждая седьмая опирается на соседей.
	var tilt: float = 0.5 if randf() < 0.15 else 0.14
	var lean := Basis(Vector3.RIGHT, randf_range(-tilt, tilt)) * Basis(Vector3.BACK, randf_range(-tilt, tilt))
	var rest: Basis = lean * Basis(Vector3.UP, randf() * TAU)
	if randf() < 0.5:
		rest = rest * Basis(Vector3.RIGHT, PI)
	to.y += size.y * 0.35 + absf(tilt) * minf(size.x, size.z) * 0.12
	var spin: Quaternion = (stand * rest.inverse()).get_rotation_quaternion()
	rows.append([Transform3D(rest * Basis.from_scale(size), to), from - to, spin.get_axis() * spin.get_angle() if spin.get_angle() > 0.001 else Vector3.ZERO, start, time])
	return start + time


func _fill(rows: Array[Array], last: float, is_hidden: bool) -> void:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.use_custom_data = true
	mesh.mesh = _get_mesh()
	mesh.instance_count = rows.size()
	var box := AABB(rows[0][0].origin, Vector3.ZERO) if rows else AABB()
	for i in rows.size():
		var row: Array = rows[i]
		mesh.set_instance_transform(i, row[0])
		mesh.set_instance_custom_data(i, Color(row[1].x, row[1].y, row[1].z, row[4]))
		mesh.set_instance_color(i, Color(row[2].x, row[2].y, row[2].z, row[3]))
		rest_box = rest_box.expand(row[0].origin) if i else AABB(row[0].origin, Vector3.ZERO)
		box = box.expand(row[0].origin).expand(row[0].origin + row[1])
	multimesh = mesh
	custom_aabb = box.grow(2.5)
	_look.set_shader_parameter("age", 0.0)
	_look.set_shader_parameter("hide_waiting", is_hidden)
	var tween: Tween = create_tween()
	tween.tween_method(func(value: float) -> void: _look.set_shader_parameter("age", value), 0.0, last + 1.0, last + 1.0)


## Плоский кусок размером в метр. Контур рвёт шейдер. UV — номер точки контура
## и верх или низ, UV2 — боковая грань и край.
static func _get_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in CORNERS:
		for level: float in [1.0, 0.0]:
			_add_corner(tool, -1, level, 0.0)
			_add_corner(tool, i if level > 0.5 else i + 1, level, 0.0)
			_add_corner(tool, i + 1 if level > 0.5 else i, level, 0.0)
		for corner: Vector2 in [Vector2(i, 1), Vector2(i, 0), Vector2(i + 1, 1), Vector2(i + 1, 1), Vector2(i, 0), Vector2(i + 1, 0)]:
			_add_corner(tool, int(corner.x), corner.y, 1.0)
	_mesh = tool.commit()
	return _mesh


static func _add_corner(tool: SurfaceTool, index: int, level: float, side: float) -> void:
	var point := Vector2.ZERO
	if index >= 0:
		index %= CORNERS
		var angle: float = TAU * index / CORNERS + 0.35
		var way := Vector2(cos(angle), sin(angle))
		point = way * 0.52 / maxf(absf(way.x), absf(way.y))
	tool.set_normal(Vector3.UP if level > 0.5 else Vector3.DOWN)
	tool.set_uv(Vector2(index + 1, level))
	tool.set_uv2(Vector2(side, 0.0 if index < 0 else 1.0))
	tool.add_vertex(Vector3(point.x, level - 0.5, point.y))
