class_name ForgeMeshBuilder
extends RefCounted
## Строит меш заготовки по ForgeShape, прогрессу каждой зоны и изъянам работы.
##
## UV — место на развёрнутой вещи (вдоль длины, поперёк ширины): по ним шейдер
## кладёт узор и клеймо. COLOR: r — заточенная кромка, g — широкая сторона,
## b — несваренный шов.

const SEGMENTS := 48
const CROSS_SEGMENTS := 12
## Самая кривая работа: наклон линии, рад; разброс ширины и толщины; глубина вмятин, доля ширины.
const WOBBLE_ANGLE := 0.42
const WIDTH_LUMPS := 0.24
const THICKNESS_LUMPS := 0.35
const DENT_DEPTH := 0.05
const NOTCH_DEPTH := 0.32

## Центры зон на верхней поверхности, в координатах меша.
var zone_points: PackedVector3Array = []
## Места отверстий под гвозди на верхней поверхности.
var hole_points: PackedVector3Array = []
## Осевая линия верхней поверхности от начала к концу.
var line: PackedVector3Array = []
## Изъяны, 0..1: 0 — безупречная работа, 1 — совсем кривая.
var flaw := 0.0
## У каждой вещи своя кривизна.
var flaw_seed := 0.0
## Приёмы по зонам: у несваренной зоны виден шов.
var techniques: Array[CraftRecipe.Technique] = []

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _centers := PackedVector3Array()


func build(shape: ForgeShape, zones: PackedFloat32Array) -> ArrayMesh:
	var top: Array[PackedVector3Array] = []
	var bottom: Array[PackedVector3Array] = []
	_lay_out(shape, zones, 0.0, top, bottom)
	var offset := _resting_offset(top, bottom)
	if flaw > 0.0:
		# Кривая вещь лежит так, чтобы хвостовик остался на месте: к нему подгоняют детали.
		var anchor := 0 if shape.tang > 0.0 or shape.bend_start > 0.0 else SEGMENTS / 2
		var straight := _centers[anchor]
		top.clear()
		bottom.clear()
		_lay_out(shape, zones, flaw, top, bottom)
		var shift := straight - _centers[anchor]
		offset = Vector3(offset.x + shift.x, _resting_offset(top, bottom).y, offset.z + shift.z)

	zone_points.clear()
	for zone in zones.size():
		zone_points.append(_surface_point(top, (zone + 0.5) / zones.size()) + offset)
	line.clear()
	for rows in top:
		line.append(rows[CROSS_SEGMENTS / 2] + offset)
	hole_points.clear()
	for i in shape.nail_holes:
		# Поровну на обе ветви, у зацепа отверстий нет.
		var side := i * 2 / shape.nail_holes
		var step := float(i % (shape.nail_holes / 2)) / maxf(shape.nail_holes / 2 - 1, 1.0)
		hole_points.append(_surface_point(top, lerpf(0.13, 0.37, step) if side == 0 else lerpf(0.63, 0.87, step)) + offset)
	return _triangulate(top, bottom, offset, shape, zones)


func _surface_point(top: Array[PackedVector3Array], u: float) -> Vector3:
	var x := u * SEGMENTS
	var i := mini(int(x), SEGMENTS - 1)
	var mid := CROSS_SEGMENTS / 2
	return top[i][mid].lerp(top[i + 1][mid], x - i)


## Раскладывает сечения вдоль осевой линии; crooked — сила изъянов.
func _lay_out(
	shape: ForgeShape, zones: PackedFloat32Array, crooked: float,
	top: Array[PackedVector3Array], bottom: Array[PackedVector3Array]
) -> void:
	var angles := PackedFloat32Array()
	var angle := 0.0
	for i in SEGMENTS + 1:
		angles.append(angle)
		var u := (i + 0.5) / SEGMENTS
		angle += deg_to_rad(shape.bend_degrees) * shape.get_bend_share(u, 1.0 / SEGMENTS) * _progress_at(u, zones)
	# Середина заготовки смотрит вдоль X, концы расходятся симметрично.
	# Если есть прямой хвостовик, вдоль X остаётся он.
	var middle := angles[SEGMENTS / 2] if shape.bend_start == 0.0 else 0.0
	if crooked > 0.0 and not shape.is_sheet():
		for i in SEGMENTS + 1:
			var u := float(i) / SEGMENTS
			angles[i] += WOBBLE_ANGLE * crooked * _wave(u, 0.0) * _flaw_mask(shape, u) * _progress_at(u, zones)

	var center := Vector3.ZERO
	_centers.clear()
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		if i > 0:
			var mid_angle := middle - (angles[i - 1] + angles[i]) * 0.5
			var stretch := _progress_at(u - 0.5 / SEGMENTS, zones)
			center += _tangent(shape, mid_angle) * (
				lerpf(shape.start_size.x, shape.end_size.x, stretch) / SEGMENTS
			)
		_centers.append(center)
		var rows := _cross_section(shape, zones, u, middle - angles[i], center, crooked)
		top.append(rows[0])
		bottom.append(rows[1])


