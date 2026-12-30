class_name AssemblyPart
extends Resource
## Деталь, которую ставят на изделие на верстаке. Порядок задаёт рецепт.

enum Shape { BOX, ROD, RING, RIVET }

const METAL_TONE := preload("res://assets/textures/steel.png")
const METAL_BUMP := preload("res://assets/textures/iron_n.png")
const LEATHER_TONE := preload("res://assets/textures/leather.png")
const LEATHER_BUMP := preload("res://assets/textures/leather_n.png")
## Грани, сходящиеся под меньшим углом, освещаются как одна гладкая поверхность.
const SMOOTH_COS := 0.72

@export var id: StringName
@export var display_name: String
@export var shape := Shape.BOX
## BOX — габариты; ROD — длина вдоль X и диаметр (y); RING — диаметр (x) и высота (y);
## RIVET — диаметр (x).
@export var size: Vector3 = Vector3(0.05, 0.05, 0.05)
@export var color: Color = Color.GRAY
@export var metallic: float = 0.0
## Свечение; чёрный — не светится.
@export var emission: Color = Color.BLACK
## Верное место в координатах заготовки.
@export var target: Vector3


## Габариты детали на изделии, м.
func get_extents() -> Vector3:
	match shape:
		Shape.ROD:
			return Vector3(size.x, size.y, size.y)
		Shape.RING:
			return Vector3(size.x, size.y, size.x)
		Shape.RIVET:
			return Vector3.ONE * size.x
	return size


func create_instance() -> MeshInstance3D:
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
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	var is_metal := metallic > 0.0
	material.metallic = 0.8 if is_metal else 0.0
	material.roughness = 0.36 if is_metal else 0.72
	# Металл отражает своим цветом, поэтому он светлее исходного.
	material.albedo_color = color.lightened(0.25) if is_metal else color
	material.albedo_texture = METAL_TONE if is_metal else LEATHER_TONE
	material.normal_enabled = true
	material.normal_texture = METAL_BUMP if is_metal else LEATHER_BUMP
	material.normal_scale = 0.35 if is_metal else 0.9
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * (9.0 if is_metal else 16.0)
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	return instance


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
	rings: Array[PackedVector3Array], tones: PackedFloat32Array, capped: bool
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
	var center := Vector3.ZERO
	for ring in rings:
		for point in ring:
			center += point / (rings.size() * sides)
	var normals := PackedVector3Array()
	for i in range(0, verts.size(), 3):
		var normal := (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).normalized()
		var axis_point := center
		if shape == Shape.ROD:
			axis_point.x = verts[i].x
		elif shape == Shape.RING:
			axis_point.y = verts[i].y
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
	normals = _smooth(verts, normals)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _smooth(verts: PackedVector3Array, flat: PackedVector3Array) -> PackedVector3Array:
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
			if flat[i].dot(flat[other]) > SMOOTH_COS:
				total += flat[other]
		result.append(total.normalized())
	return result
