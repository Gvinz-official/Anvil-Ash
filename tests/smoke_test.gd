extends Node
## Проверка каркаса: godot --headless --path . res://tests/smoke_test.tscn
## Код возврата 0 — всё в порядке, 1 — есть ошибки.

const ROUTE := [
	"ForgeStation", "AnvilStation", "QuenchWater", "QuenchOil", "WorkbenchStation",
]

const STATIC_ORDERS: Array[OrderData] = [
	preload("res://data/orders/farmer_horseshoe.tres"),
	preload("res://data/orders/guard_helmet.tres"),
	preload("res://data/orders/stranger_dagger.tres"),
]

var _failures := 0


func _ready() -> void:
	var world := (load("res://scenes/ForgeWorld.tscn") as PackedScene).instantiate()
	add_child(world)
	var player: Player = world.get_node("Player")
	var stations := world.get_node("Stations")
	var atmosphere: AtmosphereManager = world.get_node("AtmosphereManager")
	var rack: MaterialRack = stations.get_node("MaterialRack")

	Curtain.is_instant = true
	_check(atmosphere.current_preset.id == &"morning", "игра начинается утром")
	_test_kindling(player, stations)
	_test_metal(player, rack)
	GameState.metal = {&"iron": 99, &"mild": 99, &"steel": 99, &"silver": 99, &"gold": 99}
	_use_rack(rack, player)
	_check(player.carried == null, "без заказа стеллаж ничего не выдаёт")

	_check(GameState.board.size() == 3, "на доске три заказа")
	for order in STATIC_ORDERS:
		GameState.active_order = order
		_check(GameState.active_order == order, "заказ %s выбран" % order.id)
		_check(atmosphere.current_preset.id == &"morning", "заказ не меняет время суток")
		var recipe := order.recipe
		_check(
			recipe.get_optimal_temp_min() < recipe.get_optimal_temp_max()
			and recipe.get_optimal_temp_max() < recipe.get_max_temp()
			and recipe.get_max_temp() < recipe.metal_type.melting_temp,
			"температуры %s упорядочены" % recipe.id
		)

		_use_rack(rack, player)
		var item := player.carried
		_check(item != null and item.recipe == recipe, "заготовка %s выдана" % recipe.id)
		for station_name: String in ROUTE:
			var station: Station = stations.get_node(station_name)
			station.interact(player)
			_check(station.workpiece == item and player.carried == null, "%s: положить" % station_name)
			station.interact(player)
			_check(station.workpiece == null and player.carried == item, "%s: взять" % station_name)
		_use_rack(rack, player)
		_check(player.carried == null, "заготовка возвращена")

	await _test_forging(player, stations)
	_test_music()
	_test_quenching()
	await _test_full_cycle(player, stations)
	_test_shop(player, stations)
	_test_clock(atmosphere)
	_test_deadlines()
	_test_customers(world, player, stations)
	await _test_rest(world, player, stations)
	_test_upgrades()
	_test_techniques()
	_test_looks()
	_test_engraving(player, stations)
	_test_smelting(player, stations)
	_test_saved_items(world, player, stations)
	_test_renown(world, player, stations)
	_test_tutorial(world, player, stations)
	_test_controls()
	_test_graphics(world)
	_test_sky(world)
	await _test_destruction(world, player)
	_test_menus(world)
	_test_village(world, player)
	_test_errands(world, player, stations)
	await _test_story(world, player)
	await _test_legend(player, stations)
	_check(Story.get_chapter() == null and Story.get_order() == null, "кампания пройдена")

	# Игрок стоит на полу и видит станцию перед собой.
	player.global_position = Vector3(0.0, 0.1, 0.8)
	# В разговорах игрок поворачивался к гостю.
	player.rotation.y = 0.0
	player.get_node("Camera").rotation.x = -0.6
	for i in 30:
		await get_tree().physics_frame
	_check(player.is_on_floor(), "игрок стоит на полу")
	_check(player.get_target_station() is AnvilStation, "луч видит наковальню")
	# Смотрим прямо перед собой: огонь горна и доска заказов тоже откликаются.
	for look: Array in [[Vector3(-1.6, 0.1, -1.4), 0.0, "ForgeStation"], [Vector3(3.0, 0.1, 1.5), -PI / 2, "ShopCounter"]]:
		player.global_position = look[0]
		player.rotation.y = look[1]
		player.get_node("Camera").rotation.x = 0.0
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(player.get_target_station() == stations.get_node(look[2]), "взгляд прямо: %s" % look[2])
	player.rotation.y = 0.0
	player.global_position = Vector3(0.0, 0.1, 0.8)
	Input.action_press("move_back")
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("move_back")
	_check(player.global_position.z > 1.5, "игрок ходит")
	# Подобранная вещь исчезает прямо под прицелом, и следующий взгляд не должен о неё споткнуться.
	var nail := Errands.get_offer("Мишка")
	if nail == null:
		nail = load("res://data/errands/nail.tres")
	Errands.accept(nail)
	player.global_position = nail.spots[0] + Vector3(0, 0.08, 1.2)
	player.get_node("Camera").rotation.x = -0.92
	for i in 4:
		await get_tree().physics_frame
	_check(player.get_target_station() is ErrandItem, "взгляд находит потерянную вещь")
	if player.get_target_station() is ErrandItem:
		player.get_target_station().interact(player)
	player.get_node("Camera").rotation.x = 0.6
	for i in 4:
		await get_tree().physics_frame
	player.global_position = Vector3(0.0, 0.1, 0.8)
	player.get_node("Camera").rotation.x = -0.6
	for i in 4:
		await get_tree().physics_frame
	_check(player.get_target_station() is AnvilStation, "после находки игра идёт дальше")
	Errands.reset()
	# Через ворота можно выйти на улицу.
	player.rotation.y = PI
	player.global_position = Vector3(0.3, 0.1, 15.5)
	Input.action_press("move_forward")
	for i in 90:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	_check(player.global_position.z > 18.5 and player.is_on_floor(), "игрок выходит в деревню")

	print("SMOKE TEST: %s" % ("OK" if _failures == 0 else "ошибок: %d" % _failures))
	get_tree().quit(1 if _failures else 0)


## Утром горн холодный: греть в нём нельзя, меха молчат, E разжигает угли.
func _test_kindling(player: Player, stations: Node) -> void:
	var forge: ForgeStation = stations.get_node("ForgeStation")
	GameState.fire_day = 0
	_check(not forge.is_lit() and forge.get_prompt(player).contains("Разжечь"), "утром горн холодный")
	forge.set_pumping(true)
	forge.advance(5.0)
	_check(forge.fire_temperature < 50.0 and not forge._pumping, "холодные угли мехами не раздуть")
	forge.interact(player)
	_check(forge.is_lit() and forge.workpiece == null, "горн разожжён")
	for i in 120:
		forge.advance(0.05)
	_check(is_equal_approx(forge.fire_temperature, ForgeStation.IDLE_TEMPERATURE), "угли занялись за шесть секунд")
	_check(forge.get_prompt(player).contains("меха"), "можно работать")


## Срок: доплата вовремя, без штрафа потом; сюжетный считается от начала главы.
func _test_deadlines() -> void:
	var order := OrderData.new()
	order.recipe = GameState.RECIPES[0]
	order.reward = 100
	order.days = 2
	order.posted_day = GameState.day
	order.note = "а"
	order.late_note = "б"
	_check(order.is_on_time() and order.get_deadline_text() == "до завтрашнего вечера" and order.get_note() == "а", "срок идёт")
	_check(GameState.get_payment(order, 70.0) == 120 and GameState.get_payment(order, 95.0) == 145, "доплата за срок")
	order.posted_day -= 2
	_check(not order.is_on_time() and order.get_deadline_text() == "вышел" and order.get_note() == "б", "срок вышел")
	_check(GameState.get_payment(order, 70.0) == 100, "за опоздание не штрафуют")
	for chapter in Story.CHAPTERS:
		if chapter.order.days > 0:
			_check(not chapter.order.late_note.is_empty() and not chapter.visitor_late.is_empty(), "%s: слова об опоздании" % chapter.order.id)


## Заказчики приходят за готовым сами: сосед и проезжий. Ночью ждут утра.
func _test_customers(world: Node, player: Player, stations: Node) -> void:
	var village: Village = world.get_node("Village")
	var shop: ShopCounter = stations.get_node("ShopCounter")
	var rest := player.global_position
	player.global_position = Vector3(-3, 0.1, 0)
	GameState.active_order = null
	GameState.pickups.clear()
	for id: StringName in OrderGenerator.NEIGHBORS:
		for line: Array in OrderGenerator.NEIGHBORS[id]:
			_check(_find_villager(village, line[0]) != null, "%s живёт в деревне" % line[0])
	for category: int in OrderGenerator.TRAVELERS:
		for customer: String in OrderGenerator.TRAVELERS[category]:
			_check(Traveler.LOOKS.has(customer), "%s: есть облик" % customer)
	Clock.set_hour(12.0)
	for customer: String in ["Агафья", "Наёмник"]:
		var order := OrderGenerator.new().generate([GameState.RECIPES[0]], 0, [])
		order.customer_name = customer
		GameState.active_order = order
		var item := _forged(order.recipe)
		item.is_tested = true
		item.temperature = 20.0
		remove_child(item)
		player.carry(item)
		var money := GameState.money
		shop.interact(player)
		_check(player.carried == null and GameState.pickups.size() == 1, "%s: вещь ждёт на прилавке" % customer)
		_check(GameState.money == money and shop._spots[0].get_child_count() == 1, "%s: деньги потом" % customer)
		Clock.set_hour(22.0)
		_live_village(village, 5.0)
		_check(GameState.pickups.size() == 1 and village._courier == null, "%s: ночью не ходят" % customer)
		Clock.set_hour(12.0)
		var seen := false
		for i in 30:
			_live_village(village, 4.0)
			seen = seen or village._courier != null
		_check(seen and GameState.pickups.is_empty(), "%s: пришёл и забрал" % customer)
		_check(GameState.money > money and village._courier == null, "%s: заплатил" % customer)
	_check(not village._traveler.visible, "проезжий ушёл")
	player.global_position = rest


