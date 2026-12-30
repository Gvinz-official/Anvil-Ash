@tool
class_name LandscapeData
extends Resource
## Запечённые окрестности: меши кусками и сетка высот. Делает landscape/baker.gd.

@export var meshes: Array[ArrayMesh] = []
@export var heights := PackedFloat32Array()
## Узлов по стороне сетки, шаг между ними и половина стороны в метрах.
@export var side := 0
@export var step := 2.0
@export var reach := 512.0


func get_height(at: Vector2) -> float:
	var place := ((at + Vector2.ONE * reach) / step).clamp(Vector2.ZERO, Vector2.ONE * (side - 1.001))
	var cell := Vector2i(place)
	var part := place - Vector2(cell)
	var first := cell.y * side + cell.x
	var near := lerpf(heights[first], heights[first + 1], part.x)
	var far := lerpf(heights[first + side], heights[first + side + 1], part.x)
	return lerpf(near, far, part.y)
