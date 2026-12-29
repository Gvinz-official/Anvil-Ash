class_name OrderGenerator
extends RefCounted
## Придумывает заказы из открытых рецептов.

const CUSTOMERS := {
	CraftRecipe.Category.DOMESTIC: ["Фермер", "Мельник", "Повариха", "Конюх", "Травница"],
	CraftRecipe.Category.WEAPON: ["Наёмник", "Незнакомец", "Охотник", "Сержант", "Купец"],
	CraftRecipe.Category.ARMOR: ["Стражник", "Караульный", "Оруженосец", "Ополченец"],
}
const NOTES := {
	CraftRecipe.Category.DOMESTIC: [
		"Старое совсем износилось.", "Лишь бы служило до осени.", "Сосед хвалил вашу работу.",
	],
	CraftRecipe.Category.WEAPON: [
		"Вопросов не задавайте.", "Дорога впереди неспокойная.", "Нужен крепкий клинок, без трещин.",
	],
	CraftRecipe.Category.ARMOR: [
		"На стенах видели огни.", "Капитан велел перевооружаться.", "Прошлый не выдержал удара.",
	],
}
const DAY := preload("res://data/atmosphere/day.tres")
const EVENING := preload("res://data/atmosphere/alarm_evening.tres")
const NIGHT := preload("res://data/atmosphere/night.tres")
const ATMOSPHERES := {
	CraftRecipe.Category.DOMESTIC: [DAY],
	CraftRecipe.Category.WEAPON: [NIGHT, NIGHT, EVENING],
	CraftRecipe.Category.ARMOR: [EVENING, EVENING, DAY],
}


func generate(
	recipes: Array[CraftRecipe], reputation: int, existing: Array[OrderData]
) -> OrderData:
	# По возможности без повторов на доске.
	var taken := existing.map(func(o: OrderData) -> CraftRecipe: return o.recipe)
	var fresh := recipes.filter(func(r: CraftRecipe) -> bool: return r not in taken)
	var recipe: CraftRecipe = (recipes if fresh.is_empty() else fresh).pick_random()
	var order := OrderData.new()
	order.id = StringName("%s_%d" % [recipe.id, randi()])
	order.recipe = recipe
	order.customer_name = CUSTOMERS[recipe.category].pick_random()
	order.note = NOTES[recipe.category].pick_random()
	order.atmosphere = ATMOSPHERES[recipe.category].pick_random()
	order.required_quality = snappedf(minf(45.0 + randf() * 25.0 + reputation, 90.0), 5.0)
	order.reward = snappedi(int(recipe.base_price * (0.6 + order.required_quality / 100.0)), 5)
	return order
