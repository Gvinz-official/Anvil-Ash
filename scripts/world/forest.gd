class_name Forest
extends MultiMeshInstance3D
## Дальний лес на холмах: тысячи копий одного дерева рисуются одной командой.

## Модель с одним мешем.
@export var tree: PackedScene
## Холмы-эллипсоиды: x, z, радиус, высота вершины над землёй.
@export var hills: Array[Vector4] = []
@export var per_hill := 90
## Какая часть склона занята: 0 — вершина, 1 — подножие.
@export var band := Vector2(0.1, 0.97)
@export var seed_value := 7
## На столько центр холма ниже земли.
@export var sunk := 1.0
## Деревья стоят на рельефе Landscape, а не на эллипсоидах.
@export var on_landscape := false

## Вырубка (x, z): здесь остаётся только редкая молодая поросль, чтобы не заслонять замок.
@export var glade := Rect2()

const VILLAGE := Rect2(-31, -13, 62, 50)


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var groves := FastNoiseLite.new()
	groves.seed = 3
	groves.frequency = 0.07
	var spots: Array[Transform3D] = []
	var landscape := get_tree().get_first_node_in_group("landscape") as Landscape if on_landscape else null
	for hill in hills:
		var placed := 0
		for attempt in per_hill * 6:
			if placed >= per_hill:
				break
			var angle := rng.randf() * TAU
			var share := sqrt(lerpf(band.x * band.x, band.y * band.y, rng.randf()))
			var at := Vector2(hill.x, hill.y) + Vector2.from_angle(angle) * hill.z * share
			# Деревья стоят рощами, между ними поляны.
			if groves.get_noise_2dv(at) < rng.randf_range(-0.12, 0.3):
				continue
			var y := (hill.w + sunk) * sqrt(maxf(1.0 - share * share, 0.0)) - sunk
			if landscape:
				y = landscape.get_ground(at)
				# На скалах и в деревне деревья не растут.
				if VILLAGE.has_point(at) or landscape.get_steepness(at) > 0.75:
					continue
			if y < 0.1:
				continue
			placed += 1
			var size := rng.randf_range(0.65, 1.25)
			if glade.has_point(at):
				if rng.randf() > 0.3:
					continue
				size *= 0.33
			var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.85, 1.2), size))
			spots.append(Transform3D(turn, Vector3(at.x, y - 0.45, at.y)))
	# Перемешиваем: на слабом качестве лес редеет равномерно.
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept := spots[i]
		spots[i] = spots[j]
		spots[j] = kept
	var model := tree.instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = (model.find_children("*", "MeshInstance3D")[0] as MeshInstance3D).mesh
	model.free()
	multimesh.instance_count = spots.size()
	for i in spots.size():
		multimesh.set_instance_transform(i, spots[i])
	Graphics.changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	multimesh.visible_instance_count = int(multimesh.instance_count * [0.35, 0.7, 1.0, 1.0][Graphics.quality])
