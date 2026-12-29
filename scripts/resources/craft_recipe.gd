class_name CraftRecipe
extends Resource
## Рецепт изделия.

enum Category { DOMESTIC, WEAPON, ARMOR, LEGENDARY }

@export var id: StringName
@export var item_name: String
@export var category: Category = Category.DOMESTIC
@export var metal_type: MetalData

@export_group("Температура (0 = взять из металла)")
@export var optimal_temp_min: float = 0.0
@export var optimal_temp_max: float = 0.0
@export var max_temp: float = 0.0

@export_group("Ковка и сборка")
@export var hit_zones_count: int = 4
## Меши по стадиям ковки: от заготовки к готовой форме.
@export var mesh_stages: Array[Mesh] = []
@export var assembly_parts: Array[StringName] = []

@export_group("Особое")
## Легендарный предмет: один экземпляр, продать нельзя.
@export var is_unique_unsellable: bool = false


func get_optimal_temp_min() -> float:
	return optimal_temp_min if optimal_temp_min > 0.0 else metal_type.optimal_temp_min


func get_optimal_temp_max() -> float:
	return optimal_temp_max if optimal_temp_max > 0.0 else metal_type.optimal_temp_max


func get_max_temp() -> float:
	return max_temp if max_temp > 0.0 else metal_type.max_temp
