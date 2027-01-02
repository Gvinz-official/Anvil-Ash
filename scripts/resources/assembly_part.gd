class_name AssemblyPart
extends Resource
## Деталь, которую ставят на изделие на верстаке. Порядок задаёт рецепт.

enum Shape { BOX, ROD, RING, RIVET, HAFT, HOOP, KEY, GEM }

const METAL_TONE := preload("res://assets/textures/steel.png")
const METAL_BUMP := preload("res://assets/textures/iron_n.png")
const WOOD_TONE := preload("res://assets/textures/wood.png")
const WOOD_BUMP := preload("res://assets/textures/wood_n.png")
const LEATHER_TONE := preload("res://assets/textures/leather.png")
const LEATHER_BUMP := preload("res://assets/textures/leather_n.png")
## Грани, сходящиеся под меньшим углом, освещаются как одна гладкая поверхность.
const SMOOTH_COS := 0.72
## Тела, вытянутые вдоль линии: нормаль считается от ближайшего отрезка.
const SWEPT: Array[Shape] = [Shape.ROD, Shape.HAFT, Shape.HOOP, Shape.KEY]

@export var id: StringName
@export var display_name: String
@export var shape := Shape.BOX
## BOX — габариты; ROD — длина вдоль X и диаметр (y); RING — диаметр (x) и высота (y);
## RIVET и GEM — диаметр (x); HAFT — гладкое древко: длина вдоль X и диаметр (y);
## HOOP — дужка: ширина (x), высота (y), толщина (z); KEY — длина (x).
@export var size: Vector3 = Vector3(0.05, 0.05, 0.05)
@export var color: Color = Color.GRAY
@export var metallic: float = 0.0
## Свечение; чёрный — не светится.
@export var emission: Color = Color.BLACK
## Верное место в координатах заготовки.
@export var target: Vector3
## Поворот детали, градусы.
@export var turn: Vector3
## Что из эскиза меняет цвет детали: Design.FITTINGS, GRIP, GEM или пусто.
@export var slot: StringName


## Габариты детали на изделии, м.
func get_extents() -> Vector3:
	var extents := _get_own_extents()
	if turn == Vector3.ZERO:
		return extents
	var box := Transform3D(Basis.from_euler(turn * PI / 180.0), Vector3.ZERO) * AABB(-extents * 0.5, extents)
	return box.size


## Длинная деталь вдоль своей оси X: рукоять, древко, топорище.
func is_shaft() -> bool:
	return shape in [Shape.ROD, Shape.HAFT]


## Место стыка с изделием в его координатах: у древка это ближний к изделию конец.
func get_joint() -> Vector3:
	if not is_shaft():
		return target
	var axis := Basis.from_euler(turn * PI / 180.0).x
	return target + axis * clampf(-target.dot(axis), -size.x * 0.5, size.x * 0.5)


func _get_own_extents() -> Vector3:
	match shape:
		Shape.ROD, Shape.HAFT:
			return Vector3(size.x, size.y, size.y)
		Shape.RING:
			return Vector3(size.x, size.y, size.x)
		Shape.RIVET, Shape.GEM:
			return Vector3.ONE * size.x
		Shape.KEY:
			return Vector3(size.x, size.x * 0.1, size.x * 0.4)
	return size


## style — выбор из эскиза: ключ -> номер варианта.
func create_instance(style: Dictionary = {}) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	match shape:
		Shape.BOX:
			instance.mesh = _build_bar()
		Shape.ROD:
			instance.mesh = _build_grip()
		Shape.RING:
			instance.mesh = _build_band()
		Shape.RIVET:
			instance.mesh = _build_rivet()
		Shape.HAFT:
			instance.mesh = _build_haft()
		Shape.HOOP:
			instance.mesh = _build_hoop()
		Shape.KEY:
			instance.mesh = _build_key()
		Shape.GEM:
			instance.mesh = _build_gem()
	var paint := Design.get_color(slot, style[slot]) if style.has(slot) else color
	instance.rotation = turn * PI / 180.0
	if shape == Shape.GEM:
		instance.material_override = _get_gem_material(paint)
		return instance
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	var is_metal := metallic > 0.0
	material.metallic = 0.8 if is_metal else 0.0
	material.roughness = 0.36 if is_metal else 0.72
	# Металл отражает своим цветом, поэтому он светлее исходного.
	material.albedo_color = paint.lightened(0.25) if is_metal else paint
	material.albedo_texture = METAL_TONE if is_metal else (WOOD_TONE if shape == Shape.HAFT else LEATHER_TONE)
	material.normal_enabled = true
	material.normal_texture = METAL_BUMP if is_metal else (WOOD_BUMP if shape == Shape.HAFT else LEATHER_BUMP)
	material.normal_scale = 0.35 if is_metal else 0.9
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * (9.0 if is_metal else 16.0)
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	return instance


