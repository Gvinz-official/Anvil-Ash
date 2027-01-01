extends Node
## Глобальное состояние: деньги, репутация, дни, доска заказов, витрина, настройки.

signal money_changed(amount: int)
signal active_order_changed(order: OrderData)
signal shop_open_changed(is_open: bool)
signal board_changed
signal stock_changed
signal metal_changed
signal legend_changed
signal day_changed(day: int)
signal fov_changed(fov: float)
## Короткое всплывающее сообщение для HUD.
signal notified(text: String)

const SAVE_PATH := "user://save.cfg"
const BOARD_SIZE := 3
const BATCH_SIZE := 5
## Доли базовой цены: себестоимость одной вещи из партии и цена на витрине.
const BATCH_COST_RATE := 0.25
const SHELF_PRICE_RATE := 0.6
const SELL_INTERVAL := 12.0
## Минимальное качество прототипа, чтобы запустить партию.
const CERTIFY_QUALITY := 60.0
## С этого качества клиент доплачивает и репутация растёт вдвое.
const BONUS_QUALITY := 90.0
const BONUS_RATE := 0.25

const RECIPES: Array[CraftRecipe] = [
	preload("res://data/recipes/horseshoe.tres"),
	preload("res://data/recipes/simple_helmet.tres"),
	preload("res://data/recipes/dagger.tres"),
	preload("res://data/recipes/hinge.tres"),
	preload("res://data/recipes/kitchen_knife.tres"),
	preload("res://data/recipes/sickle.tres"),
	preload("res://data/recipes/round_shield.tres"),
	preload("res://data/recipes/short_sword.tres"),
]
const METALS: Array[MetalData] = [
	preload("res://data/metals/iron.tres"),
	preload("res://data/metals/steel.tres"),
]
const START_METAL := {&"iron": 5, &"steel": 1}
## Связка слитков дешевле, чем поштучно.
const METAL_PACK := 5
const METAL_PACK_RATE := 0.8
## Доля цены металла, которую дают за лом.
const SCRAP_RATE := 0.5
const UPGRADES: Array[UpgradeData] = [
	preload("res://data/upgrades/bellows.tres"),
	preload("res://data/upgrades/hammer.tres"),
	preload("res://data/upgrades/barrels.tres"),
	preload("res://data/upgrades/vise.tres"),
]
const LEGEND_ORDER: OrderData = preload("res://data/orders/star_blade.tres")
const SAVED_KEYS: Array[String] = [
	"money", "reputation", "day", "certified", "stock", "legend_quality", "legend_attempts",
	"upgrades",
]

## Меньше нуля — долг за металл, его закроют следующие заказы.
var money: int = 0:
	set(value):
		money = value
		money_changed.emit(money)

var active_order: OrderData:
	set(value):
		active_order = value
		active_order_changed.emit(active_order)

var shop_open: bool = false:
	set(value):
		shop_open = value
		_sell_timer = 0.0
		shop_open_changed.emit(shop_open)

var day: int = 1
var reputation: int = 0
var board: Array[OrderData] = []
## id рецепта -> качество испытанного прототипа.
var certified: Dictionary = {}
## id рецепта -> сколько штук на витрине.
var stock: Dictionary = {}
## id металла -> слитков на стеллаже.
var metal: Dictionary = START_METAL.duplicate()
## id улучшения -> купленный уровень.
var upgrades: Dictionary = {}
## Качество легендарного клинка; 0 — ещё не выкован.
var legend_quality: float = 0.0
var legend_attempts: int = 0
var day_income: int = 0
var day_orders: int = 0
var day_sales: int = 0

var mouse_sensitivity: float = 1.0
var invert_mouse := false
## Угол обзора при ходьбе; у станций свой.
var fov: float = 75.0:
	set(value):
		fov = value
		fov_changed.emit(fov)
var volume: float = 0.8:
	set(value):
		volume = value
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))

