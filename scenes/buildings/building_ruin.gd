class_name BuildingRuin
extends RefCounted
## Разрушение одного здания. Стены и крыша делятся на куски примерно по два
## метра: каждый ломается отдельно, а в шейдере на его месте появляется дыра.
## Кусок без опоры падает. Когда сломана половина стен первого этажа,
## здание рушится целиком. Делим в начале боя, а дырявые материалы надеваем при первом
## попадании: целым зданиям они не нужны.

const SHADER: Shader = preload("res://scenes/buildings/building_ruined.gdshader")
const GLOW: Shader = preload("res://scenes/buildings/room_glow_ruined.gdshader")
const SIMPLE: Shader = preload("res://scripts/toaster_ruined.gdshader")
## Длина и высота куска, в метрах.
const PIECE := Vector3(2.0, 1.7, 2.0)
## Размер кубика объёмной картинки.
const CELL: float = 0.5
const WALL_HEALTH: float = 15.0
## Доля сломанных стен первого этажа, после которой здание не стоит.
const COLLAPSE_SHARE: float = 0.5
## Наружные стены, а за ними внутренние: краску обломков даёт первая найденная.
const WALLS: Array[String] = ["clad", "clad2", "rustclad", "block", "white", "panel", "plaster"]
## На сколько от середины наружной стены выступают навесные детали.
const SKIN_REACH: float = 0.75
## Чем закрашены кубики треснувшего и сломанного куска.
const CRACKED: int = 74
const GONE: int = 255


class Piece:
	var box: AABB
	var shape: CollisionShape3D
	var left: float = WALL_HEALTH
	## 0 — цел, 1 — треснул, 2 — сломан.
	var stage: int = 0
	## Стена первого этажа: на ней всё держится.
	var is_base: bool = false


var building: Building
var pieces: Array[Piece] = []
var is_collapsed: bool = false

## Мебель, лестницы и прочее, что пропадает только вместе со зданием.
var _others: Array[CollisionShape3D] = []
var _base_count: int = 0
## Номера соседних кусков для каждого куска. Заполняется при первом обвале.
var _near: Array[PackedInt32Array] = []
## На какую высоту над пропавшим перекрытием пропадает то, что на нём стояло.
const LOAD_HEIGHT: float = 2.4
var _origin: Vector3
var _cells: Vector3i
var _bytes: PackedByteArray
var _texture: ImageTexture3D
## Дырявые материалы здания: через них обвал опускает стены.
var _worn: Array[ShaderMaterial] = []
var _fall: Tween
var _is_falling: bool = false
var _is_trimming: bool = false


func _init(owner: Building) -> void:
	building = owner
	building.get_node("Body").set_meta(Team.RUIN, self)
	_split()
	var props: CollisionShape3D = building.get_node_or_null("PropsBody/Shape")
	if props:
		_others.append(props)


## Режет столкновения на куски. У всех игроков выходит одинаково.
func _split() -> void:
	var body: Node3D = building.get_node("Body")
	for shape: Node in body.get_children():
		if not shape is CollisionShape3D or not shape.shape is BoxShape3D:
			continue
		var size: Vector3 = shape.shape.size
		var box := AABB(shape.position - size * 0.5, size)
		var is_wall: bool = minf(size.x, size.z) <= 0.4 and size.y >= 0.5 and maxf(size.x, size.z) >= 0.6
		var is_roof: bool = size.y <= 0.45 and size.x * size.z > 3.0 and box.position.y > 1.5
		if not shape.basis.is_equal_approx(Basis.IDENTITY) or not (is_wall or is_roof):
			# Пол первого этажа остаётся всегда.
			if box.end.y > 0.4 or not shape.basis.is_equal_approx(Basis.IDENTITY):
				_others.append(shape)
			continue
		var count := Vector3i((size / PIECE).ceil()).max(Vector3i.ONE)
		if is_roof:
			count.y = 1
		var step: Vector3 = size / Vector3(count)
		var form := BoxShape3D.new()
		form.size = step
		for x in count.x:
			for y in count.y:
				for z in count.z:
					var piece := Piece.new()
					piece.box = AABB(box.position + step * Vector3(x, y, z), step)
					piece.shape = CollisionShape3D.new()
					piece.shape.shape = form
					piece.shape.position = piece.box.get_center()
					piece.is_base = is_wall and piece.box.position.y < 1.9
					_base_count += int(piece.is_base)
					body.add_child(piece.shape)
					pieces.append(piece)
		shape.queue_free()