func _get_gem_material(paint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = paint
	material.metallic = 0.45
	material.metallic_specular = 0.9
	material.roughness = 0.12
	material.clearcoat_enabled = true
	material.clearcoat = 1.0
	material.clearcoat_roughness = 0.02
	# Камень чуть светится изнутри: настоящее преломление на таком размере не разглядеть.
	material.emission_enabled = true
	material.emission = paint
	material.emission_energy_multiplier = 0.06
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Огранённый камень в оправе из зёрен: площадка, корона, рундист, низ.
func _build_gem() -> ArrayMesh:
	var radius := size.x * 0.5
	var rings: Array[PackedVector3Array] = []
	for station: Vector3 in [Vector3(0.34, 0.55, 0.0), Vector3(0.16, 0.9, 0.5), Vector3(0.0, 1.0, 0.0), Vector3(-0.3, 0.5, 0.5)]:
		var ring := PackedVector3Array()
		for i in 10:
			var a := TAU * (i + station.z) / 10.0
			ring.append(Vector3(sin(a) * station.y, station.x * 2.0, cos(a) * station.y) * radius)
		rings.append(ring)
	return _build_rings(rings, PackedFloat32Array([1.5, 1.1, 0.8, 0.5]), true, 2.0)


## Древко или топорище: гладкое, чуть полнее к концам.
func _build_haft() -> ArrayMesh:
	var radius := size.y * 0.5
	var rings: Array[PackedVector3Array] = []
	for i in 25:
		var x := i / 24.0
		var swell := 0.84 + 0.16 * pow(absf(x * 2.0 - 1.0), 3.0)
		if i == 0 or i == 24:
			swell *= 0.8
		var ring := PackedVector3Array()
		for k in 20:
			var a := TAU * k / 20.0
			ring.append(Vector3((x - 0.5) * size.x, cos(a) * radius * swell, sin(a) * radius * swell * 0.86))
		rings.append(ring)
	return _build_rings(rings, PackedFloat32Array(), true)


## Дужка замка: стойки и полукруг, лежит в плоскости XZ, открытой стороной к +Z.
func _build_hoop() -> ArrayMesh:
	var radius := size.x * 0.5 - size.z * 0.5
	var leg := maxf(size.y - radius, 0.001)
	var path: Array[Vector3] = [Vector3(-radius, 0, leg)]
	for i in 21:
		var a := PI * i / 20.0
		path.append(Vector3(-cos(a) * radius, 0, -sin(a) * radius))
	path.append(Vector3(radius, 0, leg))
	return _build_rings(_sweep(path, size.z * 0.5), PackedFloat32Array(), true)


## Ключ: кольцо, стержень и бородка.
func _build_key() -> ArrayMesh:
	var k := size.x
	var bow: Array[Vector3] = []
	for i in 25:
		var a := TAU * i / 24.0
		bow.append(Vector3(-0.36 * k + cos(a) * 0.12 * k, 0, sin(a) * 0.12 * k))
	var tool := SurfaceTool.new()
	tool.append_from(_build_rings(_sweep(bow, 0.028 * k), PackedFloat32Array(), false), 0, Transform3D.IDENTITY)
	var stem: Array[Vector3] = [Vector3(-0.24 * k, 0, 0), Vector3(0.1 * k, 0, 0), Vector3(0.5 * k, 0, 0)]
	tool.append_from(_build_rings(_sweep(stem, 0.032 * k), PackedFloat32Array(), true), 0, Transform3D.IDENTITY)
	for x: float in [0.33, 0.44]:
		var tooth: Array[Vector3] = [Vector3(x * k, 0, 0), Vector3(x * k, 0, 0.1 * k), Vector3(x * k, 0, 0.17 * k)]
		tool.append_from(_build_rings(_sweep(tooth, 0.03 * k), PackedFloat32Array(), true), 0, Transform3D.IDENTITY)
	return tool.commit()


## Круглое сечение вдоль ломаной в плоскости XZ.
func _sweep(path: Array[Vector3], radius: float) -> Array[PackedVector3Array]:
	var rings: Array[PackedVector3Array] = []
	for i in path.size():
		var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP)
		var ring := PackedVector3Array()
		for k in 12:
			var a := TAU * k / 12.0
			ring.append(path[i] + (side * cos(a) + Vector3.UP * sin(a)) * radius)
		rings.append(ring)
	return rings


