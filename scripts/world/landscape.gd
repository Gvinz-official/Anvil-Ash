class_name Landscape
extends Node3D
## Холмы и горы вокруг деревни. Лепят их в landscape/TerrainEditor.tscn; игрок туда не ходит.

const MATERIAL := preload("res://assets/materials/landscape.tres")

@export var relief: LandscapeData


func _ready() -> void:
	for mesh in relief.meshes:
		var chunk := MeshInstance3D.new()
		chunk.mesh = mesh
		chunk.material_override = MATERIAL
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(chunk)


func get_ground(at: Vector2) -> float:
	return relief.get_height(at)


## Подъём на метр пути.
func get_steepness(at: Vector2) -> float:
	var here := get_ground(at)
	return maxf(absf(get_ground(at + Vector2(2, 0)) - here), absf(get_ground(at + Vector2(0, 2)) - here)) * 0.5
