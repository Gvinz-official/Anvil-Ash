class_name Fracture
extends RefCounted
## Раскалывает замкнутый меш на куски по ячейкам Вороного и закрывает места скола.
## Каждый кусок — часть меша, которая ближе к своей точке, чем к остальным.

const SNAP := 0.00005


## Кусок: меш вокруг собственного центра и место этого центра в исходном меше.
class Piece:
	var mesh: ArrayMesh
	var center: Vector3
	var volume: float


## grain растягивает куски: у дерева они длинные вдоль волокон (большое число — короче по этой оси).
static func shatter(mesh: Mesh, count: int, rng: RandomNumberGenerator, grain := Vector3.ONE) -> Array[Piece]:
	var box := mesh.get_aabb()
	var seeds := PackedVector3Array()
	for i in count:
		seeds.append(box.position + box.size * Vector3(rng.randf(), rng.randf(), rng.randf()))
	var metric := grain * grain
	var source: Array[Dictionary] = []
	for surface in mesh.get_surface_count():
		source.append_array(_read_triangles(mesh, surface))
	var pieces: Array[Piece] = []
	for i in count:
		var cell := source
		for j in count:
			if i == j or cell.is_empty():
				continue
			var normal := ((seeds[j] - seeds[i]) * metric).normalized()
			cell = _clip(cell, Plane(normal, (seeds[i] + seeds[j]) * 0.5))
		if cell.size() >= 4:
			var piece := _build(cell)
			if piece:
				pieces.append(piece)
	return pieces


static func get_volume(mesh: Mesh) -> float:
	var total := 0.0
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		total += faces[i].dot(faces[i + 2].cross(faces[i + 1])) / 6.0
	return total


## Треугольник — словарь из трёх точек, нормалей, развёртки и цветов.
static func _read_triangles(mesh: Mesh, surface: int) -> Array[Dictionary]:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV]:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	var colors := PackedColorArray()
	if arrays[Mesh.ARRAY_COLOR]:
		colors = arrays[Mesh.ARRAY_COLOR]
	var order := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX]:
		order = arrays[Mesh.ARRAY_INDEX]
	else:
		order.resize(points.size())
		for i in points.size():
			order[i] = i
	var result: Array[Dictionary] = []
	for i in range(0, order.size(), 3):
		var tri := {"p": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray()}
		for k in 3:
			var v := order[i + k]
			tri.p.append(points[v])
			tri.n.append(normals[v])
			tri.uv.append(uvs[v] if uvs else Vector2.ZERO)
			tri.c.append(colors[v] if colors else Color.WHITE)
		result.append(tri)
	return result


## Оставляет то, что за плоскостью, и затягивает срез.
static func _clip(cell: Array[Dictionary], plane: Plane) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	var cuts: Array[PackedVector3Array] = []
	var tint := Color.WHITE
	for tri in cell:
		var points: PackedVector3Array = tri.p
		var d := [plane.distance_to(points[0]), plane.distance_to(points[1]), plane.distance_to(points[2])]
		if d[0] <= 0.0 and d[1] <= 0.0 and d[2] <= 0.0:
			kept.append(tri)
			continue
		if d[0] > 0.0 and d[1] > 0.0 and d[2] > 0.0:
			continue
		tint = tri.c[0]
		var polygon := {"p": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray()}
		var edge := PackedVector3Array()
		for k in 3:
			var next := (k + 1) % 3
			if d[k] <= 0.0:
				_push(polygon, tri, k, k, 0.0)
			if (d[k] <= 0.0) != (d[next] <= 0.0):
				# Точку на ребре считаем от одного и того же конца: у соседей она совпадёт.
				var a := k if points[k] < points[next] else next
				var b := next if a == k else k
				_push(polygon, tri, a, b, d[a] / (d[a] - d[b]))
				edge.append(polygon.p[-1])
		for k in range(1, polygon.p.size() - 1):
			var part := {"p": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray()}
			for v: int in [0, k, k + 1]:
				_push(part, polygon, v, v, 0.0)
			kept.append(part)
		if edge.size() == 2 and edge[0].distance_squared_to(edge[1]) > SNAP * SNAP:
			cuts.append(edge)
	for contour in _join(cuts):
		_cap(kept, contour, plane.normal, tint)
	return kept


static func _push(to: Dictionary, from: Dictionary, a: int, b: int, weight: float) -> void:
	to.p.append(from.p[a].lerp(from.p[b], weight))
	to.n.append(from.n[a].lerp(from.n[b], weight))
	to.uv.append(from.uv[a].lerp(from.uv[b], weight))
	to.c.append(from.c[a].lerp(from.c[b], weight))


## Собирает отрезки среза в отдельные контуры: у подковы плоскость режет обе ветви.
static func _join(cuts: Array[PackedVector3Array]) -> Array[Array]:
	var parent := {}
	var find := func(key: Vector3i) -> Vector3i:
		while parent[key] != key:
			key = parent[key]
		return key
	var keys: Array[Vector3i] = []
	for cut in cuts:
		var a := Vector3i((cut[0] / SNAP / 4.0).round())
		var b := Vector3i((cut[1] / SNAP / 4.0).round())
		for key: Vector3i in [a, b]:
			if not parent.has(key):
				parent[key] = key
		parent[find.call(a)] = find.call(b)
		keys.append(a)
	var contours := {}
	for i in cuts.size():
		var root: Vector3i = find.call(keys[i])
		if not contours.has(root):
			contours[root] = []
		contours[root].append(cuts[i])
	var result: Array[Array] = []
	result.assign(contours.values())
	return result


static func _cap(cell: Array[Dictionary], contour: Array, normal: Vector3, tint: Color) -> void:
	var middle := Vector3.ZERO
	for cut: PackedVector3Array in contour:
		middle += cut[0] + cut[1]
	middle /= contour.size() * 2.0
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := normal.cross(side)
	for cut: PackedVector3Array in contour:
		var a := cut[0]
		var b := cut[1]
		# Лицевая сторона смотрит наружу, на отрезанную половину.
		if (b - middle).cross(a - middle).dot(normal) < 0.0:
			a = cut[1]
			b = cut[0]
		var tri := {"p": PackedVector3Array([middle, a, b]), "n": PackedVector3Array([normal, normal, normal]), "uv": PackedVector2Array(), "c": PackedColorArray()}
		for point: Vector3 in tri.p:
			tri.uv.append(Vector2(point.dot(side), point.dot(up)))
			# Свежий скол светлее поверхности.
			tri.c.append(Color(minf(tint.r * 1.25, 1.0), minf(tint.g * 1.25, 1.0), minf(tint.b * 1.25, 1.0), tint.a))
		cell.append(tri)


static func _build(cell: Array[Dictionary]) -> Piece:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	for tri in cell:
		points.append_array(tri.p)
		normals.append_array(tri.n)
		uvs.append_array(tri.uv)
		colors.append_array(tri.c)
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	var piece := Piece.new()
	piece.center = box.get_center()
	for i in points.size():
		points[i] -= piece.center
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	piece.mesh = tool.commit()
	piece.volume = get_volume(piece.mesh)
	return piece if piece.volume > 1e-9 else null