## true только в настоящей игре; тесты сохранение не трогают.
var saving_enabled := false
## Следующая загрузка мира начнёт игру сразу, минуя главное меню.
var skip_menu := false

## Деревня отправляет покупателя к прилавку, и вещь продаётся, когда он дойдёт.
## Возвращает false, если идти некому.
var send_buyer: Callable

var _sell_timer := 0.0
var _generator := OrderGenerator.new()


func _ready() -> void:
	volume = volume
	_fill_board()


func _process(delta: float) -> void:
	advance_shop(delta)


func advance_shop(delta: float) -> void:
	if not shop_open or stock.is_empty() or not has_buyers():
		return
	_sell_timer += delta
	if _sell_timer >= SELL_INTERVAL:
		_sell_timer = 0.0
		if not (send_buyer.is_valid() and send_buyer.call()):
			sell_one()


## Ночью деревня спит. Событие главы торговле не мешает, иначе лавка стояла бы днями.
func has_buyers() -> bool:
	return Story.get_mood() != null or not Clock.is_night()


## Взгляд мышью: сдвиг курсора с учётом настроек.
func scale_look(relative: Vector2) -> Vector2:
	return relative * mouse_sensitivity * Vector2(1.0, -1.0 if invert_mouse else 1.0)


func has_progress() -> bool:
	return day > 1 or reputation > 0 or money > 0 or Story.intro_seen


func get_recipe(id: StringName) -> CraftRecipe:
	for recipe in RECIPES:
		if recipe.id == id:
			return recipe
	return null


func get_unlocked_recipes() -> Array[CraftRecipe]:
	return RECIPES.filter(func(r: CraftRecipe) -> bool: return r.required_reputation <= reputation)


## Закрывает активный заказ и возвращает полученную сумму.
func complete_order(quality: float) -> int:
	var order := active_order
	var payment := order.reward
	var gained := 1
	if quality >= BONUS_QUALITY:
		payment += roundi(order.reward * BONUS_RATE)
		gained = 2
	earn(payment, gained)
	day_orders += 1
	var is_story := order == Story.get_order()
	var chapter := Story.get_chapter()
	board.erase(order)
	active_order = null
	board_changed.emit()
	if is_story:
		get_tree().call_group(
			"story_panel", "show_pages", Story.complete(quality), chapter if chapter.choice_flag else null
		)
	save_game()
	return payment


## Плата за работу: монеты и доброе имя.
func earn(coins: int, gained: int) -> void:
	var known := get_unlocked_recipes().size()
	reputation += gained
	money += coins
	day_income += coins
	if get_unlocked_recipes().size() > known:
		notified.emit("Репутация растёт: новые изделия появятся в заказах завтра")


func complete_legend(quality: float) -> void:
	legend_quality = quality
	Story.complete(quality)
	board.erase(LEGEND_ORDER)
	active_order = null
	board_changed.emit()
	legend_changed.emit()
	save_game()


## Оружию и доспеху для первой партии мало стенда, нужен ещё учебный бой.
func needs_bout(recipe: CraftRecipe, quality: float) -> bool:
	return (
		recipe.trial != CraftRecipe.Trial.NONE
		and quality >= CERTIFY_QUALITY
		and not certified.has(recipe.id)
	)


## Испытанное изделие становится образцом для партии.
func certify(recipe: CraftRecipe, quality: float, bout_won: bool = false) -> void:
	if recipe.is_unique_unsellable or quality < CERTIFY_QUALITY:
		return
	if needs_bout(recipe, quality) and not bout_won:
		notified.emit("Стенд пройден. Для партии нужна боевая проверка: [E] у стенда с вещью в руках")
		return
	if quality <= certified.get(recipe.id, 0.0):
		return
	certified[recipe.id] = quality
	stock_changed.emit()
	notified.emit("Образец принят: %s, %d%%. Партию можно заказать у прилавка" % [recipe.item_name, quality])
	save_game()