# --- Только на сервере ---

## Взрыв рядом. Возвращает номера кусков, которые теперь выглядят иначе: треснули и сломались.
func hurt(point: Vector3, radius: float, damage: float) -> Array[PackedInt32Array]:
	var cracked: PackedInt32Array = []
	var gone: PackedInt32Array = []
	var own: Vector3 = building.to_local(point)
	for i in pieces.size():
		var piece: Piece = pieces[i]
		if piece.stage == 2:
			continue
		var gap: float = own.distance_to(own.clamp(piece.box.position, piece.box.end))
		if gap > radius:
			continue
		piece.left -= damage * (1.0 - 0.5 * gap / maxf(radius, 0.1))
		if piece.left <= 0.0:
			gone.append(i)
		elif piece.left <= WALL_HEALTH * 0.55 and piece.stage == 0:
			cracked.append(i)
	if gone:
		_find_loose(gone)
	return [cracked, gone]


## Кусок, под которым пусто и который не держат соседи, тоже упадёт.
## Соседей каждого куска считаем один раз: в больших зданиях кусков полторы тысячи,
## и перебор «каждый с каждым» на каждый взрыв подвешивал игру на полсекунды.
func _find_loose(gone: PackedInt32Array) -> void:
	if _near.is_empty():
		_find_neighbours()
	var is_gone := PackedByteArray()
	is_gone.resize(pieces.size())
	for index: int in gone:
		is_gone[index] = 1
	var from: int = 0
	while from < gone.size():
		var broken: AABB = pieces[gone[from]].box
		var around: PackedInt32Array = _near[gone[from]]
		from += 1
		for i: int in around:
			var piece: Piece = pieces[i]
			if piece.stage == 2 or is_gone[i] == 1 or piece.box.position.y < broken.end.y - 0.3:
				continue
			var support: int = 0
			for k: int in _near[i]:
				var other: Piece = pieces[k]
				if other.stage < 2 and is_gone[k] == 0 and other.box.position.y < piece.box.end.y - 0.2:
					support += 1
			if support <= 1:
				gone.append(i)
				is_gone[i] = 1


## Кто кого касается. Куски раскладываем по клеткам, чтобы не сравнивать все со всеми.
func _find_neighbours() -> void:
	const CELL_SIZE: float = 3.0
	var cells: Dictionary[Vector3i, PackedInt32Array] = {}
	for i in pieces.size():
		var box: AABB = pieces[i].box.grow(0.1)
		var low := Vector3i((box.position / CELL_SIZE).floor())
		var high := Vector3i((box.end / CELL_SIZE).floor())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var key := Vector3i(x, y, z)
					if not cells.has(key):
						cells[key] = PackedInt32Array()
					cells[key].append(i)
	_near.resize(pieces.size())
	for i in pieces.size():
		var box: AABB = pieces[i].box.grow(0.1)
		var low := Vector3i((box.position / CELL_SIZE).floor())
		var high := Vector3i((box.end / CELL_SIZE).floor())
		var found: Dictionary[int, bool] = {}
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					for k: int in cells[Vector3i(x, y, z)]:
						if k != i and not found.has(k) and box.intersects(pieces[k].box):
							found[k] = true
		var list := PackedInt32Array(found.keys())
		list.sort()
		_near[i] = list


func is_too_weak() -> bool:
	var broken: int = 0
	for piece: Piece in pieces:
		broken += int(piece.is_base and piece.stage == 2)
	return not is_collapsed and broken > _base_count * COLLAPSE_SHARE


## Что чинить сейчас: сначала низ, потом верх.
func pick_repairs(share: float, bodies: Array[Vector3]) -> PackedInt32Array:
	var broken: Array[int] = []
	for i in pieces.size():
		if pieces[i].stage > 0:
			broken.append(i)
	broken.sort_custom(func(a: int, b: int) -> bool: return pieces[a].box.position.y < pieces[b].box.position.y - 0.1)
	var result: PackedInt32Array = []
	for i: int in broken:
		if result.size() >= maxi(ceili(broken.size() * share), 12):
			break
		var box: AABB = pieces[i].box.grow(1.0)
		# Не замуровываем того, кто стоит в проломе.
		if not bodies.any(func(point: Vector3) -> bool: return box.has_point(building.to_local(point) + Vector3.UP)):
			result.append(i)
	return result


# --- У всех ---

