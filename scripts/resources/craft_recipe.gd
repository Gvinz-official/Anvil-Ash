class_name CraftRecipe
extends Resource
## Рецепт изделия.

enum Category { DOMESTIC, WEAPON, ARMOR, LEGENDARY }

## Как вещь проверяют в учебном бою перед партией.
enum Trial { NONE, WEAPON, SHIELD, HELMET }

@export var id: StringName
@export var item_name: String
@export var category: Category = Category.DOMESTIC
@export var metal_type: MetalData
## Сколько слитков уходит на заготовку.
@export var ingots: int = 1

## Цена, от которой считаются награды и продажи.
@export var base_price: int = 25
## Сколько репутации нужно, чтобы изделие начали заказывать.
@export var required_reputation: int = 0

@export_group("Температура (0 = взять из металла)")
@export var optimal_temp_min: float = 0.0
@export var optimal_temp_max: float = 0.0
@export var max_temp: float = 0.0

@export_group("Ковка и сборка")
@export var hit_zones_count: int = 4
## Как заготовка деформируется от слитка к готовой форме.
@export var shape: ForgeShape
## Детали в порядке сборки; пусто — сборка не нужна.
@export var assembly_parts: Array[AssemblyPart] = []

## После закалки нужен отпуск — мягкий нагрев, снимающий хрупкость.
@export var needs_tempering: bool = false

@export_group("Боевая проверка")
@export var trial: Trial = Trial.NONE
## Дальность удара, м; урон полного замаха; время замаха, с.
@export var strike_reach: float = 2.5
@export var strike_damage: float = 40.0
@export var strike_charge: float = 0.55

@export_group("Особое")
## Легендарный предмет: один экземпляр, продать нельзя.
@export var is_unique_unsellable: bool = false


func get_optimal_temp_min() -> float:
	return optimal_temp_min if optimal_temp_min > 0.0 else metal_type.optimal_temp_min


func get_optimal_temp_max() -> float:
	return optimal_temp_max if optimal_temp_max > 0.0 else metal_type.optimal_temp_max


func get_max_temp() -> float:
	return max_temp if max_temp > 0.0 else metal_type.max_temp