func get_metal_cost(type: MetalData, count: int) -> int:
	return roundi(type.price * count * (METAL_PACK_RATE if count >= METAL_PACK else 1.0))


## Сколько слитков не хватает на заготовку.
func get_missing_metal(recipe: CraftRecipe) -> int:
	return 0 if recipe.is_unique_unsellable else maxi(recipe.ingots - metal.get(recipe.metal_type.id, 0), 0)


func can_buy_metal(type: MetalData, count: int) -> bool:
	return money >= get_metal_cost(type, count)


func buy_metal(type: MetalData, count: int) -> void:
	if can_buy_metal(type, count):
		_add_metal(type, count)


## Металл под заказ дают и в долг, чтобы без монет работа не вставала.
func buy_missing_metal(recipe: CraftRecipe) -> void:
	_add_metal(recipe.metal_type, get_missing_metal(recipe))


func _add_metal(type: MetalData, count: int) -> void:
	money -= get_metal_cost(type, count)
	metal[type.id] = metal.get(type.id, 0) + count
	metal_changed.emit()
	save_game()


func take_metal(recipe: CraftRecipe) -> void:
	if recipe.is_unique_unsellable:
		return
	metal[recipe.metal_type.id] -= recipe.ingots
	metal_changed.emit()


func get_scrap_price(recipe: CraftRecipe) -> int:
	return roundi(recipe.metal_type.price * recipe.ingots * SCRAP_RATE)


## Нетронутую заготовку кладут обратно слитками, остальное уходит в лом.
func return_workpiece(item: Workpiece) -> void:
	if item.recipe.is_unique_unsellable:
		return
	if item.is_untouched():
		metal[item.recipe.metal_type.id] = metal.get(item.recipe.metal_type.id, 0) + item.recipe.ingots
		metal_changed.emit()
	else:
		money += get_scrap_price(item.recipe)
	save_game()


func get_upgrade(id: StringName) -> int:
	return upgrades.get(id, 0)


func can_buy_upgrade(upgrade: UpgradeData) -> bool:
	var level := get_upgrade(upgrade.id)
	return level < upgrade.get_max_level() and money >= upgrade.prices[level]


func buy_upgrade(upgrade: UpgradeData) -> void:
	if not can_buy_upgrade(upgrade):
		return
	var level := get_upgrade(upgrade.id)
	money -= upgrade.prices[level]
	upgrades[upgrade.id] = level + 1
	save_game()


func get_batch_cost(recipe: CraftRecipe) -> int:
	return roundi(recipe.base_price * BATCH_COST_RATE * BATCH_SIZE)


func get_shelf_price(recipe: CraftRecipe) -> int:
	return roundi(recipe.base_price * SHELF_PRICE_RATE * certified.get(recipe.id, 0.0) / 100.0)


func can_buy_batch(recipe: CraftRecipe) -> bool:
	return (
		certified.has(recipe.id) and not stock.has(recipe.id) and money >= get_batch_cost(recipe)
	)


func buy_batch(recipe: CraftRecipe) -> void:
	if not can_buy_batch(recipe):
		return
	money -= get_batch_cost(recipe)
	stock[recipe.id] = BATCH_SIZE
	stock_changed.emit()
	save_game()


## Новый день: невыполненный активный заказ остаётся, остальная доска обновляется.
func start_next_day() -> void:
	shop_open = false
	day += 1
	Story.advance()
	day_income = 0
	day_orders = 0
	day_sales = 0
	_fill_board()
	Clock.set_hour(Clock.MORNING)
	board_changed.emit()
	day_changed.emit(day)
	save_game()