## Плавный переход прогресса между центрами соседних зон.
func _progress_at(u: float, zones: PackedFloat32Array) -> float:
	var x := clampf(u * zones.size() - 0.5, 0.0, zones.size() - 1.0)
	var i := int(x)
	return lerpf(zones[i], zones[mini(i + 1, zones.size() - 1)], smoothstep(0.0, 1.0, x - i))


## Плавный шум вдоль длины, -1..1.
func _wave(u: float, channel: float) -> float:
	var shift := flaw_seed * 17.0 + channel * 5.3
	return (sin(u * 8.5 + shift) + 0.6 * sin(u * 17.0 + shift * 2.3) + 0.35 * sin(u * 37.0 + shift * 1.7)) / 1.95


func _flaw_mask(shape: ForgeShape, u: float) -> float:
	var straight := maxf(shape.tang, shape.bend_start * 0.9)
	return 1.0 if straight <= 0.0 else smoothstep(straight, straight + 0.12, u)


## Насколько разошёлся несваренный шов в этом месте.
func _seam_at(u: float, zones: PackedFloat32Array) -> float:
	for i in techniques.size():
		if techniques[i] == CraftRecipe.Technique.WELD and i < zones.size():
			var distance := absf(u - (i + 0.5) / zones.size())
			if distance < 0.02:
				return (1.0 - distance / 0.02) * (1.0 - zones[i])
	return 0.0


func _tangent(shape: ForgeShape, a: float) -> Vector3:
	return Vector3(cos(a), sin(a), 0.0) if shape.bend_down else Vector3(cos(a), 0.0, sin(a))


func _cross_section(
	shape: ForgeShape, zones: PackedFloat32Array, u: float, a: float, center: Vector3, crooked: float
) -> Array[PackedVector3Array]:
	var p := _progress_at(u, zones)
	var normal := Vector3(-sin(a), cos(a), 0.0) if shape.bend_down else Vector3.UP
	var side := Vector3.BACK if shape.bend_down else Vector3(-sin(a), 0.0, cos(a))
	var width := lerpf(shape.start_size.z, shape.end_size.z * shape.get_width_factor(u), p)
	var thickness := lerpf(shape.start_size.y, shape.end_size.y * shape.get_thickness_factor(u), p)
	if shape.edge_bevel > 0.0 and u > 0.5:
		# К острию клинок сходит и по толщине, иначе кончик выглядит обрубленным.
		thickness *= lerpf(1.0, clampf(shape.get_width_factor(u) / 0.4, 0.15, 1.0), p)
	if shape.flat_base:
		center += normal * thickness * 0.5
	var bad := crooked * p * _flaw_mask(shape, u)
	if not shape.is_sheet():
		width *= 1.0 + WIDTH_LUMPS * bad * _wave(u * 1.7, 1.0)
		thickness *= 1.0 + THICKNESS_LUMPS * bad * _wave(u * 2.1, 2.0)
	width *= 1.0 - 0.45 * _seam_at(u, zones)
	# Кривизна одна по всей длине: у концов лист уже, и дуга там короче.
	var arc := deg_to_rad(shape.cross_bend_degrees) * p * lerpf(1.0, shape.get_width_factor(u), p)
	# Зазубрины: совсем плохая кромка выщерблена.
	var notch := maxf(_wave(u * 4.0, 3.0) - 0.45, 0.0) * NOTCH_DEPTH * maxf(bad - 0.4, 0.0) / 0.6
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
			point += side * width * v * (1.0 - (notch if absf(v) > 0.4 and shape.edge_bevel > 0.0 else 0.0))
		if shape.is_sheet() and bad > 0.0:
			# К краям вмятины сходят на нет: там обод.
			var inner := sin(PI * u) * cos(PI * v)
			point += up * width * DENT_DEPTH * bad * inner * (_wave(u * 1.6 + v * 0.7, 4.0) + _wave(v * 2.2 - u * 0.5, 5.0))
		var half := up * thickness * 0.5 * (1.0 - shape.edge_bevel * p * shape.get_edge_share(v))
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
	_verts.clear()
	_normals.clear()
	_colors.clear()
	_uvs.clear()
	for rows: Array[PackedVector3Array] in [top, bottom]:
		for i in rows.size():
			for j in rows[i].size():
				rows[i][j] += offset
	# Красный канал — заточенная кромка: шейдер делает её светлее.
	var tints: Array[PackedColorArray] = []
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		var row := PackedColorArray()
		var is_blade := shape.edge_bevel > 0.0 and (shape.get_width_factor(u) > 0.4 or u > 0.9)
		var seam := _seam_at(u, zones)
		for j in CROSS_SEGMENTS + 1:
			var edge := shape.get_edge_share(float(j) / CROSS_SEGMENTS - 0.5)
			row.append(Color(_progress_at(u, zones) * smoothstep(0.6, 1.0, edge) if is_blade else 0.0, 1.0, seam))
		tints.append(row)
	_add_face(top, tints, false, shape.cross_bend_degrees > 0.0)
	_add_face(bottom, tints, true, shape.cross_bend_degrees > 0.0)
	var last := CROSS_SEGMENTS
	_add_side(bottom, top, 0)
	_add_side(top, bottom, last)
	for j in CROSS_SEGMENTS:
		_quad(bottom[0][j], top[0][j], top[0][j + 1], bottom[0][j + 1], 0.0)
		var e := SEGMENTS
		_quad(top[e][j], bottom[e][j], bottom[e][j + 1], top[e][j + 1], 1.0)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Широкая сторона. Вдоль длины поверхность гладкая, поперёк остаются грани спусков;
