@tool
extends EditorScenePostImport
## Готовит модели к игре: подставляет общие материалы, прячет силуэт для теней, режет большие
## модели на участки и убирает из сеток то, чего всё равно не видно.

const MATERIALS := "res://assets/materials/models/%s.tres"

## Слитные модели двора и деревни всегда «рядом» с игроком. Участки такой ширины видеокарта
## отбрасывает за спиной и упрощает вдали по отдельности.
const CELLS := {"yard": 12.0, "village": 12.0, "field": 14.0}
## Замок виден только издалека и целиком.
const WHOLE: Array[String] = ["Castle", "Shadow"]

## На столько метров сетка может отойти от исходной: вблизи это меньше пикселя.
const TOLERANCE := 0.0012
## Вещи у самых глаз игрока.
const CLOSE: Array[String] = ["smith_hammer_hand", "smith_tongs_hand", "fighter_hand", "hammer", "tongs", "graver"]
const CLOSE_TOLERANCE := 0.0004
## Мельче этого урезать незачем.
const MIN_TRIANGLES := 3000

## Части, которые бросают тень сами, хотя у модели есть силуэт.
const OWN_SHADOW := {"yard": ["Yard", "Trees"]}
## Дальше тень от этих моделей всё равно не рисуется или не видна.
const NO_SHADOW: Array[String] = ["forge_coals", "smelter_heap"]


func _post_import(scene: Node) -> Object:
	var file := get_source_file().get_file().get_basename()
	var shadow := scene.get_node_or_null("Shadow") as MeshInstance3D
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D"):
		for i in node.mesh.get_surface_count():
			var material_name := node.mesh.surface_get_material(i).resource_name
			node.mesh.surface_set_material(i, load(MATERIALS % material_name))
		if node == shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif String(node.name) in OWN_SHADOW.get(file, []):
			pass
		elif shadow or file in NO_SHADOW or node.name == "Castle":
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if file in CELLS and not node.name in WHOLE:
			_split(scene, node, CELLS[file])
		elif node != shadow:
			node.mesh = _trim(node.mesh, CLOSE_TOLERANCE if file in CLOSE else TOLERANCE)
	return scene


## Первый участок остаётся в самом узле, остальные становятся его детьми.
func _split(scene: Node, node: MeshInstance3D, cell: float) -> void:
	# Участок -> номер поверхности -> индексы вершин.
	var cells := {}
	for surface in node.mesh.get_surface_count():
		var arrays := node.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, index.size(), 3):
			var middle := (points[index[t]] + points[index[t + 1]] + points[index[t + 2]]) / 3.0
			var key := Vector2i(floori(middle.x / cell), floori(middle.z / cell))
			if not cells.has(key):
				cells[key] = {}
			if not cells[key].has(surface):
				cells[key][surface] = PackedInt32Array()
			cells[key][surface].append_array(index.slice(t, t + 3))
	var source := node.mesh
	var target := node
	for key: Vector2i in cells:
		if target == null:
			target = MeshInstance3D.new()
			target.name = "%s_%d_%d" % [node.name, key.x, key.y]
			target.cast_shadow = node.cast_shadow
			node.add_child(target)
			target.owner = scene
		var piece := ArrayMesh.new()
		for surface: int in cells[key]:
			_add_part(piece, source, surface, cells[key][surface])
		target.mesh = _trim(piece, TOLERANCE, true)
		target = null


func _add_part(piece: ArrayMesh, source: Mesh, surface: int, index: PackedInt32Array, lods := {}, shadow: ArrayMesh = null) -> void:
	# Остаются только вершины, на которые кто-то ссылается.
	var arrays := source.surface_get_arrays(surface)
	var total: int = arrays[Mesh.ARRAY_VERTEX].size()
	var place := PackedInt32Array()
	place.resize(total)
	place.fill(-1)
	var kept := PackedInt32Array()
	# Упрощённые сетки могут опираться на вершины, которых нет в подробной.
	var users: Array = lods.values()
	users.push_front(index)
	for user: PackedInt32Array in users:
		for old in user:
			if place[old] < 0:
				place[old] = kept.size()
				kept.append(old)
	for i in index.size():
		index[i] = place[index[i]]
	for channel in Mesh.ARRAY_MAX:
		if arrays[channel] == null or channel == Mesh.ARRAY_INDEX:
			continue
		var width: int = arrays[channel].size() / total
		var packed: Variant = arrays[channel].duplicate()
		packed.resize(kept.size() * width)
		for i in kept.size():
			for k in width:
				packed[i * width + k] = arrays[channel][kept[i] * width + k]
		arrays[channel] = packed
	arrays[Mesh.ARRAY_INDEX] = index
	var moved := {}
	for error: float in lods:
		var coarse: PackedInt32Array = lods[error]
		for i in coarse.size():
			coarse[i] = place[coarse[i]]
		moved[error] = coarse
	var flags: int = source.surface_get_format(surface) & (
		Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	)
	piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], moved, flags)
	piece.surface_set_material(piece.get_surface_count() - 1, source.surface_get_material(surface))
	if shadow:
		_add_shadow_part(shadow, arrays, moved, flags)


## Самой подробной становится первая сетка, которую не отличить от исходной; дальше идут упрощённые.
func _trim(mesh: Mesh, tolerance: float, always := false) -> Mesh:
	var draft := ImporterMesh.new()
	var is_heavy := always
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		is_heavy = is_heavy or arrays[Mesh.ARRAY_INDEX].size() / 3 >= MIN_TRIANGLES
		draft.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_material(i), "", mesh.surface_get_format(i))
	if not is_heavy:
		return mesh
	draft.generate_lods(60.0, 25.0, [])
	var result := ArrayMesh.new()
	var shadow := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var index: PackedInt32Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX]
		var lods := {}
		for k in draft.get_surface_lod_count(i):
			var error := draft.get_surface_lod_size(i, k)
			if error <= tolerance:
				index = draft.get_surface_lod_indices(i, k)
			else:
				lods[error] = draft.get_surface_lod_indices(i, k)
		_add_part(result, mesh, i, index, lods, shadow)
	result.shadow_mesh = shadow
	return result


## Тени и глубина не различают грани и развёртку: вершины в одной точке сливаются в одну.
## Числа и точность те же, что у самой модели: иначе глубина не совпадёт и проступят дыры.
func _add_shadow_part(shadow: ArrayMesh, arrays: Array, lods: Dictionary, flags: int) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var first := {}
	var place := PackedInt32Array()
	place.resize(points.size())
	for i in points.size():
		place[i] = first.get_or_add(points[i], i)
	var lean := []
	lean.resize(Mesh.ARRAY_MAX)
	for channel: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		lean[channel] = arrays[channel]
	lean[Mesh.ARRAY_INDEX] = _weld(arrays[Mesh.ARRAY_INDEX], place)
	var coarse := {}
	for error: float in lods:
		coarse[error] = _weld(lods[error], place)
	shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, lean, [], coarse, flags)


func _weld(index: PackedInt32Array, place: PackedInt32Array) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(index.size())
	for i in index.size():
		result[i] = place[index[i]]
	return result
