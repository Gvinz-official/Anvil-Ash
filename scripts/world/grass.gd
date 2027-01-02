class_name Grass
extends MultiMeshInstance3D
## Густая трава на прямоугольном участке; ветер качает её в шейдере.

const BLADES := 6
## Ширина участка в метрах.
const CELL := 7.0
## Дальше этого травинка — один треугольник вместо трёх.
const NEAR := 15.0
## Дальше трава неотличима от луга.
const FAR := 70.0

## Участок в плоскости XZ.
@export var area := Rect2(-10, -10, 20, 20)
## Прямоугольник без травы: дом или дорога.
@export var building := Rect2()
## Круглые проплешины: x, z, радиус.
@export var clearings: PackedVector3Array = []
@export var count := 22000

var _patches: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var spots: Array[Transform3D] = []
	for i in count:
		var spot := Vector2(
			rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y)
		)
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		var size := Vector3.ONE * rng.randf_range(0.7, 1.2)
		size.y *= rng.randf_range(0.7, 1.5)
		if _is_free(spot):
			spots.append(Transform3D(turn.scaled(size), Vector3(spot.x, 0.0, spot.y)))
	var turf_seed := rng.randi()
	for is_near: bool in [true, false]:
		rng.seed = turf_seed
		for patch in Patchwork.lay(self, _build_tuft(rng, is_near), spots, CELL):
			if is_near:
				patch.visibility_range_end = NEAR
			else:
				patch.visibility_range_begin = NEAR
				patch.visibility_range_end = FAR
			_patches.append(patch)
	_add_flowers(rng, spots)
	Graphics.changed.connect(_apply_quality)
	_apply_quality()


## Пучки стоят в случайном порядке, поэтому хвост списка можно просто не рисовать.
func _apply_quality() -> void:
	Patchwork.thin(_patches, Graphics.grass_density())


## Полевые цветы растут куртинами среди травы; цвет выбирает шейдер по месту.
func _add_flowers(rng: RandomNumberGenerator, turf: Array[Transform3D]) -> void:
	var patches := FastNoiseLite.new()
	patches.frequency = 0.16
	var spots: Array[Transform3D] = []
	for i in turf.size() / 5:
		var spot := turf[rng.randi_range(0, turf.size() - 1)]
		if patches.get_noise_2d(spot.origin.x, spot.origin.z) > rng.randf_range(0.1, 0.5):
			spot.origin += Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.1, 0.1))
			spots.append(spot)
	for patch in Patchwork.lay(self, _build_flower(rng), spots, CELL):
		patch.visibility_range_end = FAR
		_patches.append(patch)


func _is_free(spot: Vector2) -> bool:
	if building.has_point(spot):
		return false
	for clearing in clearings:
		if spot.distance_squared_to(Vector2(clearing.x, clearing.y)) < clearing.z * clearing.z:
			return false
	return true


## UV.y — высота на травинке: 0 у земли, 1 на кончике.
func _build_tuft(rng: RandomNumberGenerator, is_near: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in BLADES:
		var turn := Basis(Vector3.UP, (i + rng.randf()) / BLADES * TAU)
		var height := rng.randf_range(0.07, 0.15)
		var lean := height * rng.randf_range(0.15, 0.7)
		var root := turn * Vector3(0.0, 0.0, rng.randf_range(0.01, 0.07))
		var rows: Array[Vector3] = [
			Vector3(0.006, 0.0, 0.0),
			Vector3(0.0045, height * 0.6, lean * 0.4),
			Vector3(0.0, height, lean),
		]
		var corners: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(2, 1)]
		if is_near:
			corners = [
				Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 1),
				Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1),
				Vector2i(1, -1), Vector2i(1, 1), Vector2i(2, 1),
			]
		else:
			rows[0].x = 0.0085
		for corner in corners:
			var row := rows[corner.x]
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(0.0, row.y / height))
			tool.add_vertex(root + turn * Vector3(row.x * corner.y, row.y, row.z))
	return tool.commit()


## Три цветка на одном пучке. Красный канал вершин: 1 — стебель, 0 — лепесток.
func _build_flower(rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var root := Vector3(rng.randf_range(-0.07, 0.07), 0.0, rng.randf_range(-0.07, 0.07))
		var height := rng.randf_range(0.13, 0.22)
		var top := root + Vector3(rng.randf_range(-0.03, 0.03), height, rng.randf_range(-0.03, 0.03))
		for side: Vector3 in [Vector3(0.0025, 0, 0), Vector3(0, 0, 0.0025)]:
			_add_triangle(tool, [root - side, root + side, top], [0.0, 0.0, 0.9], 1.0)
		var tilt := Basis(Vector3(rng.randf(), 0, rng.randf()).normalized(), rng.randf_range(0.1, 0.6))
		for petal in 6:
			var turn := tilt * Basis(Vector3.UP, petal / 6.0 * TAU)
			var tip := turn * Vector3(0.0, 0.006, 0.022)
			var wing := turn * Vector3(0.008, 0.004, 0.013)
			var other := turn * Vector3(-0.008, 0.004, 0.013)
			_add_triangle(tool, [top, top + wing, top + tip], [0.92, 0.96, 1.0], 0.0)
			_add_triangle(tool, [top, top + tip, top + other], [0.92, 1.0, 0.96], 0.0)
	return tool.commit()


func _add_triangle(tool: SurfaceTool, points: Array, heights: Array, stem: float) -> void:
	for k in 3:
		tool.set_normal(Vector3.UP)
		tool.set_uv(Vector2(0.0, heights[k]))
		tool.set_color(Color(stem, 0.0, 0.0))
		tool.add_vertex(points[k])
