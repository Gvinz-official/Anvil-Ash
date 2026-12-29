class_name ForgeMeshBuilder
extends RefCounted
## Строит low-poly меш заготовки по ForgeShape и прогрессу каждой зоны.

const SEGMENTS := 48
const CROSS_SEGMENTS := 12

## Центры зон на верхней поверхности, в координатах меша.
var zone_points: PackedVector3Array = []
## Места отверстий под гвозди на верхней поверхности.
var hole_points: PackedVector3Array = []

var _edges := PackedColorArray()


func build(shape: ForgeShape, zones: PackedFloat32Array) -> ArrayMesh:
	var angles := PackedFloat32Array()
	var angle := 0.0
	for i in SEGMENTS:
		angles.append(angle)
		var u := (i + 0.5) / SEGMENTS
		if u > shape.bend_start:
			angle += (
				deg_to_rad(shape.bend_degrees) / (SEGMENTS * (1.0 - shape.bend_start))
				* _progress_at(u, zones)
			)
	angles.append(angle)
	# Середина заготовки смотрит вдоль X, концы расходятся симметрично.
	# Если есть прямой хвостовик, вдоль X остаётся он.
	var middle := angles[SEGMENTS / 2] if shape.bend_start == 0.0 else 0.0

	var center := Vector3.ZERO
	var top: Array[PackedVector3Array] = []
	var bottom: Array[PackedVector3Array] = []
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		var a := middle - angles[i]
		if i > 0:
			var mid_angle := middle - (angles[i - 1] + angles[i]) * 0.5
			var stretch := _progress_at(u - 0.5 / SEGMENTS, zones)
			center += _tangent(shape, mid_angle) * (
				lerpf(shape.start_size.x, shape.end_size.x, stretch) / SEGMENTS
			)
		var rows := _cross_section(shape, _progress_at(u, zones), u, a, center)
		top.append(rows[0])
		bottom.append(rows[1])

	var offset := _resting_offset(top, bottom)
	zone_points.clear()
	for zone in zones.size():
		var x := (zone + 0.5) / zones.size() * SEGMENTS
		var i := mini(int(x), SEGMENTS - 1)
		var mid := CROSS_SEGMENTS / 2
		zone_points.append(top[i][mid].lerp(top[i + 1][mid], x - i) + offset)
	hole_points.clear()
	for i in shape.nail_holes:
		# Поровну на обе ветви, у зацепа отверстий нет.
		var side := i * 2 / shape.nail_holes
		var step := float(i % (shape.nail_holes / 2)) / maxf(shape.nail_holes / 2 - 1, 1.0)
		var x := (lerpf(0.13, 0.37, step) if side == 0 else lerpf(0.63, 0.87, step)) * SEGMENTS
		var k := int(x)
		var mid := CROSS_SEGMENTS / 2
		hole_points.append(top[k][mid].lerp(top[k + 1][mid], x - k) + offset)
	return _triangulate(top, bottom, offset, shape, zones)


## Плавный переход прогресса между центрами соседних зон.
func _progress_at(u: float, zones: PackedFloat32Array) -> float:
	var x := clampf(u * zones.size() - 0.5, 0.0, zones.size() - 1.0)
	var i := int(x)
	return lerpf(zones[i], zones[mini(i + 1, zones.size() - 1)], smoothstep(0.0, 1.0, x - i))


func _tangent(shape: ForgeShape, a: float) -> Vector3:
	return Vector3(cos(a), sin(a), 0.0) if shape.bend_down else Vector3(cos(a), 0.0, sin(a))