func save_game() -> void:
	if not saving_enabled:
		return
	var file := ConfigFile.new()
	for key: String in SAVED_KEYS:
		file.set_value("progress", key, get(key))
	file.set_value("progress", "metal", _get_saved_metal())
	file.set_value("progress", "hour", Clock.hour)
	Story.write_save(file)
	Errands.write_save(file)
	file.set_value("settings", "mouse_sensitivity", mouse_sensitivity)
	file.set_value("settings", "invert_mouse", invert_mouse)
	file.set_value("settings", "fov", fov)
	file.set_value("settings", "volume", volume)
	file.set_value("settings", "music_volume", Music.volume)
	file.set_value("settings", "graphics", Graphics.quality)
	file.set_value("settings", "fullscreen", Graphics.fullscreen)
	file.set_value("settings", "render_scale", Graphics.render_scale)
	file.set_value("settings", "vsync", Graphics.vsync)
	file.save(SAVE_PATH)


## Начатая работа не сохраняется, поэтому её металл возвращается на стеллаж.
func _get_saved_metal() -> Dictionary:
	var total := metal.duplicate()
	for item: Workpiece in get_tree().get_nodes_in_group("workpieces"):
		if not (item.is_queued_for_deletion() or item.is_scrap() or item.recipe.is_unique_unsellable):
			var id := item.recipe.metal_type.id
			total[id] = total.get(id, 0) + item.recipe.ingots
	return total


func load_game() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	mouse_sensitivity = file.get_value("settings", "mouse_sensitivity", mouse_sensitivity)
	invert_mouse = file.get_value("settings", "invert_mouse", invert_mouse)
	fov = file.get_value("settings", "fov", fov)
	volume = file.get_value("settings", "volume", volume)
	Music.volume = file.get_value("settings", "music_volume", Music.volume)
	Graphics.quality = file.get_value("settings", "graphics", Graphics.quality)
	Graphics.fullscreen = file.get_value("settings", "fullscreen", Graphics.fullscreen)
	Graphics.render_scale = file.get_value("settings", "render_scale", Graphics.render_scale)
	Graphics.vsync = file.get_value("settings", "vsync", Graphics.vsync)
	for key: String in SAVED_KEYS:
		set(key, file.get_value("progress", key, get(key)))
	metal = file.get_value("progress", "metal", metal)
	Story.read_save(file)
	Errands.read_save(file)
	_fill_board()
	board_changed.emit()
	stock_changed.emit()
	legend_changed.emit()
	day_changed.emit(day)
	Clock.set_hour(file.get_value("progress", "hour", Clock.MORNING))


func reset_progress() -> void:
	shop_open = false
	day = 1
	reputation = 0
	legend_quality = 0.0
	legend_attempts = 0
	metal = START_METAL.duplicate()
	upgrades = {}
	Clock.set_hour(Clock.MORNING)
	certified.clear()
	stock.clear()
	day_income = 0
	day_orders = 0
	day_sales = 0
	Story.reset()
	Errands.reset()
	active_order = null
	_fill_board()
	money = 0
	board_changed.emit()
	stock_changed.emit()
	day_changed.emit(day)
	save_game()


## Сюжетный заказ, начатый обычный и новые, всего BOARD_SIZE, и сверх них поручение жителя.
func _fill_board() -> void:
	board.clear()
	if Story.get_order():
		board.append(Story.get_order())
	if active_order and active_order not in board and not Errands.is_errand_order(active_order):
		board.append(active_order)
	while board.size() < BOARD_SIZE:
		board.append(_generator.generate(get_unlocked_recipes(), reputation, board))
	board.append_array(Errands.get_active_orders())


## Продаёт вещь с витрины; false — лавка закрыта или витрина пуста.
func sell_one() -> bool:
	if not shop_open or stock.is_empty():
		return false
	var id: StringName = stock.keys().pick_random()
	var recipe := get_recipe(id)
	var price := get_shelf_price(recipe)
	stock[id] -= 1
	if stock[id] <= 0:
		stock.erase(id)
	money += price
	day_income += price
	day_sales += 1
	stock_changed.emit()
	notified.emit("Продано с витрины: %s, +%d" % [recipe.item_name, price])
	save_game()
	return true


func get_stock_size() -> int:
	var total := 0
	for count: int in stock.values():
		total += count
	return total
