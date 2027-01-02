class_name CraftRecipe
extends Resource
## Рецепт изделия.

enum Category { DOMESTIC, WEAPON, ARMOR, LEGENDARY, JEWELRY }

## Приём, которым куют зону. У каждого своя сила удара, сварка ещё требует сильного жара.
enum Technique { SHAPE, DRAW, BEND, PUNCH, WELD }

const TECHNIQUE_NAMES: Array[String] = ["формовка", "вытяжка", "гибка", "пробивка", "сварка"]
## Какая сила удара нужна приёму, в долях полного замаха.
const POWER_WINDOWS: Array[Vector2] = [
	Vector2(0.0, 1.0), Vector2(0.25, 0.6), Vector2(0.45, 0.82), Vector2(0.84, 1.0), Vector2(0.5, 1.0),
]
## С какой доли окна ковки металл сваривается.
const WELD_HEAT := 0.45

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
## Варианты формы для эскиза; первый совпадает с shape. Пусто — форма одна.
@export var forms: Array[ForgeShape] = []
## Приём для каждой зоны; пусто — везде формовка.
@export var techniques: Array[Technique] = []
## Масштаб работы: у тонких вещей меньше молот, шаг и допуски.
@export var work_scale: float = 1.0
## Без полировки вещь не готова; остальным она просто прибавляет качества.
@export var needs_polish := false
## Участок длины, на котором можно вырезать узор; ноль — нельзя.
@export var engrave_range: Vector2 = Vector2.ZERO
## Где клеймо (вдоль, поперёк) и какого размера, м.
@export var mark_at: Vector2 = Vector2(0.5, 0.5)
@export var mark_size: float = 0.018
## Размер пробитых отверстий, м.
@export var punch_size: float = 0.012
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
## Как повернуть оружие в руке: у топора древко идёт поперёк головы.
@export var hold_turn: float = 0.0

@export_group("Особое")
## Обычные заказчики такого не просят: только замок и ярмарка.
@export var is_commission_only := false
## Легендарный предмет: один экземпляр, продать нельзя.
@export var is_unique_unsellable: bool = false


func get_optimal_temp_min() -> float:
	return optimal_temp_min if optimal_temp_min > 0.0 else metal_type.optimal_temp_min


func get_optimal_temp_max() -> float:
	return optimal_temp_max if optimal_temp_max > 0.0 else metal_type.optimal_temp_max


func get_max_temp() -> float:
	return max_temp if max_temp > 0.0 else metal_type.max_temp


func get_technique(zone: int) -> Technique:
	return techniques[zone] if zone < techniques.size() else Technique.SHAPE


func get_weld_temp() -> float:
	return lerpf(get_optimal_temp_min(), get_optimal_temp_max(), WELD_HEAT)


func can_engrave() -> bool:
	return engrave_range != Vector2.ZERO


func is_jewelry() -> bool:
	return category == Category.JEWELRY
