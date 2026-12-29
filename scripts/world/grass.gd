class_name Grass
extends MultiMeshInstance3D
## Густая трава на прямоугольном участке; ветер качает её в шейдере.

const BLADES := 6

## Участок в плоскости XZ.
@export var area := Rect2(-10, -10, 20, 20)
## Прямоугольник без травы: дом или дорога.
@export var building := Rect2()
## Круглые проплешины: x, z, радиус.
@export var clearings: PackedVector3Array = []
@export var count := 22000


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
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _build_tuft(rng)
	multimesh.instance_count = spots.size()
	for i in spots.size():
		multimesh.set_instance_transform(i, spots[i])
	Graphics.changed.connect(_apply_quality)
	_apply_quality()


## Пучки стоят в случайном порядке, поэтому хвост списка можно просто не рисовать.
func _apply_quality() -> void:
	multimesh.visible_instance_count = int(multimesh.instance_count * Graphics.grass_density())


func _is_free(spot: Vector2) -> bool:
	if building.has_point(spot):
		return false
	for clearing in clearings:
		if spot.distance_squared_to(Vector2(clearing.x, clearing.y)) < clearing.z * clearing.z:
			return false
	return true


## UV.y — высота на травинке: 0 у земли, 1 на кончике.
func _build_tuft(rng: RandomNumberGenerator) -> ArrayMesh:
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
		for corner: Vector2i in [
			Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 1),
			Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1),
			Vector2i(1, -1), Vector2i(1, 1), Vector2i(2, 1),
		]:
			var row := rows[corner.x]
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(0.0, row.y / height))
			tool.add_vertex(root + turn * Vector3(row.x * corner.y, row.y, row.z))
	return tool.commit()