## Сон, дрёма, ночной бой, гость ночует дома.
func _test_rest(world: Node, player: Player, stations: Node) -> void:
	var bed: Bed = stations.get_node("Bed")
	var visitor: Visitor = stations.get_node("Visitor")
	var stand: TestStand = stations.get_node("TestStand")
	Clock.set_hour(12.0)
	_check(stand._get_bout_blocker().is_empty(), "днём стража готова к бою")
	_check(bed.get_prompt(player).contains("до вечера"), "днём можно прилечь")
	var day := GameState.day
	await bed.interact(player)
	_check(Clock.hour == Clock.BEDTIME and GameState.day == day, "дрёма до вечера")
	_check(player.global_position.distance_to(bed.global_position) < 2.0, "игрок встаёт у лежанки")
	_check(visitor.visible, "вечером гость ещё здесь")
	Clock.set_hour(22.0)
	_check(not visitor.visible, "ночью гостя нет")
	_check(not stand._get_bout_blocker().is_empty(), "ночью стража спит")
	_check(bed.get_prompt(player).contains("до утра"), "вечером ложатся спать")
	GameState.light_forge()
	await bed.interact(player)
	_check(GameState.day == day + 1 and Clock.hour == Clock.MORNING, "наступило утро")
	_check(not GameState.is_forge_lit(), "горн за ночь остыл")
	_check(visitor.visible, "утром гость снова входит")
	var panel: StoryPanel = world.get_node("StoryPanel")
	_check(panel.visible, "утренняя заставка")
	_click_through(panel)
	var held := _forged(GameState.RECIPES[0])
	remove_child(held)
	player.carry(held)
	_check(not bed.get_blocker(player).is_empty(), "с вещью в руках не ложатся")
	player.release().free()
	# Вечером гость сам собирается домой и наутро приходит.
	Clock.set_hour(19.9)
	visitor.put("yard1")
	visitor.global_position = visitor._post
	visitor._set_present(true)
	visitor._is_home = false
	Clock.advance(30.0)
	_check(visitor._is_home and visitor.is_leaving(), "в восемь вечера гость уходит домой")
	Clock.set_hour(Clock.MORNING)
	_check(visitor.is_here(), "и возвращается")
	visitor.put("yard1")
	visitor.global_position = visitor._post
	Story.intro_seen = false
	GameState.light_forge()


## Металл: расход, возврат, лом, покупка и долг.
func _test_metal(player: Player, rack: MaterialRack) -> void:
	var order := STATIC_ORDERS[1]
	var metal := order.recipe.metal_type
	GameState.active_order = order
	GameState.money = 0
	GameState.metal = {metal.id: 2}
	_use_rack(rack, player)
	_check(GameState.metal[metal.id] == 0 and player.carried != null, "шлем берёт два слитка")
	_check(GameState._collect_items().size() == 1, "начатая работа попадает в сохранение")
	_use_rack(rack, player)
	_check(GameState.metal[metal.id] == 2 and GameState.money == 0, "нетронутую заготовку возвращают")
	_use_rack(rack, player)
	player.carried.zones[0] = 0.5
	_use_rack(rack, player)
	_check(GameState.metal[metal.id] == 0 and GameState.money == metal.price, "начатое — в лом за полцены")
	_use_rack(rack, player)
	_check(player.carried == null and GameState.metal[metal.id] == 2, "нехватку докупают")
	_check(GameState.money == -metal.price, "в долг, если монет мало")
	_check(not GameState.can_buy_metal(metal, 1), "впрок в долг не дают")
	_use_rack(rack, player)
	_check(player.carried != null, "с долгом можно работать")
	_use_rack(rack, player)
	GameState.money = 100
	GameState.buy_metal(metal, GameState.METAL_PACK)
	_check(GameState.money == 100 - GameState.get_metal_cost(metal, 5) and GameState.metal[metal.id] == 7, "связка")
	_check(GameState.get_metal_cost(metal, 5) < 5 * metal.price, "связка дешевле")
	GameState.money = 0
	GameState.active_order = null


## Сутки: солнце движется, вечер сменяется ночью, покупатели уходят, глава держит свой час.
func _test_clock(atmosphere: AtmosphereManager) -> void:
	Clock.set_hour(Clock.MORNING)
	var sun := atmosphere._sun.rotation
	Clock.advance(60.0)
	_check(is_equal_approx(Clock.hour, 8.0) and Clock.get_text() == "8:00", "час за минуту")
	atmosphere._track_clock()
	_check(atmosphere._sun.rotation != sun, "солнце идёт по небу")
	var day := GameState.day
	GameState.day = 1
	for stop: Array in [[12.0, &"day"], [18.5, &"dusk"], [22.0, &"night"]]:
		Clock.set_hour(stop[0])
		_check(atmosphere.current_preset.id == stop[1], "%d часов: %s" % stop)
	_check(Music.get_current_track() == atmosphere.current_preset.music[0], "ночная музыка")
	GameState.stock = {GameState.RECIPES[0].id: 1}
	GameState.shop_open = true
	GameState.advance_shop(GameState.SELL_INTERVAL * 2.0)
	_check(GameState.get_stock_size() == 1, "ночью не покупают")
	GameState.shop_open = false
	GameState.stock = {}
	Clock.advance(600.0)
	_check(Clock.hour == Clock.LAST_HOUR, "часы ждут игрока")
	# Сумерки: светило меняется у самого горизонта, когда почти погасло.
	var flip := 0
	for i in 50:
		var a := atmosphere._get_moment(18.5 + i * 0.05)[0]
		var b := atmosphere._get_moment(18.55 + i * 0.05)[0]
		if a.moon != b.moon:
			flip += 1
			_check(minf(a.sun_dim, b.sun_dim) < 0.05, "солнце и луна меняются незаметно")
	_check(flip == 1, "луна встаёт один раз")
	GameState.day = 4
	Clock.set_hour(18.5)
	_check(atmosphere.current_preset.id == &"alarm_evening", "на четвёртый день гроза")
	GameState.day = day
	var index := Story.index
	Story.index = 3
	Story.changed.emit()
	Clock.advance(0.0)
	_check(Clock.hour == 0.5 and atmosphere.current_preset.id == &"night", "ночная глава держит ночь")
	_check(Clock.is_night() and not GameState.has_buyers(), "за полночь не торгуют")
	for stop: Array in [[4, 8.0, &"siege_morning"], [4, 13.0, &"siege_day"], [4, 22.0, &"siege"], [2, 12.0, &"gloom"], [7, 23.0, &"starfall"]]:
		Story.index = stop[0]
		Story.changed.emit()
		Clock.set_hour(stop[1])
		_check(atmosphere.current_preset.id == stop[2], "глава %d, %d часов: %s" % [stop[0] + 1, stop[1], stop[2]])
	Story.index = index
	Story.changed.emit()
	Clock.set_hour(Clock.MORNING)
	_check(atmosphere.current_preset.id == &"morning", "снова утро")


func _test_upgrades() -> void:
	var recipe := STATIC_ORDERS[0].recipe
	GameState.money = 10000
	var item := _forged(recipe)
	item.zones[0] = 0.0
	var aside := item.get_zone_point(0) + Vector3(0.02, 0, 0)
	var plain := item.strike(aside, 0.3).accuracy
	var window := item.get_quench_window()
	for upgrade in GameState.UPGRADES:
		for price in upgrade.prices:
			var money := GameState.money
			GameState.buy_upgrade(upgrade)
			_check(GameState.money == money - price, "%s: оплачено" % upgrade.id)
		_check(not GameState.can_buy_upgrade(upgrade), "%s: предел" % upgrade.id)
	_check(item.strike(aside, 0.3).accuracy > plain, "хороший молот точнее")
	_check(item.get_quench_window().x < window.x, "окно закалки шире")
	item.free()
	GameState.upgrades = {}


## Полный проход: нагрев мехами, ковка настоящим вводом, брак от холода и перегрева.
func _test_forging(player: Player, stations: Node) -> void:
	var rack: MaterialRack = stations.get_node("MaterialRack")
	var forge: ForgeStation = stations.get_node("ForgeStation")
	var anvil: AnvilStation = stations.get_node("AnvilStation")

	for order in STATIC_ORDERS:
		GameState.active_order = order
		_use_rack(rack, player)
		var item := player.carried
		var low := item.recipe.get_optimal_temp_min()
		var high := item.recipe.get_optimal_temp_max()
		forge.interact(player)
		_simulate(forge, item, 30.0)
		_check(item.temperature < low, "без мехов металл не догревается")
		var time := 0.0
		while item.temperature < high and time < 30.0:
			forge.set_pumping(forge.fire_temperature < item.recipe.get_max_temp())
			_simulate(forge, item, 0.1)
			time += 0.1
		forge.set_pumping(false)
		_check(time < 15.0, "%s: нагрев за %.1f с" % [item.recipe.id, time])
		_check(item.burn == 0.0, "нагрев без перегара")
		forge.interact(player)

		var before := item.temperature
		item.advance(5.0)
		_check(item.temperature < before and item.temperature > low, "остывает, но ковать ещё можно")
		var hits := 0
		for zone in item.zones.size():
			while not item.is_zone_done(zone) and hits < 100:
				item.temperature = (low + high) * 0.5
				_strike_well(item, zone)
				hits += 1
		_check(item.is_forged() and item.stage_scores["forging"] > 95.0, "аккуратная ковка — высокая оценка")
		var good: float = item.stage_scores["forging"]
		item.strike(item.get_zone_point(0), 1.0)
		_check(item.stage_scores["forging"] < good, "лишний удар снижает оценку")
		_check(item.strike(Vector3(1, 0, 0), 1.0).zone == -1, "удар мимо")
		_use_rack(rack, player)

	# Удар кнопкой мыши: замах, отпускание, анимация молота.
	_use_rack(rack, player)
	var hot := player.carried
	anvil.interact(player)
	hot.temperature = 1000.0
	_check(player.get_target_station() == anvil, "камера закреплена за наковальней")
	var point := hot.get_zone_point(0)
	anvil.aim = Vector2(point.x, point.z)
	_click(anvil, true)
	await get_tree().create_timer(0.5).timeout
	_click(anvil, false)
	await get_tree().create_timer(0.5).timeout
	_check(hot.zones[0] > 0.2, "удар мышью деформирует зону")
	_check(Engine.time_scale == 1.0, "hitstop закончился")
	hot.temperature = 20.0
	for i in 5:
		hot.strike(hot.get_zone_point(1), 1.0)
	_check(hot.is_cracked, "холодный металл трескается")
	anvil.interact(player)
	_check(player.carried == hot, "заготовка снята с наковальни")
	_use_rack(rack, player)

	_use_rack(rack, player)
	var burnt := player.carried
	forge.interact(player)
	forge.set_pumping(true)
	_simulate(forge, burnt, 40.0)
	_check(burnt.is_scrap(), "сильный перегрев даёт брак")
	forge.set_pumping(false)
	forge.interact(player)
	_use_rack(rack, player)