## Гарда или больстер: гранёный брусок с утолщённой серединой и концами.
func _build_bar() -> ArrayMesh:
	var axis := size.max_axis_index()
	var across := size
	across[axis] = 0.0
	# Доля длины и доля толщины сечения; короткие бруски просто со снятыми фасками.
	var stations: Array[Vector2] = [
		Vector2(-1.0, 0.7), Vector2(-0.92, 1.0), Vector2(0.92, 1.0), Vector2(1.0, 0.7)
	]
	if size[axis] > 0.1:
		stations = [
			Vector2(-1.0, 0.62), Vector2(-0.94, 0.95), Vector2(-0.82, 0.9), Vector2(-0.7, 0.62),
			Vector2(-0.24, 0.7), Vector2(-0.18, 1.0), Vector2(0.18, 1.0), Vector2(0.24, 0.7),
			Vector2(0.7, 0.62), Vector2(0.82, 0.9), Vector2(0.94, 0.95), Vector2(1.0, 0.62)
		]
	stations = _refine(stations, 5)
	var rings: Array[PackedVector3Array] = []
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	for station in stations:
		var ring := PackedVector3Array()
		for corner: Vector2 in [
			Vector2(1, 0.55), Vector2(0.55, 1), Vector2(-0.55, 1), Vector2(-1, 0.55),
			Vector2(-1, -0.55), Vector2(-0.55, -1), Vector2(0.55, -1), Vector2(1, -0.55)
		]:
			var point := Vector3.ZERO
			point[axis] = size[axis] * 0.5 * station.x
			point[u] = across[u] * 0.5 * corner.x * station.y
			point[v] = across[v] * 0.5 * corner.y * station.y
			ring.append(point)
		rings.append(ring)
	return _build_rings(rings, PackedFloat32Array(), true)


## Рукоять вдоль X: кожаная обмотка витками между двумя кольцами.
func _build_grip() -> ArrayMesh:
	var radius := size.y * 0.5
	var half := size.x * 0.5
	var profile: Array[Vector2] = [
		Vector2(-half, 0.86), Vector2(-half * 0.98, 1.0), Vector2(-half * 0.9, 1.0),
		Vector2(-half * 0.88, 0.84)
	]
	var tones := PackedFloat32Array([1.5, 1.7, 1.5, 0.7])
	var turns := maxi(4, roundi(size.x / 0.013))
	for i in turns:
		var x := lerpf(-half * 0.88, half * 0.88, (i + 0.5) / turns)
		# Середина чуть полнее: удобнее в ладони.
		var swell := 0.86 + 0.08 * cos(x / half * PI * 0.5)
		profile.append(Vector2(x, swell + 0.05))
		tones.append(1.15)
		if i < turns - 1:
			profile.append(Vector2(x + half * 0.88 / turns, swell - 0.05))
			tones.append(0.65)
	profile.append_array([
		Vector2(half * 0.88, 0.84), Vector2(half * 0.9, 1.0), Vector2(half * 0.98, 1.0),
		Vector2(half, 0.86)
	])
	tones.append_array(PackedFloat32Array([0.7, 1.5, 1.7, 1.5]))
	var rings: Array[PackedVector3Array] = []
	for station in profile:
		var ring := PackedVector3Array()
		for i in 32:
			var a := TAU * i / 32.0
			ring.append(Vector3(station.x, cos(a) * radius * station.y, sin(a) * radius * station.y))
		rings.append(ring)
	return _build_rings(rings, tones, true)


## Обод: полоса с отогнутыми краями и валиком посередине.
func _build_band() -> ArrayMesh:
	var radius := size.x * 0.5
	var profile: Array[Vector2] = [
		Vector2(-0.5, 1.0), Vector2(-0.38, 1.0), Vector2(-0.3, 0.98), Vector2(-0.1, 0.98),
		Vector2(0.0, 0.995), Vector2(0.1, 0.98), Vector2(0.3, 0.98), Vector2(0.38, 1.0),
		Vector2(0.5, 1.0)
	]
	return _build_rings(
		_lathe(profile, radius, 72), PackedFloat32Array([1.2, 1.2, 0.8, 1, 1.25, 1, 0.8, 1.2, 1.2]), false
	)


## Заклёпка, навершие или умбон: шар с пояском.
func _build_rivet() -> ArrayMesh:
	var radius := size.x * 0.5
	var profile: Array[Vector2] = []
	var tones := PackedFloat32Array()
	for i in 29:
		var a := lerpf(-1.35, 1.35, i / 28.0)
		var is_belt := absf(a) < 0.17
		profile.append(Vector2(sin(a) * 0.5, 1.0 if is_belt else cos(a) * 0.94))
		tones.append(1.25 if is_belt else (0.75 if absf(a) < 0.3 else 1.0))
	return _build_rings(_lathe(profile, radius, 40), tones, true)


