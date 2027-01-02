class_name OrderGenerator
extends RefCounted
## Придумывает заказы из открытых рецептов. Домашние вещи просят жители деревни,
## оружие и доспех — проезжие (Traveler): и те и другие потом приходят за готовым сами.

## Как часто у заказчика есть пожелание к виду вещи.
const WISH_CHANCE := 0.55
## id рецепта -> кто просит и что пишет.
const NEIGHBORS := {
	&"horseshoe": [
		["Тихон", "Кобыла опять потеряла подкову. Говорит, не она."],
		["Веда", "Общинной лошади, к пахоте."],
		["Гордей", "Доски возить надо, а лошадь босая."],
	],
	&"hinge": [
		["Гордей", "Делаю дверь соседям, петли не хватает."],
		["Агафья", "Калитка скрипит так, что соседей не слышно."],
		["Осип", "Дверца у шкафа с травами отвалилась."],
	],
	&"kitchen_knife": [
		["Осип", "Травы резать. Только травы."],
		["Лада", "Старый точили, пока он не кончился."],
		["Агафья", "Режу хлеб, а он крошится."],
	],
	&"sickle": [
		["Веда", "Ещё один жнец без серпа."],
		["Агафья", "Крапиву у крыльца пора проучить."],
		["Тихон", "Траву кобыле. Сама она не косит."],
	],
	&"candlestick": [
		["Осип", "Свеча падает на рецепты. Дважды горели."],
		["Веда", "В общинный дом. Вечерами темно спорить."],
		["Лада", "Шить вечерами. Глаза не казённые."],
	],
	&"lock": [
		["Гордей", "Инструмент пропадает. Догадываюсь кто, но замок вежливее."],
		["Осип", "На шкаф с настойками. Ждан опять кашляет."],
		["Агафья", "На погреб. Мишка нашёл варенье."],
	],
}
const TRAVELERS := {
	CraftRecipe.Category.WEAPON: ["Наёмник", "Охотник", "Купец"],
	CraftRecipe.Category.ARMOR: ["Караульный", "Оруженосец", "Ополченец"],
	CraftRecipe.Category.JEWELRY: ["Знатная дама", "Жених", "Купец"],
}
const NOTES := {
	CraftRecipe.Category.WEAPON: [
		"Вопросов не задавайте.", "Дорога впереди неспокойная.", "Нужен крепкий клинок, без трещин.",
	],
	CraftRecipe.Category.ARMOR: [
		"На стенах видели огни.", "Капитан велел перевооружаться.", "Прошлый не выдержал удара.",
	],
	CraftRecipe.Category.JEWELRY: [
		"К свадьбе. Чтобы блестело.", "Подарок. Кому, не спрашивайте.", "В городе берут втрое, а работа хуже.",
	],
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
	if NEIGHBORS.has(recipe.id):
		var asked: Array = _get_free_neighbors(recipe.id).pick_random()
		order.customer_name = asked[0]
		order.note = asked[1]
	else:
		order.customer_name = TRAVELERS[recipe.category].pick_random()
		order.note = NOTES[recipe.category].pick_random()
	order.required_quality = snappedf(minf(45.0 + randf() * 25.0 + reputation, 90.0), 5.0)
	order.reward = snappedi(int(recipe.base_price * (0.6 + order.required_quality / 100.0)), 5)
	order.days = randi_range(1, 2)
	if randf() < WISH_CHANCE:
		order.wish = _make_wish(recipe)
	order.posted_day = GameState.day
	return order


## Одно пожелание к виду: любой вариант, кроме того, что стоит в эскизе первым.
func _make_wish(recipe: CraftRecipe) -> Dictionary:
	var options := Design.get_options(recipe)
	if options.is_empty():
		return {}
	var key: StringName = options.keys().pick_random()
	return {key: randi_range(1, (options[key] as Array).size() - 1)}


## Гость главы занят своим делом и второго заказа не вешает.
func _get_free_neighbors(id: StringName) -> Array:
	var chapter := Story.get_chapter()
	var guest := chapter.visitor_name if chapter else ""
	return NEIGHBORS[id].filter(func(line: Array) -> bool: return line[0] != guest)