## Правила закалки, отпуска и испытания на отдельных заготовках.
func _test_quenching() -> void:
	var orders := STATIC_ORDERS
	var water := MetalData.QuenchMedium.WATER
	var oil := MetalData.QuenchMedium.OIL
	var horseshoe := orders[0].recipe
	var sickle: CraftRecipe = load("res://data/recipes/sickle.tres")
	var dagger := orders[2].recipe

	var item := _forged(horseshoe)
	_check(not _quench(item, 850.0, water) and not item.is_cracked, "мягкое железо не калится")
	_check(item.get_test_blocker() == "" and item.get_quality() > 95.0, "и без закалки готово")
	_check(not item.get_stage_summary().contains("Закалка"), "лишнего этапа не видно")
	item.free()

	item = _forged(sickle)
	item.temperature = 20.0
	_check(item.get_test_blocker() != "", "незакалённое не испытывают")
	_check(_quench(item, 850.0, water) and item.stage_scores["quenching"] > 99.0, "верная закалка")
	for part in sickle.assembly_parts:
		item.place_part(part.target)
	_check(item.test_hit() and item.test_hit() and item.test_hit(), "изделие держит три удара")
	_check(item.is_tested and item.get_quality() > 95.0, "проверено, качество высокое")
	item.temperature = 700.0
	item.advance(0.01)
	_check(not item.is_quenched and not item.is_tested, "нагрев снимает закалку")
	_check(not _quench(item, 500.0, water), "холодный металл не закаливается")
	_check(_quench(item, 850.0, oil) and item.stage_scores["quenching"] < 65.0, "уклад в масле хуже")
	item.free()

	item = _forged(sickle)
	item.temperature = 850.0
	item.begin_quench(water)
	item.advance(1.2)
	item.end_quench()
	_check(item.is_quenched and item.stage_scores["quenching"] < 60.0, "рано вынули — хуже")
	item.free()

	item = _forged(dagger)
	_check(not _quench(item, 1180.0, water) and item.is_cracked, "перегретая сталь в воде лопается")
	item.free()

	item = _forged(dagger)
	_quench(item, 850.0, oil)
	item.test_hit()
	item.test_hit()
	_check(not item.test_hit() and item.is_cracked, "кинжал без отпуска хрупкий")
	item.free()

	item = _forged(dagger)
	_quench(item, 850.0, oil)
	_check(item.get_quality() < 85.0, "без отпуска качество ниже")
	item.set_forge_temperature(800.0)
	while item.temperature < 300.0:
		item.advance(0.02)
	item.set_forge_temperature(0.0)
	_check(item.is_tempered and item.stage_scores["tempering"] > 95.0, "отпуск завершён")
	item.temperature = 100.0
	_check(item.get_test_blocker() != "", "несобранный кинжал не испытывают")
	_check(item.place_part(Vector3(1, 0, 0)) < 0.0, "мимо оси деталь не встаёт")
	for part in dagger.assembly_parts:
		item.place_part(part.target + Vector3(0, 0, 0.015))
	_check(item.is_assembled and is_equal_approx(item.stage_scores["assembly"], 50.0), "криво — 50%")
	item.clear_parts()
	_check(not item.is_assembled and item.get_next_part() == dagger.assembly_parts[0], "разборка")
	for part in dagger.assembly_parts:
		item.place_part(part.target)
	_check(item.get_quality() > 95.0, "сборка по оси — высокое качество")
	item.temperature = 500.0
	item.advance(0.01)
	_check(not item.is_assembled, "рукоять обгорает в горне")
	item.free()


## Все изделия от стеллажа до оплаты, через сами станции.
func _test_full_cycle(player: Player, stations: Node) -> void:
	var shop: ShopCounter = stations.get_node("ShopCounter")
	var rack: MaterialRack = stations.get_node("MaterialRack")
	var forge: ForgeStation = stations.get_node("ForgeStation")
	var stand: TestStand = stations.get_node("TestStand")
	for order in _orders_for_all_recipes():
		GameState.active_order = order
		var money := GameState.money
		_use_rack(rack, player)
		var item := player.carried
		var metal := item.recipe.metal_type
		item.temperature = 1000.0
		_forge_all(item)
		item.temperature = 850.0
		var is_water := metal.quench_medium == MetalData.QuenchMedium.WATER
		var barrel: Station = stations.get_node("QuenchWater" if is_water else "QuenchOil")
		barrel.interact(player)
		item.advance(10.0)
		barrel.interact(player)
		_check(player.carried == item and not item.needs_quench(), "%s: закалка в бочке" % order.id)
		_check(item.is_quenched == metal.is_hardenable, "%s: калят только то, что калится" % order.id)
		if item.recipe.needs_tempering:
			forge.interact(player)
			forge.advance(0.0)
			while item.temperature < 300.0:
				item.advance(0.02)
			forge.interact(player)
			_check(item.is_tempered, "отпуск в горне")
			item.temperature = 100.0

		item.temperature = 20.0
		if item.recipe.needs_polish:
			_check(not item.get_assembly_blocker().is_empty(), "%s: сначала полировка" % order.id)
			_polish_on_wheel(player, stations)
		var bench: WorkbenchStation = stations.get_node("WorkbenchStation")
		bench.drift_strength = 0.0
		bench.interact(player)
		for part in item.recipe.assembly_parts:
			bench.aim = Vector2(part.target.x, part.target.z)
			bench.fit_part()
		_check(item.is_assembled == not item.recipe.assembly_parts.is_empty(), "%s: сборка" % order.id)
		bench.interact(player)

		if item.recipe.is_jewelry():
			_check(not item.get_test_blocker().is_empty(), "%s: украшение не бьют" % order.id)
		else:
			shop.interact(player)
			_check(player.carried == item, "непроверенное не принимают")
			stand.interact(player)
			for i in Workpiece.TEST_HITS:
				stand.test(player)
				await get_tree().create_timer(0.55).timeout
		_check(item.is_tested, "%s: проверено на стенде" % order.id)
		if stand.workpiece:
			stand.interact(player)
		_check(player.carried == item, "изделие в руках после стенда")
		if order.recipe.trial != CraftRecipe.Trial.NONE:
			await _test_bout(player, stand)
		_check(GameState.certified.has(order.recipe.id) != order.recipe.is_jewelry(), "%s: образец принят" % order.id)

		var scores := item.stage_scores.duplicate()
		for stage: String in item.stage_scores:
			item.stage_scores[stage] = 0.0
		shop.interact(player)
		_check(player.carried == item and GameState.money == money, "низкое качество не принимают")
		item.stage_scores = scores
		shop.interact(player)
		_check(player.carried == null, "%s: заказ сдан" % order.id)
		_check(GameState.pickups.size() == 1 and GameState.money == money, "%s: ждёт заказчика" % order.id)
		GameState.collect(GameState.pickups[0])
		_check(GameState.money == money + roundi(order.reward * 1.25) + roundi(order.reward * 0.2), "оплата с доплатой за качество и срок")
		_check(GameState.active_order == null, "заказ закрыт")


## Боевая проверка: без неё нет партии, проигрыш можно переиграть.
func _test_bout(player: Player, stand: TestStand) -> void:
	var item := player.carried
	var recipe := item.recipe
	var id := recipe.id
	_check(not GameState.certified.has(id), "%s: одного стенда мало" % id)
	stand.interact(player)
	var bout := _get_bout()
	_check(bout != null and player.process_mode == PROCESS_MODE_DISABLED, "%s: бой начался" % id)
	bout.fighter.armor = 0.0
	bout.fighter.receive_hit(1000, bout._partners[0])
	_check(bout.is_over and not bout.fighter.is_physics_processing(), "%s: сбили с ног" % id)
	await bout.finished
	_check(not GameState.certified.has(id), "%s: проигрыш не засчитан" % id)
	_check(player.carried == item and player.process_mode == PROCESS_MODE_INHERIT, "вещь цела")
	await get_tree().process_frame

	stand.interact(player)
	bout = _get_bout()
	var hero := bout.fighter
	if recipe.trial == CraftRecipe.Trial.SHIELD:
		for i in Bout.BLOCKS_NEEDED:
			hero.is_blocking = true
			hero._block_time = 0.0
			bout._partners[0].global_position = hero.global_position + Vector3(0, 0, 1.5)
			hero.receive_hit(10, bout._partners[0])
	else:
		if recipe.trial == CraftRecipe.Trial.WEAPON:
			_check(hero.weapon == recipe, "%s: бьёмся своей вещью" % id)
		else:
			hero.receive_hit(10, bout._partners[0])
			_check(hero.health > 90.0, "шлем гасит удар")
		while not bout.is_over:
			for partner in bout._partners:
				partner.take_hit(1000, 1.0, hero.global_position)
			await get_tree().process_frame
	_check(bout.is_over, "%s: бой выигран" % id)
	await bout.finished
	_check(GameState.certified.has(id), "%s: бой открыл партию" % id)
	_check(Music.get_current_track() != load("res://assets/music/battle.ogg"), "музыка вернулась")
	await get_tree().process_frame

	GameState.certified.erase(id)
	stand.interact(player)
	_get_bout().skip()
	_check(
		GameState.certified.has(id) == (item.get_quality() >= Bout.SKIP_QUALITY), "%s: пропуск боя" % id
	)
	await get_tree().process_frame


func _get_bout() -> Bout:
	return get_tree().get_first_node_in_group("sortie") as Bout


