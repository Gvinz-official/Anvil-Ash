@tool
class_name LandscapeBaker
extends RefCounted
## Превращает рельеф Terrain3D в меши и карту высот, которые рисует сама игра.
## Terrain3D нужен только в редакторе: в сборку игры он не попадает.

const OUTPUT := "res://data/landscape/landscape.res"
const CHUNK := 128.0
## Половина стороны запекаемого квадрата.
const REACH := 512.0
const HEIGHT_STEP := 2.0
## Юбка по краям куска прячет щели между подробными и грубыми соседями.
const SKIRT := 3.0


static func bake(terrain: Terrain3D) -> void:
	var relief := LandscapeData.new()
	relief.reach = REACH
	relief.step = HEIGHT_STEP
	var side := int(REACH * 2.0 / HEIGHT_STEP) + 1
	relief.side = side
	relief.heights.resize(side * side)
	for row in side:
		for column in side:
			var at := Vector3(column * HEIGHT_STEP - REACH, 0.0, row * HEIGHT_STEP - REACH)
			var height: float = terrain.data.get_height(at)
			relief.heights[row * side + column] = 0.0 if is_nan(height) else height
	# Крайний ряд лежит уже за участками: повторяет соседний.
	for i in side:
		relief.heights[(side - 1) * side + i] = relief.heights[(side - 2) * side + i]
	for i in side:
		relief.heights[i * side + side - 1] = relief.heights[i * side + side - 2]
	var count := int(REACH * 2.0 / CHUNK)
	for row in count:
		for column in count:
			var corner := Vector2(column, row) * CHUNK - Vector2.ONE * REACH
			var middle := corner + Vector2.ONE * CHUNK * 0.5
			var ring := maxf(absf(middle.x), absf(middle.y))
			var step := 2.0 if ring < CHUNK else 4.0 if ring < CHUNK * 2.0 else 8.0
			relief.meshes.append(_build(relief, corner, step))
	DirAccess.make_dir_recursive_absolute(OUTPUT.get_base_dir())
	var error := ResourceSaver.save(relief, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	print("рельеф запечён: %d кусков, %s" % [relief.meshes.size(), error_string(error)])


static func _build(relief: LandscapeData, corner: Vector2, step: float) -> ArrayMesh:
	var cells := int(CHUNK / step)
	var row_size := cells + 3
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var indices := PackedInt32Array()
	for row in row_size:
		for column in row_size:
			var cell := Vector2i(clampi(column - 1, 0, cells), clampi(row - 1, 0, cells))
			var at := corner + Vector2(cell) * step
			var height := relief.get_height(at)
			var normal := Vector3(
				relief.get_height(at - Vector2(step, 0)) - relief.get_height(at + Vector2(step, 0)),
				step * 2.0,
				relief.get_height(at - Vector2(0, step)) - relief.get_height(at + Vector2(0, step))
			).normalized()
			var is_skirt := row == 0 or column == 0 or row == row_size - 1 or column == row_size - 1
			points.append(Vector3(at.x, height - (SKIRT if is_skirt else 0.0), at.y))
			normals.append(normal)
			var tangent := Vector3(normal.y, -normal.x, 0.0).normalized()
			tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
	for row in row_size - 1:
		for column in row_size - 1:
			var a := row * row_size + column
			indices.append_array([a, a + 1, a + row_size, a + 1, a + row_size + 1, a + row_size])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