func _cross_section(
	shape: ForgeShape, p: float, u: float, a: float, center: Vector3
) -> Array[PackedVector3Array]:
	var normal := Vector3(-sin(a), cos(a), 0.0) if shape.bend_down else Vector3.UP
	var side := Vector3.BACK if shape.bend_down else Vector3(-sin(a), 0.0, cos(a))
	var width := lerpf(shape.start_size.z, shape.end_size.z * shape.get_width_factor(u), p)
	var thickness := lerpf(shape.start_size.y, shape.end_size.y, p)
	# Кривизна одна по всей длине: у концов лист уже, и дуга там короче.
	var arc := deg_to_rad(shape.cross_bend_degrees) * p * lerpf(1.0, shape.get_width_factor(u), p)
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	for j in CROSS_SEGMENTS + 1:
		var v := float(j) / CROSS_SEGMENTS - 0.5
		var point := center
		var up := normal
		if arc > 0.001:
			var radius := width / arc
			point += side * radius * sin(arc * v) - normal * radius * (1.0 - cos(arc * v))
			up = normal * cos(arc * v) + side * sin(arc * v)
		else:
			point += side * width * v
		var half := up * thickness * 0.5 * (1.0 - shape.edge_bevel * p * absf(v) * 2.0)
		if absf(v) < 0.12 and shape.fuller > 0.0:
			var ends := shape.fuller_range
			var fade := smoothstep(ends.x, ends.x + 0.05, u) * (1.0 - smoothstep(ends.y - 0.08, ends.y, u))
			half *= 1.0 - shape.fuller * p * fade * (1.0 - absf(v) / 0.125)
		top.append(point + half)
		bottom.append(point - half)
	return [top, bottom]


## Центрирует меш по горизонтали и кладёт нижней точкой на y = 0.
func _resting_offset(top: Array[PackedVector3Array], bottom: Array[PackedVector3Array]) -> Vector3:
	var box := AABB(top[0][0], Vector3.ZERO)
	for i in top.size():
		for j in top[i].size():
			box = box.expand(top[i][j]).expand(bottom[i][j])
	var middle := box.get_center()
	return Vector3(-middle.x, -box.position.y, -middle.z)


func _triangulate(
	top: Array[PackedVector3Array], bottom: Array[PackedVector3Array], offset: Vector3,
	shape: ForgeShape, zones: PackedFloat32Array
) -> ArrayMesh:
	var verts := PackedVector3Array()
	var last := CROSS_SEGMENTS
	# Красный канал — заточенная кромка: шейдер делает её светлее.
	var keen: Array[PackedFloat32Array] = []
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		var row := PackedFloat32Array()
		for j in CROSS_SEGMENTS + 1:
			var edge := absf(float(j) / CROSS_SEGMENTS - 0.5) * 2.0
			var is_blade := shape.get_width_factor(u) > 0.4 or u > 0.9
			row.append(_progress_at(u, zones) * smoothstep(0.6, 1.0, edge) if is_blade and shape.edge_bevel > 0.0 else 0.0)
		keen.append(row)
	_edges.clear()
	for i in SEGMENTS:
		for j in CROSS_SEGMENTS:
			var a := keen[i][j]
			var b := keen[i + 1][j]
			var c := keen[i + 1][j + 1]
			var d := keen[i][j + 1]
			_quad(verts, top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1], a, b, c, d)
			_quad(verts, bottom[i][j + 1], bottom[i + 1][j + 1], bottom[i + 1][j], bottom[i][j], d, c, b, a)
		_quad(verts, bottom[i][0], bottom[i + 1][0], top[i + 1][0], top[i][0])
		_quad(verts, top[i][last], top[i + 1][last], bottom[i + 1][last], bottom[i][last])
	for j in CROSS_SEGMENTS:
		_quad(verts, bottom[0][j], top[0][j], top[0][j + 1], bottom[0][j + 1])
		var e := SEGMENTS
		_quad(verts, top[e][j], bottom[e][j], bottom[e][j + 1], top[e][j + 1])

	# Нормаль на грань, а не на вершину: гранёный low-poly вид.
	var normals := PackedVector3Array()
	for i in range(0, verts.size(), 3):
		var normal := (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).normalized()
		for k in 3:
			normals.append(normal)
			verts[i + k] += offset
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = _edges
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _quad(
	verts: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	ea := 0.0, eb := 0.0, ec := 0.0, ed := 0.0
) -> void:
	verts.append_array([a, b, c, a, c, d])
	for edge: float in [ea, eb, ec, ea, ec, ed]:
		_edges.append(Color(edge, 0.0, 0.0))