## у купола гладко и поперёк.
func _add_face(rows: Array[PackedVector3Array], tints: Array[PackedColorArray], is_bottom: bool, is_round: bool) -> void:
	var flat: Array[PackedVector3Array] = []
	for i in SEGMENTS:
		var line := PackedVector3Array()
		for j in CROSS_SEGMENTS:
			var along := rows[i + 1][j] - rows[i][j] + rows[i + 1][j + 1] - rows[i][j + 1]
			var across := rows[i][j + 1] - rows[i][j] + rows[i + 1][j + 1] - rows[i + 1][j]
			var normal := across.cross(along).normalized()
			line.append(-normal if is_bottom else normal)
		flat.append(line)
	var normal_at := func(i: int, j: int, cell: int) -> Vector3:
		var total := Vector3.ZERO
		for row: int in [maxi(i - 1, 0), mini(i, SEGMENTS - 1)]:
			if is_round:
				total += flat[row][maxi(j - 1, 0)] + flat[row][mini(j, CROSS_SEGMENTS - 1)]
			else:
				total += flat[row][cell]
		return total.normalized()
	for i in SEGMENTS:
		for j in CROSS_SEGMENTS:
			var corners: Array[Vector2i] = [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			if is_bottom:
				corners.reverse()
			for k: int in [0, 1, 2, 0, 2, 3]:
				var c := corners[k]
				_verts.append(rows[c.x][c.y])
				_normals.append(normal_at.call(c.x, c.y, j))
				_colors.append(tints[c.x][c.y])
				_uvs.append(Vector2(float(c.x) / SEGMENTS, float(c.y) / CROSS_SEGMENTS))


## Ребро вдоль длины, тоже гладкое: у кольца это его лицо.
func _add_side(from: Array[PackedVector3Array], to: Array[PackedVector3Array], j: int) -> void:
	var flat := PackedVector3Array()
	for i in SEGMENTS:
		flat.append((to[i + 1][j] - from[i][j]).cross(from[i + 1][j] - from[i][j]).normalized())
	for i in SEGMENTS:
		var before := (flat[maxi(i - 1, 0)] + flat[i]).normalized()
		var after := (flat[i] + flat[mini(i + 1, SEGMENTS - 1)]).normalized()
		_verts.append_array([from[i][j], from[i + 1][j], to[i + 1][j], from[i][j], to[i + 1][j], to[i][j]])
		_normals.append_array([before, after, after, before, after, before])
		for k: int in [0, 1, 1, 0, 1, 0]:
			_colors.append(Color(0.0, 0.0, 0.0))
			_uvs.append(Vector2(float(i + k) / SEGMENTS, 0.0))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_verts.append_array([a, b, c, a, c, d])
	for i in 6:
		_normals.append(normal)
		_colors.append(Color(0.0, 0.0, 0.0))
		_uvs.append(Vector2(u, 0.0))