## Плавные переходы между сечениями: каждый отрезок делится на части.
func _refine(stations: Array[Vector2], parts: int) -> Array[Vector2]:
	var result: Array[Vector2] = [stations[0]]
	for i in stations.size() - 1:
		for k in range(1, parts + 1):
			var t := float(k) / parts
			result.append(Vector2(
				lerpf(stations[i].x, stations[i + 1].x, t),
				lerpf(stations[i].y, stations[i + 1].y, smoothstep(0.0, 1.0, t))
			))
	return result


## Тело вращения вокруг Y: профиль — доля высоты и доля радиуса.
func _lathe(profile: Array[Vector2], radius: float, sides: int) -> Array[PackedVector3Array]:
	var height := size.y if shape == Shape.RING else size.x
	var rings: Array[PackedVector3Array] = []
	for station in profile:
		var ring := PackedVector3Array()
		for i in sides:
			var a := TAU * i / sides
			var r := radius * station.y
			ring.append(Vector3(sin(a) * r, station.x * height, cos(a) * r))
		rings.append(ring)
	return rings


## Обтягивает сечения гранями, пологие стыки сглаживает; tones — яркость каждого сечения.
func _build_rings(
	rings: Array[PackedVector3Array], tones: PackedFloat32Array, capped: bool, smooth_cos := SMOOTH_COS
) -> ArrayMesh:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var add := func(points: Array[Vector3], shades: Array[float]) -> void:
		for i in 3:
			verts.append(points[i])
			colors.append(Color(shades[i], shades[i], shades[i]))
	var sides := rings[0].size()
	var tone := func(i: int) -> float: return tones[i] if tones.size() > i else 1.0
	for i in rings.size() - 1:
		var a: float = tone.call(i)
		var b: float = tone.call(i + 1)
		for j in sides:
			var k := (j + 1) % sides
			add.call([rings[i][j], rings[i + 1][j], rings[i + 1][k]] as Array[Vector3], [a, b, b] as Array[float])
			add.call([rings[i][j], rings[i + 1][k], rings[i][k]] as Array[Vector3], [a, b, a] as Array[float])
	if capped:
		for i: int in [0, rings.size() - 1]:
			var a: float = tone.call(i)
			for j in range(1, sides - 1):
				var tri: Array[Vector3] = [rings[i][0], rings[i][j], rings[i][j + 1]]
				add.call(tri, [a, a, a] as Array[float])
	# Нормали смотрят наружу от оси детали, обход вершин — по ним.
	var centers := PackedVector3Array()
	var middle := Vector3.ZERO
	for ring in rings:
		var center := Vector3.ZERO
		for point in ring:
			center += point / sides
		centers.append(center)
		middle += center / rings.size()
	var normals := PackedVector3Array()
	var wall_verts := (rings.size() - 1) * sides * 6
	for i in range(0, verts.size(), 3):
		var normal := (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).normalized()
		var axis_point := middle
		if shape == Shape.RING:
			axis_point.y = verts[i].y
		elif i < wall_verts and shape in SWEPT:
			var segment := i / (sides * 6)
			axis_point = (centers[segment] + centers[segment + 1]) * 0.5
		elif i >= wall_verts and shape in SWEPT:
			var is_first := i < wall_verts + (sides - 2) * 3
			axis_point = centers[1] if is_first else centers[-2]
		if normal.dot((verts[i] + verts[i + 1] + verts[i + 2]) / 3.0 - axis_point) < 0.0:
			normal = -normal
			var swap := verts[i + 1]
			verts[i + 1] = verts[i + 2]
			verts[i + 2] = swap
			var swap_color := colors[i + 1]
			colors[i + 1] = colors[i + 2]
			colors[i + 2] = swap_color
		for k in 3:
			normals.append(normal)
	normals = _smooth(verts, normals, smooth_cos)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _smooth(verts: PackedVector3Array, flat: PackedVector3Array, smooth_cos: float) -> PackedVector3Array:
	var shared := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 100000.0).round())
		if not shared.has(key):
			shared[key] = PackedInt32Array()
		shared[key].append(i)
	var result := PackedVector3Array()
	for i in verts.size():
		var total := Vector3.ZERO
		for other: int in shared[Vector3i((verts[i] * 100000.0).round())]:
			if flat[i].dot(flat[other]) > smooth_cos:
				total += flat[other]
		result.append(total.normalized())
	return result
