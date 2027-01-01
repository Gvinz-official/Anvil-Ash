extends Node
## Глобальное состояние: деньги, репутация, дни, доска заказов, витрина, настройки.

signal money_changed(amount: int)
signal active_order_changed(order: OrderData)
signal shop_open_changed(is_open: bool)
signal board_changed
signal stock_changed
signal metal_changed
signal legend_changed
## Заказчик расплатился и забрал вещь.
signal pickup_collected(pickup: Pickup)
signal day_changed(day: int)
signal fov_changed(fov: float)
## Короткое всплывающее сообщение для HUD.
signal notified(text: String)

const SAVE_PATH := "user://save.cfg"
const BOARD_SIZE := 3
const BATCH_SIZE := 5
## Доли базовой цены: себестоимость одной вещи из партии и цена на витрине.
const BATCH_COST_RATE := 0.35
const SHELF_PRICE_RATE := 0.7
## Столько партий подмастерье успевает за день.
const MAX_JOBS := 2
const SELL_INTERVAL := 12.0
## Минимальное качество прототипа, чтобы запустить партию.
const CERTIFY_QUALITY := 60.0
## С этого качества клиент доплачивает и репутация растёт вдвое.
const BONUS_QUALITY := 90.0
const BONUS_RATE := 0.25
## Доплата за сданное в срок.
const RUSH_RATE := 0.2
## Сколько готовых вещей могут ждать заказчиков на прилавке.
const MAX_PICKUPS := 2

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
	preload("res://data/metals/mild.tres"),
	preload("res://data/metals/steel.tres"),
]
const START_METAL := {&"iron": 5, &"mild": 1, &"steel": 1}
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
	"upgrades", "jobs", "fire_day",
]


## Готовая вещь ждёт на прилавке, пока за ней идёт заказчик.
class Pickup:
	var order: OrderData
	var payment := 0
	var gained := 1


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
## id рецепта -> день, к утру которого подмастерье докуёт партию.
var jobs: Dictionary = {}
var pickups: Array[Pickup] = []
## День, когда последний раз разжигали горн: за ночь он остывает.
var fire_day: int = 0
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
## Возвращает false, если сейчас идти некому.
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
		# Деревни рядом нет только в тестах: там продаём сразу.
		if send_buyer.is_valid():
			send_buyer.call()
		else:
			sell_one()


## Ночью деревня спит.
func has_buyers() -> bool:
	return not Clock.is_night()


func is_forge_lit() -> bool:
	return fire_day == day


func light_forge() -> void:
	fire_day = day
	save_game()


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


## Плата с доплатами: за безупречную работу и за срок.
func get_payment(order: OrderData, quality: float) -> int:
	var payment := order.reward
	if quality >= BONUS_QUALITY:
		payment += roundi(order.reward * BONUS_RATE)
	if order.is_on_time():
		payment += roundi(order.reward * RUSH_RATE)
	return payment


func _get_gained(quality: float) -> int:
	return 2 if quality >= BONUS_QUALITY else 1


## Сюжетный заказ отдают гостю из рук в руки. Возвращает полученную сумму.
func complete_order(quality: float) -> int:
	var order := active_order
	var payment := get_payment(order, quality)
	earn(payment, _get_gained(quality))
	day_orders += 1
	var chapter := Story.get_chapter()
	var is_story := order == Story.get_order()
	_close_active_order()
	if is_story:
		get_tree().call_group(
			"story_panel", "show_pages", Story.complete(quality), chapter if chapter.choice_flag else null
		)
	save_game()
	return payment


## Обычный заказ остаётся на прилавке: заказчик придёт сам и тогда заплатит.
func hand_over(quality: float) -> Pickup:
	var pickup := Pickup.new()
	pickup.order = active_order
	pickup.payment = get_payment(active_order, quality)
	pickup.gained = _get_gained(quality)
	pickups.append(pickup)
	_close_active_order()
	save_game()
	return pickup


func collect(pickup: Pickup) -> void:
	pickups.erase(pickup)
	earn(pickup.payment, pickup.gained)
	day_orders += 1
	pickup_collected.emit(pickup)
	notified.emit("%s: заказ забрали, +%d" % [pickup.order.customer_name, pickup.payment])
	save_game()


func _close_active_order() -> void:
	board.erase(active_order)
	active_order = null
	board_changed.emit()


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
		certified.has(recipe.id) and not stock.has(recipe.id) and not jobs.has(recipe.id)
		and jobs.size() < MAX_JOBS and money >= get_batch_cost(recipe)
	)


## Партию куёт подмастерье, на полке она появится утром.
func buy_batch(recipe: CraftRecipe) -> void:
	if not can_buy_batch(recipe):
		return
	money -= get_batch_cost(recipe)
	jobs[recipe.id] = day + 1
	stock_changed.emit()
	save_game()


## Сон до утра: сюжет идёт дальше, если заказ главы сдан.
func start_next_day() -> void:
	day += 1
	Story.advance()
	_begin_day(Story.get_mood().hour if Story.get_mood() else Clock.MORNING)


## Ночь прошла за событием главы, и новый день начался в этот час; глава ещё не сменилась.
func skip_night(wake_hour: float) -> void:
	day += 1
	_begin_day(wake_hour)


## Невыполненный активный заказ остаётся, остальная доска обновляется.
func _begin_day(wake_hour: float) -> void:
	shop_open = false
	day_income = 0
	day_orders = 0
	day_sales = 0
	_finish_jobs()
	# За ночь всё остыло, и горн тоже.
	for item: Workpiece in get_tree().get_nodes_in_group("workpieces"):
		item.temperature = Workpiece.ROOM_TEMPERATURE
	_fill_board()
	Clock.set_hour(wake_hour)
	board_changed.emit()
	day_changed.emit(day)
	save_game()


func _finish_jobs() -> void:
	var names: PackedStringArray = []
	for id: StringName in jobs.keys():
		if jobs[id] <= day:
			jobs.erase(id)
			stock[id] = BATCH_SIZE
			names.append(get_recipe(id).item_name.to_lower())
	if not names.is_empty():
		stock_changed.emit()
		notified.emit("Савва закончил партию: %s. Вещи на полке у прилавка" % ", ".join(names))


func save_game() -> void:
	if not saving_enabled:
		return
	var file := ConfigFile.new()
	for key: String in SAVED_KEYS:
		file.set_value("progress", key, get(key))
	# Заказчики дойдут и без игрока: плата за вещи на прилавке уже его.
	for pickup in pickups:
		file.set_value("progress", "money", file.get_value("progress", "money") + pickup.payment)
		file.set_value("progress", "reputation", file.get_value("progress", "reputation") + pickup.gained)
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
	jobs.clear()
	pickups.clear()
	fire_day = 0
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