## По заказу на каждый рецепт: три начальных и новые.
func _orders_for_all_recipes() -> Array[OrderData]:
	var orders: Array[OrderData] = []
	for recipe in GameState.RECIPES:
		var order := OrderGenerator.new().generate([recipe], 0, [])
		order.wish = {}
		_check(order.reward > 0 and order.required_quality <= 90.0, "заказ на %s" % recipe.id)
		orders.append(order)
	return orders


## Партии, продажа с витрины, смена дня, окно прилавка.
func _test_shop(player: Player, stations: Node) -> void:
	var recipe := GameState.RECIPES[0]
	_check(GameState.certified.has(recipe.id), "испытанное изделие стало образцом")
	GameState.money = 1000
	GameState.buy_batch(recipe)
	_check(not GameState.stock.has(recipe.id) and GameState.jobs.has(recipe.id), "партию ещё куют")
	_check(not GameState.can_buy_batch(recipe), "вторую такую же не заказать")
	_check(GameState.money == 1000 - GameState.get_batch_cost(recipe), "партия оплачена")
	GameState.start_next_day()
	_check(GameState.stock[recipe.id] == GameState.BATCH_SIZE and GameState.jobs.is_empty(), "утром партия на полке")
	var shelf: GoodsShelf = stations.get_node("GoodsShelf")
	_check(shelf._goods[recipe.id].size() == GameState.BATCH_SIZE, "все пять видны")
	GameState.advance_shop(60.0)
	_check(GameState.stock[recipe.id] == GameState.BATCH_SIZE, "закрытая лавка не торгует")
	GameState.shop_open = true
	var send_buyer := GameState.send_buyer
	GameState.send_buyer = Callable()
	for i in GameState.BATCH_SIZE:
		GameState.advance_shop(GameState.SELL_INTERVAL)
	_check(shelf._goods.is_empty(), "полка опустела")
	_check(GameState.stock.is_empty() and GameState.money > 1000, "партия распродана с прибылью")
	GameState.send_buyer = send_buyer

	GameState.reputation = 0
	_check(GameState.get_unlocked_recipes().size() == 3, "без репутации три рецепта")
	GameState.reputation = 11
	GameState.start_next_day()
	_check(GameState.board.size() == GameState.BOARD_SIZE and not GameState.shop_open, "новый день")
	_check(GameState.get_unlocked_recipes().size() == GameState.RECIPES.size() - 1, "все рецепты открыты")

	stations.get_node("ShopCounter").interact(player)
	var panel: ShopPanel = get_tree().get_first_node_in_group("shop_panel")
	_check(panel.visible and get_tree().paused, "окно прилавка открыто, игра на паузе")
	var papers := panel._orders.get_children()
	_check(papers.size() == GameState.board.size(), "на доске по листу на заказ")
	for paper: OrderPaper in papers:
		_check(paper.find_children("*", "Button", true, false).size() == 1, "заказ можно взять")
	for i in ShopPanel.TABS.size():
		panel._on_tab(i)
		_check(panel._pages[i].visible, "вкладка %s" % ShopPanel.TABS[i])
	panel._on_tab(0)
	(panel._orders.get_child(1).find_children("*", "Button", true, false)[0] as Button).pressed.emit()
	_check(GameState.active_order == GameState.board[1] and not panel.visible, "лист взят с доски")
	GameState.active_order = null
	_check(not get_tree().paused, "игра продолжается")


## Распорядок, укрытие от непогоды, покупатель, зрители, приход и уход гостя.
## Меню: пункты, страницы, вопрос перед потерей прогресса, настройки.
func _test_destruction(world: Node, player: Player) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	# Подкова изогнута: плоскость скола режет её в двух местах сразу.
	var shoe: CraftRecipe = load("res://data/recipes/horseshoe.tres")
	var done := PackedFloat32Array()
	done.resize(shoe.hit_zones_count)
	done.fill(1.0)
	for mesh: Mesh in [BoxMesh.new(), ForgeMeshBuilder.new().build(shoe.shape, done)]:
		var pieces := Fracture.shatter(mesh, 9, rng)
		var total := 0.0
		for piece in pieces:
			total += piece.volume
		_check(pieces.size() >= 5, "раскололось на %d кусков" % pieces.size())
		_check(absf(total / Fracture.get_volume(mesh) - 1.0) < 0.01, "объём кусков равен целому")

	for breakable_name: String in ["Pot", "Crate"]:
		var thing: Breakable = world.get_node("Stations/" + breakable_name)
		_check(thing.get_prompt(player) == "[ЛКМ] Разбить", "%s: подсказка" % breakable_name)
		thing.hit_from(thing.global_position + Vector3(0, 0, 9), Vector3.FORWARD, 2.0)
		_check(not thing.is_broken, "%s: издалека не достать" % breakable_name)
		thing.hit_from(thing.global_position + Vector3(0, 0, 1), Vector3.FORWARD, 2.0)
		_check(thing.is_broken and thing.get_prompt(player).is_empty(), "%s: разбит" % breakable_name)
		_check(get_tree().get_node_count_in_group("debris") > 8, "%s: осколки" % breakable_name)
		if thing.kind == Breakable.Kind.CRATE:
			await _test_loose(world, player, thing)
		thing.restore()
		_check(not thing.is_broken, "%s: наутро цел" % breakable_name)
	for i in 90:
		await get_tree().physics_frame
	for body: Debris in get_tree().get_nodes_in_group("debris"):
		_check(body.global_position.y > -0.1, "осколок лежит на земле")
		body.queue_free()