func set_stage(items: PackedInt32Array, stage: int) -> void:
	_wear()
	var shapes: Array[CollisionShape3D] = []
	for i: int in items:
		var piece: Piece = pieces[i]
		piece.stage = stage
		shapes.append(piece.shape)
		if stage == 0:
			piece.left = WALL_HEALTH
		_mark(piece.box, [0, CRACKED, GONE][stage])
		_mark_load(i, stage)
	_switch_shapes.call_deferred(shapes, stage == 2)
	if stage < 2 and _texture:
		# Соседняя дыра могла закраситься вместе с починенным куском.
		for piece: Piece in pieces:
			if piece.stage == 2:
				_mark(piece.box, GONE)
	_send_map()
	_trim_later()


## is_shown — показать, как здание оседает. Вошедшему посреди боя не показываем.
func collapse(value: bool, is_shown: bool = false) -> void:
	_wear()
	is_collapsed = value
	_stop_fall()
	if value:
		for shape: CollisionShape3D in building.tops:
			shape.set_deferred("disabled", true)
	else:
		_trim_later()
	var shapes: Array[CollisionShape3D] = _others.duplicate()
	if value:
		for piece: Piece in pieces:
			piece.stage = 2
			piece.left = 0.0
			shapes.append(piece.shape)
	_switch_shapes.call_deferred(shapes, value)
	if _texture:
		building.get_node("Lights").visible = not value
		if value and is_shown:
			_start_fall()
			return
		_draw_collapse(value)


## Несколько взрывов за один шаг — одна пересборка.
func _trim_later() -> void:
	if _texture and building.tops and not _is_trimming:
		_is_trimming = true
		_trim_tops.call_deferred()


## Техника над проломом пропала с глаз — убираем и её столкновения: иначе герой
## вставал бы на воздух.
func _trim_tops() -> void:
	_is_trimming = false
	if not is_instance_valid(building):
		return
	for i in building.tops.size():
		var whole: PackedVector3Array = building.top_faces[i]
		var left := PackedVector3Array()
		for k in range(0, whole.size(), 3):
			if not _is_gone_at((whole[k] + whole[k + 1] + whole[k + 2]) / 3.0):
				left.append_array(whole.slice(k, k + 3))
		var shape: CollisionShape3D = building.tops[i]
		shape.disabled = is_collapsed or left.is_empty()
		if left and left.size() != (shape.shape as ConcavePolygonShape3D).get_faces().size():
			(shape.shape as ConcavePolygonShape3D).set_faces(left)


func _is_gone_at(own: Vector3) -> bool:
	var cell := Vector3i(((own - _origin) / CELL).floor()).clamp(Vector3i.ZERO, _cells - Vector3i.ONE)
	return _bytes[(cell.z * _cells.y + cell.y) * _cells.x + cell.x] == GONE


## Включает или выключает столкновения разом. Физика пересобирает тело после каждой
## правки, и на доме из четырёхсот кусков это был рывок в 30–100 мс. Поэтому на миг
## вынимаем тело из мира, правим всё и возвращаем: пересборка будет одна.
func _switch_shapes(shapes: Array[CollisionShape3D], is_off: bool) -> void:
	if not is_instance_valid(building) or not building.is_inside_tree():
		return
	var body: RID = building.get_node("Body").get_rid()
	var space: RID = PhysicsServer3D.body_get_space(body)
	PhysicsServer3D.body_set_space(body, RID())
	for shape: CollisionShape3D in shapes:
		shape.disabled = is_off
	PhysicsServer3D.body_set_space(body, space)


## Здание уходит в землю с ускорением, и только потом на его месте остаются огрызки стен.
func _start_fall() -> void:
	_is_falling = true
	_fall = building.create_tween()
	var time: float = get_fall_time()
	_fall.tween_method(func(now: float) -> void: _set_sink(0.5 * Wreckage.SINK_SPEED * now * now), 0.0, time, time)
	_fall.tween_callback(func() -> void:
		_stop_fall()
		_draw_collapse(true))


func get_fall_time() -> float:
	return sqrt(2.0 * (building.size.y + 3.0) / 0.8 / Wreckage.SINK_SPEED)


func _stop_fall() -> void:
	_is_falling = false
	if _fall:
		_fall.kill()
		_fall = null
		_set_sink(0.0)


func _set_sink(value: float) -> void:
	for material: ShaderMaterial in _worn:
		material.set_shader_parameter("ruin_sink", value)


