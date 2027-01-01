class_name UpgradeData
extends Resource
## Улучшение кузницы, которое покупают за монеты.

@export var id: StringName
@export var title: String
@export var description: String
## Цена каждого следующего уровня.
@export var prices: PackedInt32Array = []


func get_max_level() -> int:
	return prices.size()