## Яблоки из ящика лежат на земле, ведро откатывается от ноги, горы стоят вдалеке.
func _test_loose(world: Node, player: Player, crate: Breakable) -> void:
	_check(ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics", "физику считает Jolt")
	for i in 150:
		await get_tree().physics_frame
	var apples := crate._apples
	_check(apples.size() == Breakable.APPLES, "из ящика высыпались яблоки")
	for apple in apples:
		_check(absf(apple.global_position.y - 0.037) < 0.45 and apple.linear_velocity.length() < 1.5, "яблоко улеглось")
	var bucket: LooseProp = world.get_node("Stations/LooseBucket")
	var place := bucket.global_position
	_check(absf(place.y - 0.135) < 0.02, "ведро стоит на земле")
	var rest := player.global_position
	player.global_position = place + Vector3(0, -0.1, 0.8)
	player.rotation.y = 0.0
	Input.action_press("move_forward")
	for i in 25:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	_check(bucket.global_position.distance_to(place) > 0.15, "ведро отлетает от ноги")
	player.global_position = rest
	bucket._go_home()
	var landscape: Landscape = world.get_node("Landscape")
	_check(landscape.get_ground(Vector2(0, 10)) < 0.0 and landscape.get_ground(Vector2(-300, -300)) > 15.0, "двор ровный, вдали горы")
	_check(landscape.get_child_count() == 64, "рельеф запечён")


func _test_menus(world: Node) -> void:
	var menu: MainMenu = world.get_node("MainMenu")
	var items := menu.get_node("Column/Items")
	var pages: MenuPages = menu.get_node("Pages")
	var requests: Array[String] = []
	menu.new_game_requested.connect(func() -> void: requests.append("new"))
	GameState.day = 4
	menu.open()
	_check(menu.visible and not get_tree().paused, "главное меню не останавливает мир")
	_check(items.get_node("Continue").visible, "с прогрессом можно продолжить")
	items.get_node("NewGame").pressed.emit()
	_check(pages.is_open() and requests.is_empty(), "новая игра сначала спрашивает")
	pages.close()
	_check(requests.is_empty(), "отмена ничего не стирает")
	items.get_node("NewGame").pressed.emit()
	pages.get_node("Margin/Rows/Footer/Yes").pressed.emit()
	_check(requests == (["new"] as Array[String]), "подтверждение начинает новую игру")
	menu.hide_modal()
	GameState.day = 1

	var pause: PauseMenu = world.get_node("PauseMenu")
	pause.open()
	_check(pause.visible and get_tree().paused, "пауза останавливает игру")
	pause.get_node("Column/Items/Settings").pressed.emit()
	_check(pause.get_node("Pages").is_open(), "настройки открываются из паузы")
	pause.close()
	_check(not pause.visible and not get_tree().paused, "пауза закрыта")

	GameState.invert_mouse = true
	_check(GameState.scale_look(Vector2.ONE).y < 0.0, "мышь переворачивается")
	GameState.invert_mouse = false
	GameState.fov = 90.0
	_check((world.get_node("Player/Camera") as Camera3D).fov == 90.0, "угол обзора меняет камеру")
	GameState.fov = 75.0


## У каждого настроения свой вид неба, и все его параметры объявлены в проекте.
func _test_sky(world: Node) -> void:
	var atmosphere: AtmosphereManager = world.get_node("AtmosphereManager")
	var before := atmosphere.current_preset
	for file: String in ["day", "alarm_evening", "night", "siege", "sortie", "starfall"]:
		var preset: AtmospherePreset = load("res://data/atmosphere/%s.tres" % file)
		# Предыдущая смена настроения могла не закончиться: начинаем заново.
		atmosphere.current_preset = null
		atmosphere.apply_preset(preset, 0.0)
		_check(atmosphere._look["wetness"] == (1.0 if preset.rain else 0.0), "%s: дождь мочит землю" % file)
		_check(atmosphere._look["moon"] == preset.moon, "%s: солнце или луна" % file)
	for parameter: String in atmosphere._look:
		if parameter != "cloud_speed":
			_check(ProjectSettings.has_setting("shader_globals/" + parameter), "%s объявлен" % parameter)
	atmosphere.apply_preset(before, 0.0)
	atmosphere._update_preset()


func _test_village(world: Node, player: Player) -> void:
	var village: Village = world.get_node("Village")
	var atmosphere: AtmosphereManager = world.get_node("AtmosphereManager")
	var rest := player.global_position
	player.global_position = Vector3(-3, 0.1, 0)
	GameState.active_order = null
	for villager in village.villagers:
		for stop in villager.data.routine:
			var target := villager.get_home() if stop.place == "home" else stop.place
			_check(
				not VillageMap.find_path("counter", target).is_empty(),
				"%s: есть путь к %s" % [villager.data.name, target]
			)
		var said := [villager.data.calm, villager.data.alarmed, villager.data.peaceful]
		if villager.data.first_chapter >= 6:
			said = [villager.data.outcast, villager.data.peaceful]
		for lines: PackedStringArray in said:
			_check(not lines.is_empty(), "%s: есть что сказать" % villager.data.name)
	var guest := village.villagers.filter(func(v: Villager) -> bool: return v.duty == Villager.Duty.AWAY)
	var away := guest.map(func(v: Villager) -> String: return v.data.name)
	_check(away == ["Тихон", "Радим"], "гость главы не двоится, Радим ещё не пришёл")
	_check(village.villagers.filter(func(v: Villager) -> bool: return v.visible).size() >= 5, "на улице люди")

	GameState.stock = {GameState.RECIPES[0].id: 1}
	GameState.shop_open = true
	var money := GameState.money
	GameState.advance_shop(GameState.SELL_INTERVAL)
	_check(GameState.money == money, "покупатель ещё идёт")
	_live_village(village, 45.0)
	_check(GameState.stock.is_empty() and GameState.money > money, "покупатель дошёл и заплатил")
	GameState.money = 1000
	GameState.buy_batch(GameState.RECIPES[0])
	_live_village(village, 40.0)
	var savva := _find_villager(village, "Савва")
	_check(savva.is_hammering() and village._workshop.is_hot, "Савва куёт партию во дворе")
	GameState.jobs = {}
	GameState.stock_changed.emit()
	_live_village(village, 1.0)
	_check(savva.duty == Villager.Duty.ROUTINE and not village._workshop.is_hot, "докует и идёт по делам")

	atmosphere.override_preset = load("res://data/atmosphere/siege.tres")
	_live_village(village, 45.0)
	var outside := village.villagers.filter(func(v: Villager) -> bool: return v.visible)
	_check(outside.size() == 1 and outside[0].data.is_watchman, "в осаду на улице только страж")
	atmosphere.override_preset = null
	village.start_bout()
	for villager in village.villagers:
		_check(
			villager.duty == Villager.Duty.AWAY or villager.global_position.distance_to(Village.RING_CENTER) > 5.0,
			"зрители стоят вне круга"
		)
	village.finish_bout()

	var visitor: Visitor = world.get_node("Stations/Visitor")
	var post := visitor.global_position
	visitor.arrive()
	_check(visitor.global_position.distance_to(post) > 3.0, "гость приходит с улицы")
	for i in 120:
		visitor._process(0.05)
	_check(visitor.global_position.distance_to(post) < 0.1 and not visitor.is_walking(), "гость у входа")
	Story.order_done = true
	for i in 1800:
		visitor._process(0.05)
	_check(visitor.is_leaving() and not visitor.visible, "с готовым заказом гость уходит домой")
	Story.order_done = false
	Story.changed.emit()
	_check(visitor.visible and visitor.global_position == post, "гость на месте")
	player.global_position = rest


## Все поручения от просьбы до благодарности, отказ, доска, сохранение.
func _test_errands(world: Node, player: Player, stations: Node) -> void:
	var village: Village = world.get_node("Village")
	var panel: StoryPanel = world.get_node("StoryPanel")
	var items := village.get_node("ErrandItems")
	var chapter := Story.index
	GameState.active_order = null
	_check(Errands.get_offer("Гордей") == null, "в первой главе Гордей ещё не просит")
	for errand in Errands.ALL:
		Story.index = maxi(2, errand.first_chapter)
		var giver := _find_villager(village, errand.giver)
		var receiver := _find_villager(village, errand.get_receiver())
		_check(giver != null and receiver != null, "%s: есть кому просить и брать" % errand.id)
		giver.interact(player)
		_finish_talk(panel, false)
		_check(not Errands.active.has(errand.id), "%s: можно отказаться" % errand.id)
		giver.interact(player)
		_finish_talk(panel, true)
		_check(Errands.active.has(errand.id), "%s: поручение взято" % errand.id)
		_check(Errands.get_summary().begins_with(errand.giver), "%s: дело записано" % errand.id)
		match errand.kind:
			ErrandData.Kind.FIND:
				var lying := items.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
				_check(lying.size() == errand.spots.size(), "%s: вещи лежат" % errand.id)
				var file := ConfigFile.new()
				Errands.pick_up(errand, 0)
				Errands.write_save(file)
				var copy := ConfigFile.new()
				copy.parse(file.encode_to_text())
				Errands.read_save(copy)
				_check(Errands.get_found(errand) == [0], "%s: находка пережила сохранение" % errand.id)
				for item: ErrandItem in items.get_children():
					if not item.is_queued_for_deletion():
						item.interact(player)
			ErrandData.Kind.FORGE:
				var order := Errands.get_order(errand)
				_check(GameState.active_order == order and order in GameState.board, "%s: на доске" % errand.id)
				GameState.start_next_day()
				_check(GameState.board.size() == GameState.BOARD_SIZE + 1 and GameState.board.count(order) == 1, "поручение остаётся наутро")
				_use_rack(stations.get_node("MaterialRack"), player)
				var item := player.carried
				receiver.interact(player)
				_finish_talk(panel, true)
				_check(player.carried == item and Errands.active.has(errand.id), "непроверенное не берут")
				item.is_tested = true
				for stage: String in Workpiece.STAGE_WEIGHTS:
					item.stage_scores[stage] = 95.0
				stations.get_node("ShopCounter").interact(player)
				_check(player.carried == item, "поручение не сдать на прилавке")
		_check(receiver.get_prompt(player).begins_with("[E] Отдать"), "%s: можно отдать" % errand.id)
		var money := GameState.money
		var reputation := GameState.reputation
		receiver.interact(player)
		_check(panel.visible, "%s: благодарят" % errand.id)
		_finish_talk(panel, true)
		_check(Errands.is_done(errand.id) and not Errands.active.has(errand.id), "%s: сделано" % errand.id)
		_check(player.carried == null and GameState.active_order == null, "%s: руки свободны" % errand.id)
		_check(GameState.money == money + errand.reward and GameState.reputation == reputation + errand.reputation, "%s: награда" % errand.id)
		_check(Errands.get_offer(errand.giver) != errand, "%s: второй раз не просят" % errand.id)
	_check(_find_villager(village, "Ждан")._has_new_headwear, "Ждан в новом шлеме")
	_check(not _find_villager(village, "Радим")._is_outcast, "за Радима поручились")
	_test_radim(village, player, panel)
	Errands.reset()
	_check(not _find_villager(village, "Ждан")._has_new_headwear, "новая игра — старый шлем")
	Story.index = chapter
	Story.order_done = false
	GameState._fill_board()


## Радим: до седьмой главы его нет, потом ждёт у дороги, а после залога живёт как все.
func _test_radim(village: Village, player: Player, panel: StoryPanel) -> void:
	var radim := _find_villager(village, "Радим")
	var camp: Node3D = village.get_node("RadimCamp")
	_check(Story.get_epilogue().contains("Радим"), "Радим попадает в эпилог")
	Errands.reset()
	Story.index = 5
	Story.changed.emit()
	_check(radim.duty == Villager.Duty.AWAY and not radim.visible and not camp.visible, "до конца осады Радима нет")
	Story.index = 6
	Story.changed.emit()
	_check(radim.duty != Villager.Duty.AWAY and camp.visible, "Радим пришёл и встал у дороги")
	_check(Errands.get_offer("Радим").id == &"pledge", "сначала просит поручиться")
	_live_village(village, 60.0)
	_check(radim.visible and radim.claimed in ["camp", "to_camp"], "ждёт у стоянки, а не гуляет")
	radim.interact(player)
	_finish_talk(panel, true)
	_find_villager(village, "Ждан").interact(player)
	_finish_talk(panel, true)
	_check(Errands.is_done(&"pledge") and not camp.visible, "стоянка убрана")
	_live_village(village, 30.0)
	_check(radim.claimed not in ["camp", "to_camp"], "Радим ходит по деревне")
	_check(Errands.get_offer("Радим").id == &"debt", "потом просит серп")
	radim.interact(player)
	_finish_talk(panel, true)
	var sickle: Workpiece = load("res://scenes/Workpiece.tscn").instantiate()
	sickle.setup(Errands.ALL[-1].recipe)
	player.add_child(sickle)
	_check(Errands.get_expected("Агафья", sickle) != null, "Агафья узнаёт свой серп")
	sickle.finish(60.0)
	player.remove_child(sickle)
	player.carry(sickle)
	_check(player.get_node("Camera/CarrySlot/Fist").visible, "готовую вещь держат за рукоять")
	player.release()
	_check(not player.get_node("Camera/CarrySlot/Fist").visible, "без вещи кулака нет")
	sickle.free()
	var spear: CraftRecipe = load("res://data/recipes/spear.tres")
	_check(WeaponGrip.is_pole(spear) and not WeaponGrip.is_pole(load("res://data/recipes/axe.tres")), "копьё — древковое, топор нет")
	var ahead := WeaponGrip.get_pose(WeaponGrip.POLE_REST) * WeaponGrip.get_item_transform(spear) * Vector3(0.17, 0, 0)
	_check(ahead.z < -1.0, "остриё копья смотрит вперёд")
	var axe_hold := WeaponGrip.get_item_transform(load("res://data/recipes/axe.tres")).basis
	_check((axe_hold * Vector3.RIGHT).z < -0.9, "лезвие топора смотрит от игрока")
	_check(spear.assembly_parts[0].get_joint().x > -0.1, "стык древка — у наконечника")
	Errands.complete(Errands.ALL[-1])


func _find_villager(village: Village, person: String) -> Villager:
	for villager in village.villagers:
		if villager.data.name == person:
			return villager
	return null


func _finish_talk(panel: StoryPanel, accepted: bool) -> void:
	for i in 12:
		if not panel.visible:
			return
		if panel._choices.visible:
			panel.choose(accepted)
		else:
			panel.next()


func _live_village(village: Village, seconds: float) -> void:
	for i in int(seconds / 0.05):
		village._process(0.05)
		for villager in village.villagers:
			villager._process(0.05)
		village._traveler._process(0.05)


## Семь глав до звезды: сцены, выбор, настроение, переход по утрам.
func _test_story(world: Node, player: Player) -> void:
	_test_person_rig()
	var panel: StoryPanel = world.get_node("StoryPanel")
	var visitor: Visitor = world.get_node("Stations/Visitor")
	var atmosphere: AtmosphereManager = world.get_node("AtmosphereManager")
	GameState.active_order = null
	for i in 7:
		var chapter := Story.get_chapter()
		_check(Story.index == i and chapter == Story.CHAPTERS[i], "глава %d" % (i + 1))
		_check(GameState.board[0] == chapter.order, "сюжетный заказ первый на доске")
		var intro := Story.take_intro()
		_check(not intro.is_empty() and Story.take_intro().is_empty(), "сцена показывается один раз")
		if chapter.holds_time:
			_check(atmosphere.current_preset == chapter.order.atmosphere, "настроение главы")
		elif not chapter.sky.is_empty():
			_check(atmosphere.current_preset == chapter.sky[0], "утро главы")
		visitor.interact(player)
		_check(panel.visible and visitor.visible, "гость разговаривает")
		if i == 0:
			await _test_visitor_speech(visitor, player)
		_click_through(panel)
		GameState.start_next_day()
		_check(Story.index == i, "без сданного заказа глава не меняется")

		GameState.active_order = chapter.order
		var night := Clock.hour
		GameState.complete_order(95.0)
		_check(panel.visible and Story.order_done, "развязка")
		_click_through(panel)
		if chapter.holds_time:
			_check(night == 0.5 and Clock.hour == Clock.MORNING, "ночь кончилась к приходу Руты")
			_check(not visitor.visible, "ночной гость ушёл до рассвета")
		if chapter.has_sortie:
			_test_sortie(world, player, panel)
		_check(not panel.visible and not get_tree().paused, "сцена закрыта")
		_check(Story.get_mood() == null, "после сдачи мир успокаивается")
		GameState.start_next_day()
	_check(Story.flags == {&"told_ruta": false, &"sortie_all_back": true}, "выбор запомнен")
	_check(Story.get_average_quality() == 95.0, "качество сюжетных заказов")

	var chapter_five := Story.CHAPTERS[4]
	var silent := Story.filter_pages(chapter_five.intro)
	Story.flags[&"told_ruta"] = true
	var told := Story.filter_pages(chapter_five.intro)
	_check(silent.size() == told.size() and silent != told, "выбор меняет реплики")
	var epilogue := Story.get_epilogue()
	Story.flags[&"told_ruta"] = false
	_check(epilogue != Story.get_epilogue(), "выбор меняет эпилог")

	var file := ConfigFile.new()
	Story.write_save(file)
	Story.reset()
	Story.read_save(file)
	_check(Story.index == 7 and Story.flags.has(&"told_ruta"), "кампания сохраняется")


## Треки идут по очереди с паузами, петли не кончаются.
func _test_music() -> void:
	var before: Array[AudioStream] = Music._tracks
	var day: AtmospherePreset = load("res://data/atmosphere/day.tres")
	Music.play([] as Array[AudioStream])
	Music.play(day.music)
	_check(Music.get_current_track() == day.music[0], "первый трек дня")
	Music._process(day.music[0].get_length() + 0.1)
	_check(Music.get_current_track() == null, "между треками тишина")
	Music._process(Music.GAP_MAX + 0.1)
	_check(Music.get_current_track() == day.music[1], "потом второй трек")
	for id: String in ["siege", "sortie"]:
		var preset: AtmospherePreset = load("res://data/atmosphere/%s.tres" % id)
		Music.play(preset.music)
		Music._process(600.0)
		_check(Music.get_current_track() == preset.music[0], "петля %s не кончается" % id)
	Music.play(before)


## Пока текст печатается, гость двигает челюстью, а игрок поворачивается к нему.
func _test_visitor_speech(visitor: Visitor, player: Player) -> void:
	var skeleton: Skeleton3D = visitor.find_children("*", "Skeleton3D", true, false)[0]
	for candidate: Skeleton3D in visitor.get_node("Figure/Body").find_children("*", "Skeleton3D", true, false):
		skeleton = candidate
	var jaw := skeleton.find_bone("Jaw")
	var widest := 0.0
	for i in 60:
		await get_tree().process_frame
		widest = maxf(widest, skeleton.get_bone_pose_rotation(jaw).get_angle())
	_check(widest > 0.03, "гость двигает челюстью")
	var line := visitor.global_position - player.global_position
	var facing := Vector2(line.x, line.z).normalized().dot(
		Vector2(-player.global_basis.z.x, -player.global_basis.z.z)
	)
	_check(facing > 0.95, "игрок смотрит на собеседника")


## Опорная стопа не скользит, меши разных моделей сидят на одном скелете.
func _test_person_rig() -> void:
	var soldier := (load("res://scenes/sortie/SortieSoldier.tscn") as PackedScene).instantiate() as SortieSoldier
	soldier.setup(SortieSoldier.Kind.RAIDER, null)
	add_child(soldier)
	soldier.set_physics_process(false)
	var rig: PersonRig = soldier.get_node("Figure")
	var skeleton: Skeleton3D = rig.get_node("Body").find_children("*", "Skeleton3D", true, false)[0]
	for mesh: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin:
			_check(mesh.get_node(mesh.skeleton) == skeleton, "общий скелет: %s" % mesh.get_path())
	var speed := 2.5
	rig.velocity = Vector3(0, 0, speed)
	var delta := 1.0 / 60.0
	for i in 90:
		rig.advance(delta)
	var slides := PackedFloat32Array()
	var highest := 0.0
	for i in 120:
		var before := [rig.get_foot(0), rig.get_foot(1)]
		rig.advance(delta)
		var slowest := INF
		for side in 2:
			var step: Vector3 = (rig.get_foot(side) - before[side]) / delta
			slowest = minf(slowest, absf(step.z + speed))
			highest = maxf(highest, rig.get_foot(side).y)
		slides.append(slowest)
	slides.sort()
	_check(slides[60] < 0.5, "опорная нога не скользит: %.2f м/с" % slides[60])
	_check(highest > 0.15 and highest < 0.5, "ноги поднимаются: %.2f" % highest)
	soldier.free()


## Вылазка: правила боя, поджог, потери, возвращение в кузницу.
func _test_sortie(world: Node, player: Player, panel: StoryPanel) -> void:
	var sortie: Sortie = get_tree().get_first_node_in_group("sortie")
	_check(sortie != null and Story.is_sortie_pending(), "вылазка началась")
	_check(player.process_mode == PROCESS_MODE_DISABLED, "кузница ждёт")
	var fighter := sortie.fighter
	_check(is_equal_approx(fighter.sword_quality, 0.95), "меч тот самый")
	var fresh := fighter.get_damage(1.0)
	fighter.sword_quality = 0.6
	_check(fighter.get_damage(1.0) < fresh, "плохой меч рубит слабее")
	fighter.sword_quality = 0.95

	var enemies: Array[Node] = get_tree().get_nodes_in_group("sortie_enemies")
	var bearer: SortieSoldier
	var pinned: SortieSoldier
	for enemy: SortieSoldier in enemies:
		if enemy.kind == SortieSoldier.Kind.SHIELDBEARER:
			bearer = enemy
		if enemy.duel:
			pinned = enemy.duel
	var front := bearer.global_position + Vector3(0, 0, 1)
	_check(bearer.take_hit(20, 0.5, front) == SortieSoldier.HitResult.BLOCKED, "щит держит")
	_check(bearer.take_hit(20, 1.0, front) == SortieSoldier.HitResult.HURT, "полный замах пробивает")
	_check(bearer.state == SortieSoldier.State.STAGGER, "щитоносец открылся")

	# Герой смотрит на +Z: ставим врага перед ним.
	bearer.global_position = fighter.global_position + Vector3(0, 0, 1.5)
	fighter.is_blocking = true
	bearer.state = SortieSoldier.State.WINDUP
	fighter.receive_hit(30, bearer)
	_check(fighter.health == 100.0 and fighter.guard == 100.0, "парирование бесплатно")
	_check(bearer.state == SortieSoldier.State.STAGGER, "парирование сбивает врага")
	fighter._block_time = 1.0
	fighter.receive_hit(30, bearer)
	_check(fighter.health == 100.0 and fighter.guard < 100.0, "щит принял удар")
	fighter.is_blocking = false
	fighter.receive_hit(30, bearer)
	_check(fighter.health == 70.0, "без щита больно")
	fighter.receive_hit(100, bearer)
	_check(sortie.fallen == 1 and fighter.health > 0.0, "Руту закрыл боец")

	var foe := pinned.duel
	foe.take_hit(1000, 1.0, front)
	_check(foe.is_down() and not pinned.is_pinned(), "прижатый спасён")
	var wagon: SortieWagon = sortie.get_node("Wagon")
	_check(sortie.is_guarded(wagon), "телега под охраной")
	for enemy: SortieSoldier in enemies:
		enemy.take_hit(1000, 1.0, front)
	_check(not sortie.is_guarded(wagon), "охрана разбита")
	_check(wagon.advance_burn(2.0) and wagon.is_burning, "телега горит")

	var money := GameState.money
	sortie.skip()
	_check(not Story.is_sortie_pending() and panel.visible, "развязка после вылазки")
	_check(GameState.money == money + 100, "награда за бой без потерь")
	_check(player.process_mode == PROCESS_MODE_INHERIT, "кузница снова работает")
	_click_through(panel)

	var pages := Story.finish_sortie(2)
	_check(pages[-1].text.contains("семеро"), "потери названы")
	Story.flags[&"sortie_all_back"] = true


## Листает сцену до конца; на вопрос отвечает отказом.
func _click_through(panel: StoryPanel) -> void:
	for i in 40:
		if not panel.visible:
			return
		if (panel.get_node("Box/Margin/Rows/Choices") as Control).visible:
			panel.choose(false)
		else:
			panel.next()


## Легендарный клинок: открытие, один слиток, порог качества, место на стене.
func _test_legend(player: Player, stations: Node) -> void:
	var legend := GameState.LEGEND_ORDER
	var rack: MaterialRack = stations.get_node("MaterialRack")
	var stand: TestStand = stations.get_node("TestStand")
	var hooks: LegendStand = stations.get_node("LegendStand")
	_check(legend in GameState.board, "легендарный заказ на доске")
	GameState.active_order = legend
	GameState.start_next_day()
	_check(GameState.board.count(legend) == 1 and GameState.board.size() == 3, "он остаётся до конца")

	_use_rack(rack, player)
	var item := player.carried
	stations.get_node("QuenchOil").interact(player)
	_use_rack(rack, player)
	_check(player.carried == null, "второй слиток не выдают")
	stations.get_node("QuenchOil").interact(player)
	_check(GameState.legend_attempts == 1, "попытка посчитана")

	item.temperature = 1060.0
	_forge_all(item)
	_check(_quench(item, 855.0, MetalData.QuenchMedium.OIL), "закалка звёздной стали")
	item.set_forge_temperature(800.0)
	while item.temperature < 290.0:
		item.advance(0.02)
	item.set_forge_temperature(0.0)
	item.temperature = 100.0
	for part in item.recipe.assembly_parts:
		item.place_part(part.target)
	hooks.interact(player)
	_check(player.carried == item, "неиспытанный клинок на стену не вешают")

	var forging: float = item.stage_scores["forging"]
	item.stage_scores["forging"] = 60.0
	for i in Workpiece.TEST_HITS:
		stand.test(player)
		await get_tree().create_timer(0.55).timeout
	_check(not item.is_tested and not item.is_scrap(), "посредственный клинок руны не принимают")
	item.stage_scores["forging"] = forging
	stand.test(player)
	await get_tree().create_timer(0.55).timeout
	_check(item.is_tested, "руны загораются")
	stations.get_node("ShopCounter").interact(player)
	_check(player.carried == item and not GameState.certified.has(item.recipe.id), "продать нельзя")

	hooks.interact(player)
	_check(hooks.workpiece == item and player.carried == null, "клинок на стене")
	_check(GameState.legend_quality >= 90.0 and legend not in GameState.board, "легенда завершена")
	await get_tree().create_timer(LegendStand.PANEL_DELAY + 0.2).timeout
	var panel: LegendPanel = get_tree().get_first_node_in_group("legend_panel")
	_check(panel.visible, "финальное окно")
	panel.close()
	hooks.interact(player)
	_check(hooks.workpiece == item, "снять клинок нельзя")
	GameState.start_next_day()
	_check(GameState.board.size() == 3, "второго заказа не бывает")

	var copy := (load("res://scenes/stations/LegendStand.tscn") as PackedScene).instantiate() as LegendStand
	add_child(copy)
	_check(copy.workpiece != null and copy.workpiece.is_assembled, "после загрузки клинок на месте")
	copy.free()


func _forged(recipe: CraftRecipe) -> Workpiece:
	var item := (load("res://scenes/Workpiece.tscn") as PackedScene).instantiate() as Workpiece
	item.setup(recipe)
	add_child(item)
	item.temperature = 1000.0
	_forge_all(item)
	return item


func _forge_all(item: Workpiece) -> void:
	for zone in item.zones.size():
		while not item.is_zone_done(zone):
			_strike_well(item, zone)


func _quench(item: Workpiece, temperature: float, medium: MetalData.QuenchMedium) -> bool:
	item.temperature = temperature
	item.begin_quench(medium)
	item.advance(10.0)
	item.end_quench()
	return item.is_quenched


func _simulate(forge: ForgeStation, item: Workpiece, seconds: float) -> void:
	for i in int(round(seconds * 20.0)):
		forge.advance(0.05)
		item.advance(0.05)


func _click(anvil: AnvilStation, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	# Напрямую в станцию: headless-режим не умеет захватывать курсор.
	anvil.focus_input(event)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", label)


## Стеллаж открывает эскиз, если у вещи есть что выбрать; здесь его сразу подтверждают.
func _use_rack(rack: MaterialRack, player: Player) -> void:
	rack.interact(player)
	var panel: DesignPanel = get_tree().get_first_node_in_group("design_panel")
	if panel.visible:
		panel.confirm()


## Удар, которого просит приём: верная сила и верный жар.
func _strike_well(item: Workpiece, zone: int) -> void:
	var recipe := item.recipe
	var technique := recipe.get_technique(zone)
	var window: Vector2 = CraftRecipe.POWER_WINDOWS[technique]
	var needed := (1.0 - item.zones[zone]) / Workpiece.GAIN_PER_HIT
	item.temperature = (recipe.get_optimal_temp_min() + recipe.get_optimal_temp_max()) * 0.5
	if technique == CraftRecipe.Technique.WELD:
		item.temperature = recipe.get_weld_temp()
	item.strike(item.get_zone_point(zone), clampf(needed, window.x, window.y))


func _polish_on_wheel(player: Player, stations: Node) -> void:
	var wheel: GrindstoneStation = stations.get_node("Grindstone")
	wheel.interact(player)
	wheel.set_process(false)
	var item := wheel.workpiece
	for spot in Workpiece.POLISH_SPOTS:
		wheel.set_spot((spot + 0.5) / Workpiece.POLISH_SPOTS)
		wheel.set_pressing(true)
		for i in 100:
			if item.polish[spot] >= 1.0:
				break
			wheel.advance(0.02)
	_check(item.stage_scores.get("polishing", 0.0) > 90.0, "%s: полировка без лишнего" % item.recipe.id)
	wheel.set_process(true)
	wheel.interact(player)
	_check(player.carried == item, "вещь снята с круга")


## Приёмы: вытяжка любит средний удар, пробивка полный, сварка белый жар.
func _test_techniques() -> void:
	var axe := GameState.get_recipe(&"axe")
	for recipe in GameState.RECIPES:
		_check(recipe.techniques.is_empty() or recipe.techniques.size() == recipe.hit_zones_count, "%s: приём на каждую зону" % recipe.id)
	var gains := {}
	for power: float in [0.3, 1.0]:
		var item := (load("res://scenes/Workpiece.tscn") as PackedScene).instantiate() as Workpiece
		item.setup(axe)
		add_child(item)
		for zone in 3:
			item.temperature = axe.get_weld_temp()
			item.strike(item.get_zone_point(zone), power)
			gains["%d %.1f" % [zone, power]] = item.zones[zone]
		if power == 1.0:
			item.zones[2] = 0.0
			item.temperature = axe.get_optimal_temp_min()
			item.strike(item.get_zone_point(2), power)
			_check(item.zones[2] < gains["2 1.0"] * 0.5, "без белого жара шов не схватывается")
		item.free()
	_check(gains["0 1.0"] > gains["0 0.3"] * 1.5, "пробивают полным ударом")
	_check(gains["1 0.3"] > gains["1 1.0"] * 1.5, "вытягивают несильным")


## Процент виден: ниже 50 вещь кривая, от 90 безупречная.
func _test_looks() -> void:
	_check(Workpiece.get_flaw(30.0) >= Workpiece.get_flaw(49.0) and Workpiece.get_flaw(49.0) > 0.4, "ниже 50% кривая")
	_check(Workpiece.get_flaw(60.0) > Workpiece.get_flaw(80.0) and Workpiece.get_flaw(80.0) > 0.0, "между ними — постепенно")
	_check(Workpiece.get_flaw(90.0) == 0.0, "от 90% идеальная")
	for recipe in GameState.RECIPES:
		var boxes: Array[AABB] = []
		for quality: float in [95.0, 35.0]:
			var item := (load("res://scenes/Workpiece.tscn") as PackedScene).instantiate() as Workpiece
			item.setup(recipe)
			add_child(item)
			item.finish(quality)
			boxes.append(item.get_bounds())
			_check(item.is_tested and is_finite(item.get_full_bounds().size.length()), "%s: вид при %d%%" % [recipe.id, quality])
			item.free()
		_check(not boxes[0].is_equal_approx(boxes[1]), "%s: кривая вещь отличается от ровной" % recipe.id)


func _test_engraving(player: Player, stations: Node) -> void:
	var bench: WorkbenchStation = stations.get_node("WorkbenchStation")
	var recipe := GameState.get_recipe(&"kitchen_knife")
	var item := (load("res://scenes/Workpiece.tscn") as PackedScene).instantiate() as Workpiece
	item.setup(recipe)
	item.style = {&"engraving": 1}
	player.carry(item)
	item.zones.fill(1.0)
	item.stage_scores["forging"] = 80.0
	item.stage_scores["quenching"] = 80.0
	item.is_quenched = true
	_check(not item.is_engraved(), "узор ещё не вырезан")
	bench.interact(player)
	for part in recipe.assembly_parts:
		item.place_part(part.target)
	bench._clear_held()
	_check(bench._can_engrave(), "собранный нож можно гравировать")
	bench.carve(bench._get_engraving_point(0.0) + Vector3(0, 0, 0.3), 0.1)
	_check(item.engraving_progress == 0.0, "мимо линии резец не режет")
	for i in 400:
		if item.is_engraved():
			break
		bench.carve(bench._get_engraving_point(minf(item.engraving_progress + 0.03, 1.0)), 0.05)
	_check(item.is_engraved() and item.engraving_quality > 0.9, "ровная рука — чистый узор")
	bench.interact(player)
	var order := OrderData.new()
	order.recipe = recipe
	order.reward = 100
	order.wish = {&"engraving": 1}
	_check(GameState.get_payment(order, 70.0, item) >= 143, "за узор и угаданное пожелание доплачивают")
	item.style = {&"engraving": 2}
	_check(GameState.get_payment(order, 70.0, item) < 125, "не тот узор — без доплаты за пожелание")
	player.release().free()


## Руда: жила на день, плавка в окне, перегрев, слитки на стеллаже.
func _test_smelting(player: Player, stations: Node) -> void:
	var vein: OreVein = stations.get_node("OreVein")
	GameState.ore = {}
	GameState.vein_day = 0
	var left := GameState.get_vein_left()
	for i in left * OreVein.HITS_PER_CHUNK + 5:
		vein.chip()
	var mined := 0
	for count: int in GameState.ore.values():
		mined += count
	_check(mined == left and GameState.get_vein_left() == 0, "жила отдаёт %d кусков в день" % left)

	var smelter: SmelterStation = stations.get_node("Smelter")
	var gold: OreData = GameState.ORES[2]
	GameState.ore = {gold.id: 3}
	smelter._ore = gold
	smelter.interact(player)
	_check(smelter.state == SmelterStation.State.MELTING and GameState.ore[gold.id] == 0, "руда загружена")
	smelter.advance(20.0)
	_check(smelter.progress == 0.0, "без мехов золото не плавится")
	for i in 2000:
		if smelter.state == SmelterStation.State.READY:
			break
		smelter.set_pumping(smelter.temperature < (gold.melt_min + gold.melt_max) * 0.5)
		smelter.advance(0.05)
	_check(smelter.state == SmelterStation.State.READY and smelter.purity == 1.0, "плавка в окне — чистый металл")
	var before: int = GameState.metal.get(&"gold", 0)
	smelter.collect()
	_check(GameState.metal[&"gold"] == before + 3 and smelter.state == SmelterStation.State.EMPTY, "три слитка на стеллаже")
	GameState.ore = {gold.id: 3}
	smelter.load_ore(gold)
	for i in 400:
		smelter.set_pumping(smelter.state == SmelterStation.State.MELTING)
		smelter.advance(0.05)
	_check(smelter.purity < 1.0, "перегрев выжигает металл")
	smelter.collect()
	GameState.ore = {}


## Начатая вещь переживает сохранение: форма, жар, детали, место.
func _test_saved_items(world: Node, player: Player, stations: Node) -> void:
	var barrel: Station = stations.get_node("QuenchWater")
	var first := _forged(GameState.get_recipe(&"dagger"))
	first.style = {&"form": 1, &"grip": 1}
	first.is_quenched = true
	first.is_tempered = true
	first.temperature = 20.0
	for part in first.recipe.assembly_parts:
		first.place_part(part.target + Vector3(0, 0, 0.004))
	remove_child(first)
	player.carry(first)
	var second := _forged(GameState.get_recipe(&"horseshoe"))
	second.zones[1] = 0.4
	second.temperature = 20.0
	remove_child(second)
	barrel.place(second)
	var file := ConfigFile.new()
	file.set_value("progress", "items", GameState._collect_items())
	var copy := ConfigFile.new()
	_check(copy.parse(file.encode_to_text()) == OK, "состояние записывается в файл")
	var quality := first.get_quality()
	player.release().free()
	barrel.take().free()
	GameState.pending_items = copy.get_value("progress", "items")
	world.restore_items()
	_check(player.carried != null and player.carried.recipe.id == &"dagger", "кинжал снова в руках")
	_check(player.carried.is_assembled and is_equal_approx(player.carried.get_quality(), quality), "собран, качество то же")
	_check(player.carried.style == {&"form": 1, &"grip": 1}, "эскиз сохранён")
	_check(barrel.workpiece != null and is_equal_approx(barrel.workpiece.zones[1], 0.4), "подкова в бочке, ковка на том же месте")
	_check(GameState.pending_items.is_empty(), "второй раз не раздают")
	player.release().free()
	barrel.take().free()


## Ярмарка и заказы замка, пристройки и награды видны в мире.
func _test_renown(world: Node, player: Player, stations: Node) -> void:
	var panel: StoryPanel = world.get_node("StoryPanel")
	var expansions: Node3D = stations.get_node("Expansions")
	var day := GameState.day
	var chapter := Story.index
	GameState.day = Renown.FAIR_PERIOD
	GameState.reputation = 8
	_check(Renown.is_fair_day() and Renown.get_order().id == Renown.FAIR_ID, "на шестой день ярмарка")
	GameState._fill_board()
	_check(Renown.get_order() in GameState.board, "условия на доске")
	_deliver_special(player, stations, Renown.get_order())
	_finish_talk(panel, true)
	_check(not Renown.is_fair_day() and Renown.cups == 1, "идеальная работа берёт кубок")
	_check(expansions.get_node("CupShelf").visible, "кубок стоит на полке")

	Story.index = Story.CHAPTERS.size()
	for i in Renown.COMMISSIONS.size():
		GameState.day += 1
		if Renown.is_fair_day():
			GameState.day += 1
		var order := Renown.get_order()
		_check(order == Renown.COMMISSIONS[i], "замок: заказ %d" % (i + 1))
		var money := GameState.money
		_deliver_special(player, stations, order)
		_finish_talk(panel, true)
		_check(GameState.money >= money + order.reward and Renown.get_order() != order, "замок заплатил, следующий завтра")
	_check(Renown.is_court_smith() and expansions.get_node("CourtBanner").visible, "знамя придворного кузнеца")
	var file := ConfigFile.new()
	Renown.write_save(file)
	Renown.reset()
	_check(not expansions.get_node("CourtBanner").visible, "новая игра без знамени")
	Renown.read_save(file)
	_check(Renown.is_court_smith(), "слава сохраняется")
	Renown.reset()
	for upgrade in GameState.EXPANSIONS:
		GameState.upgrades[upgrade.id] = 1
	GameState.upgraded.emit()
	_check(expansions.get_node("Sign").visible and expansions.get_node("SecondForge").visible and expansions.get_node("Vitrine").visible, "пристройки видны")
	_check(GameState.get_max_jobs() > 2, "вторая жаровня — больше партий")
	GameState.upgrades = {}
	GameState.upgraded.emit()
	Story.index = chapter
	GameState.day = day
	GameState.money = 0
	GameState.reputation = 0
	GameState.active_order = null
	GameState._fill_board()


func _deliver_special(player: Player, stations: Node, order: OrderData) -> void:
	GameState.active_order = order
	var item := _forged(order.recipe)
	remove_child(item)
	player.carry(item)
	item.style = order.wish.duplicate()
	item.engraving_progress = 1.0
	item.temperature = 20.0
	item.finish()
	for stage: String in Workpiece.STAGE_WEIGHTS:
		item.stage_scores[stage] = 100.0
	stations.get_node("ShopCounter").interact(player)
	_check(player.carried == null, "%s: особый заказ принят" % order.id)


## Обучение: шаг следует из того, что происходит, вплоть до прилавка.
func _test_tutorial(world: Node, player: Player, stations: Node) -> void:
	var tutorial: Tutorial = world.get_node("Tutorial")
	var target := func() -> String: return tutorial.get_step()[1]
	GameState.active_order = null
	_check(target.call() == "ShopCounter", "обучение: сначала заказ")
	GameState.active_order = STATIC_ORDERS[2]
	GameState.metal[&"steel"] = 9
	_check(target.call() == "MaterialRack", "обучение: за заготовкой")
	_use_rack(stations.get_node("MaterialRack"), player)
	var item := player.carried
	_check(target.call() == "ForgeStation", "обучение: греть")
	item.temperature = item.recipe.get_optimal_temp_max() - 10.0
	_check(target.call() == "AnvilStation", "обучение: ковать")
	_forge_all(item)
	item.temperature = 850.0
	_check(target.call() == "QuenchOil", "обучение: закалить")
	_quench(item, 850.0, MetalData.QuenchMedium.OIL)
	_check(target.call() == "ForgeStation", "обучение: отпустить")
	item.is_tempered = true
	item.temperature = 20.0
	_check(target.call() == "WorkbenchStation", "обучение: собрать")
	for part in item.recipe.assembly_parts:
		item.place_part(part.target)
	_check(target.call() == "TestStand", "обучение: испытать")
	item.is_tested = true
	_check(target.call() == "ShopCounter", "обучение: сдать")
	player.release().free()
	GameState.active_order = null


## Переназначение клавиш и подсказки под геймпад.
func _test_controls() -> void:
	_check(Controls.describe("[E] Взять") == "[E] Взять" and Controls.describe("Держите ЛКМ") == "Держите ЛКМ", "обычные подсказки")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	key.pressed = true
	Controls.rebind(&"interact", Controls.clean(key))
	_check(Controls.describe("[E] Взять") == "[F] Взять", "подсказка знает новую клавишу")
	_check(InputMap.event_is_action(key, &"interact"), "новая клавиша работает")
	key.physical_keycode = KEY_SPACE
	Controls.rebind(&"interact", Controls.clean(key))
	_check(Controls.get_key_name(&"bellows") == "F", "занятая клавиша меняется местами")
	Controls.reset()
	_check(Controls.get_key_name(&"interact") == "E" and Controls.get_key_name(&"bellows") == "Пробел", "можно вернуть как было")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	_check(InputMap.event_is_action(pad, &"interact"), "кнопка A работает")
	Controls._input(pad)
	_check(Controls.describe("[E] Взять   [Пробел] Меха") == "[A] Взять   [X] Меха", "подсказки геймпада")
	key.physical_keycode = KEY_W
	Controls._input(key)
	_check(not Controls.uses_gamepad, "снова клавиатура")


## Автоподстройка чёткости, участки травы и леса, уровни качества.
func _test_graphics(world: Node) -> void:
	var viewport := get_viewport()
	Graphics.render_scale = 1.0
	for i in 30:
		Graphics.adapt(30.0, 60.0)
	_check(is_equal_approx(viewport.scaling_3d_scale, 1.0), "кадры идут ровно — чёткость не трогаем")
	Graphics.adapt(30.0, 30.0)
	Graphics.adapt(5.0, 60.0)
	_check(is_equal_approx(viewport.scaling_3d_scale, 1.0), "случайная заминка не в счёт")
	for i in Graphics.SLOW_SAMPLES:
		Graphics.adapt(30.0, 30.0)
	_check(is_equal_approx(viewport.scaling_3d_scale, 0.95), "видеокарта не успевает — чёткость ниже")
	for i in 60:
		Graphics.adapt(30.0, 30.0)
	_check(is_equal_approx(viewport.scaling_3d_scale, Graphics.MIN_EASED), "но не ниже предела")
	Graphics.render_scale = 0.7
	for i in 60:
		Graphics.adapt(30.0, 30.0)
	_check(is_equal_approx(viewport.scaling_3d_scale, 0.7), "выбор игрока и автоподстройка не перемножаются")
	Graphics.render_scale = 1.0
	for i in Graphics.CALM_SAMPLES * 5:
		Graphics.adapt(14.0, 60.0)
	_check(is_equal_approx(viewport.scaling_3d_scale, 1.0), "кадры снова ровные — чёткость вернулась")
	var turf: Grass = world.find_children("*", "Grass", true, false)[0]
	_check(turf._patches.size() > 20, "трава разложена по участкам")
	var kept := Graphics.quality
	Graphics.quality = Graphics.Quality.LOW
	_check(not turf._patches[0].visible, "на низком качестве травы нет")
	Graphics.quality = Graphics.Quality.HIGH
	_check(turf._patches[0].visible, "на высоком трава вернулась")
	Graphics.quality = kept