func _draw_collapse(value: bool) -> void:
	if _texture:
		_bytes.fill(0)
		if value:
			# Остаются пол и невысокие огрызки стен.
			var low: int = ceili((0.55 - _origin.y) / CELL)
			for i in _bytes.size():
				if i / _cells.x % _cells.y >= low:
					_bytes[i] = GONE
				elif i / _cells.x % _cells.y == low - 1:
					_bytes[i] = 120
		else:
			for i in pieces.size():
				if pieces[i].stage > 0:
					_mark(pieces[i].box, [0, CRACKED, GONE][pieces[i].stage])
					_mark_load(i, pieces[i].stage)
	_send_map()


func describe() -> Array:
	var cracked: PackedInt32Array = []
	var gone: PackedInt32Array = []
	for i in pieces.size():
		if pieces[i].stage == 1:
			cracked.append(i)
		elif pieces[i].stage == 2:
			gone.append(i)
	return [is_collapsed, cracked, gone]


## Видна ли в этой точке дыра. Повторяет get_ruin из ruin.gdshaderinc:
## меняешь там — меняй и здесь, иначе пули будут биться о воздух.
func is_hole(point: Vector3) -> bool:
	if _texture == null:
		return false
	if _is_falling:
		return building.to_local(point).y > 0.4
	var place: Vector3 = (building.to_local(point) - _origin) / CELL - Vector3.ONE * 0.5
	var from := Vector3i(place.floor())
	var part: Vector3 = place - Vector3(from)
	var whole: float = 0.0
	for i in 8:
		var side := Vector3i(i & 1, i >> 1 & 1, i >> 2)
		var cell: Vector3i = (from + side).clamp(Vector3i.ZERO, _cells - Vector3i.ONE)
		var share: float = (part.x if side.x else 1.0 - part.x) * (part.y if side.y else 1.0 - part.y) * (part.z if side.z else 1.0 - part.z)
		whole += _bytes[(cell.z * _cells.y + cell.y) * _cells.x + cell.x] / 255.0 * share
	return whole > 0.01 and whole + (_noise(point * 3.1) * 0.65 + _noise(point * 9.0) * 0.35 - 0.5) * 0.42 > 0.5


static func _noise(point: Vector3) -> float:
	var from := Vector3i(point.floor())
	var part: Vector3 = point - Vector3(from)
	part = part * part * (Vector3.ONE * 3.0 - 2.0 * part)
	var sum: float = 0.0
	for i in 8:
		var side := Vector3i(i & 1, i >> 1 & 1, i >> 2)
		sum += _hash(from + side) * (part.x if side.x else 1.0 - part.x) * (part.y if side.y else 1.0 - part.y) * (part.z if side.z else 1.0 - part.z)
	return sum


static func _hash(cell: Vector3i) -> float:
	var n: int = (cell.x * 73856093 ^ cell.y * 19349663 ^ cell.z * 83492791) & 0xFFFFFFFF
	n = (n ^ n >> 13) * 1274126177 & 0xFFFFFFFF
	return float((n ^ n >> 16) & 0xFFFF) / 65535.0


