class_name Patchwork
extends RefCounted
## Раскладывает тысячи копий одной модели по квадратам: видеокарта пропускает квадраты
## за спиной, а дальние упрощает.


## Участки становятся детьми parent. Порядок копий внутри участка сохраняется.
static func lay(
	parent: GeometryInstance3D, mesh: Mesh, spots: Array[Transform3D], cell: float
) -> Array[MultiMeshInstance3D]:
	var cells := {}
	for spot in spots:
		var key := Vector2i(floori(spot.origin.x / cell), floori(spot.origin.z / cell))
		if not cells.has(key):
			cells[key] = [] as Array[Transform3D]
		cells[key].append(spot)
	var patches: Array[MultiMeshInstance3D] = []
	for key: Vector2i in cells:
		var group: Array[Transform3D] = cells[key]
		var patch := MultiMeshInstance3D.new()
		patch.multimesh = MultiMesh.new()
		patch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		patch.multimesh.mesh = mesh
		patch.multimesh.instance_count = group.size()
		# Начало координат в середине участка: от него считается дальность.
		patch.position = Vector3((key.x + 0.5) * cell, group[0].origin.y, (key.y + 0.5) * cell)
		for i in group.size():
			patch.multimesh.set_instance_transform(i, group[i].translated(-patch.position))
		patch.material_override = parent.material_override
		patch.cast_shadow = parent.cast_shadow
		parent.add_child(patch)
		patches.append(patch)
	return patches


## Сколько копий рисовать. Копии внутри участка перемешаны, поэтому он редеет равномерно.
static func thin(patches: Array[MultiMeshInstance3D], share: float) -> void:
	for patch in patches:
		patch.multimesh.visible_instance_count = ceili(patch.multimesh.instance_count * share)
		patch.visible = share > 0.0