## Из чего сделаны стены снаружи: этой же краской красим обломки.
func get_wall_paint() -> ShaderMaterial:
	var best: int = WALLS.size()
	var paint: ShaderMaterial = null
	for mesh: MeshInstance3D in building.get_node("Model").find_children("Shell*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var place: int = WALLS.find(mesh.mesh.surface_get_material(i).resource_name)
			if place >= 0 and place < best:
				best = place
				paint = building.get_paint(mesh, i) as ShaderMaterial
	return paint


func get_center(index: int) -> Vector3:
	return building.to_global(pieces[index].box.get_center())


# --- Вид ---

func _wear() -> void:
	if _texture == null and Network.mode != Network.Mode.SERVER:
		_make_map()
		_dress()


func _make_map() -> void:
	_origin = Vector3(-building.size.x * 0.5 - 1.0, -0.75, -building.size.z * 0.5 - 1.0)
	_cells = Vector3i(((building.size + Vector3(2.0, 2.75, 2.0)) / CELL).ceil())
	_bytes.resize(_cells.x * _cells.y * _cells.z)
	_texture = ImageTexture3D.new()
	_texture.create(Image.FORMAT_R8, _cells.x, _cells.y, _cells.z, false, _get_images())


func _get_images() -> Array[Image]:
	var images: Array[Image] = []
	var layer: int = _cells.x * _cells.y
	for z in _cells.z:
		images.append(Image.create_from_data(_cells.x, _cells.y, false, Image.FORMAT_R8, _bytes.slice(z * layer, (z + 1) * layer)))
	return images


func _send_map() -> void:
	if _texture:
		_texture.update(_get_images())


## Закрашивает кубики, которые занимает кусок. Стена тонкая, поэтому берём с запасом.
func _mark(box: AABB, value: int) -> void:
	if _texture == null:
		return
	var pad := Vector3(0.38 if box.size.x < 0.5 else 0.04, 0.38 if box.size.y < 0.5 else 0.04, 0.38 if box.size.z < 0.5 else 0.04)
	var low: Vector3 = box.position - pad
	var high: Vector3 = box.end + pad
	# С наружной стены свисают козырьки и кондиционеры: дыра забирает и их.
	for axis: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		var middle: float = box.get_center()[axis]
		if box.size[axis] < 0.5 and absf(middle) > building.size[axis] * 0.5 - 0.5:
			if middle > 0.0:
				high[axis] = middle + SKIN_REACH
			else:
				low[axis] = middle - SKIN_REACH
	var from := Vector3i(((low - _origin) / CELL - Vector3.ONE * 0.5).ceil()).max(Vector3i.ZERO)
	var to := Vector3i(((high - _origin) / CELL - Vector3.ONE * 0.5).floor()).min(_cells - Vector3i.ONE)
	for z in range(from.z, to.z + 1):
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				_bytes[(z * _cells.y + y) * _cells.x + x] = value


## То, что стояло на перекрытии: мебель, ящики, вентиляция на крыше. Перекрытия
## нет — пропадает и это, иначе вещи висят в воздухе. Стены, которые рядом ещё
## держатся, рисуем заново: столб над дырой задевает и их.
func _mark_load(index: int, stage: int) -> void:
	var box: AABB = pieces[index].box
	if _texture == null or stage == 1 or box.size.y > 0.5:
		return
	_mark(AABB(box.position + Vector3.UP * box.size.y, Vector3(box.size.x, LOAD_HEIGHT, box.size.z)), GONE if stage == 2 else 0)
	if _near.is_empty():
		_find_neighbours()
	for k: int in _near[index]:
		var other: Piece = pieces[k]
		if other.box.size.y > 0.5 and (other.stage < 2 or stage == 0):
			_mark(other.box, [0, CRACKED, GONE][other.stage])


## Игрок сменил качество: дыры те же, краска другая.
func redress() -> void:
	if _texture:
		_dress()
		_trim_later()


## Меняет материалы здания на такие же, но с дырами.
func _dress() -> void:
	var fresh: Dictionary[Material, ShaderMaterial] = {}
	_worn.clear()
	for mesh: MeshInstance3D in building.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var old: Material = building.get_paint(mesh, i)
			if old == null:
				continue
			if Toaster.is_on:
				old = Toaster.get_paint(old)
			if not fresh.has(old):
				fresh[old] = _make_ruined(old)
				_worn.append(fresh[old])
			mesh.set_surface_override_material(i, fresh[old])


func _make_ruined(old: Material) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	var source := old as ShaderMaterial
	if source and source.shader == Building.SHADER:
		made.shader = SHADER
	elif source and source.shader == Building.GLOW:
		made.shader = GLOW
	elif source and source.shader == Toaster.PAINT:
		made.shader = SIMPLE
	if made.shader:
		for item: Dictionary in source.shader.get_shader_uniform_list():
			var value: Variant = source.get_shader_parameter(item.name)
			if value != null:
				made.set_shader_parameter(item.name, value)
	else:
		# Лампы и прочая мелочь: просто светятся своим цветом.
		var plain := old as BaseMaterial3D
		made.shader = GLOW
		made.set_shader_parameter("kind", 3)
		made.set_shader_parameter("color", plain.emission if plain and plain.emission_enabled else plain.albedo_color if plain else Color(0.2, 0.2, 0.22))
		made.set_shader_parameter("power", plain.emission_energy_multiplier if plain and plain.emission_enabled else 0.15)
	made.set_shader_parameter("ruin_map", _texture)
	made.set_shader_parameter("ruin_frame", Projection(building.global_transform.affine_inverse()))
	made.set_shader_parameter("ruin_origin", _origin)
	made.set_shader_parameter("ruin_size", Vector3(_cells) * CELL)
	return made
