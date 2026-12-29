extends Node
## Проверка каркаса: godot --headless --path . res://tests/smoke_test.tscn
## Код возврата 0 — всё в порядке, 1 — есть ошибки.

const ROUTE := [
	"ForgeStation", "AnvilStation", "QuenchStation", "WorkbenchStation", "TestStand",
]

var _failures := 0


func _ready() -> void:
	var world := (load("res://scenes/ForgeWorld.tscn") as PackedScene).instantiate()
	add_child(world)
	var player: Player = world.get_node("Player")
	var stations := world.get_node("Stations")
	var atmosphere: AtmosphereManager = world.get_node("AtmosphereManager")
	var shop: ShopCounter = stations.get_node("ShopCounter")
	var rack: MaterialRack = stations.get_node("MaterialRack")

	_check(atmosphere.current_preset.id == &"day", "стартовая атмосфера — день")
	rack.interact(player)
	_check(player.carried == null, "без заказа стеллаж ничего не выдаёт")

	_check(shop.orders.size() == 3, "на доске три заказа")
	for order in shop.orders:
		shop.interact(player)
		_check(GameState.active_order == order, "заказ %s выбран" % order.id)
		_check(atmosphere.current_preset == order.atmosphere, "атмосфера %s" % order.id)
		var recipe := order.recipe
		_check(
			recipe.get_optimal_temp_min() < recipe.get_optimal_temp_max()
			and recipe.get_optimal_temp_max() < recipe.get_max_temp()
			and recipe.get_max_temp() < recipe.metal_type.melting_temp,
			"температуры %s упорядочены" % recipe.id
		)

		rack.interact(player)
		var item := player.carried
		_check(item != null and item.recipe == recipe, "заготовка %s выдана" % recipe.id)
		for station_name: String in ROUTE:
			var station: Station = stations.get_node(station_name)
			station.interact(player)
			_check(station.workpiece == item and player.carried == null, "%s: положить" % station_name)
			station.interact(player)
			_check(station.workpiece == null and player.carried == item, "%s: взять" % station_name)
		rack.interact(player)
		_check(player.carried == null, "заготовка возвращена")

	await _test_forging(player, stations)

	# Игрок стоит на полу и видит станцию перед собой.
	player.global_position = Vector3(0.0, 0.1, 0.8)
	player.get_node("Camera").rotation.x = -0.6
	for i in 30:
		await get_tree().physics_frame
	_check(player.is_on_floor(), "игрок стоит на полу")
	_check(player.get_target_station() is AnvilStation, "луч видит наковальню")
	Input.action_press("move_back")
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("move_back")
	_check(player.global_position.z > 1.5, "игрок ходит")

	print("SMOKE TEST: %s" % ("OK" if _failures == 0 else "ошибок: %d" % _failures))
	get_tree().quit(1 if _failures else 0)


## Полный проход: нагрев мехами, ковка настоящим вводом, брак от холода и перегрева.
func _test_forging(player: Player, stations: Node) -> void:
	var rack: MaterialRack = stations.get_node("MaterialRack")
	var forge: ForgeStation = stations.get_node("ForgeStation")
	var anvil: AnvilStation = stations.get_node("AnvilStation")

	for order in (stations.get_node("ShopCounter") as ShopCounter).orders:
		GameState.active_order = order
		rack.interact(player)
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
				var needed := (1.0 - item.zones[zone]) / Workpiece.GAIN_PER_HIT
				item.strike(item.get_zone_point(zone), clampf(needed, 0.15, 1.0))
				hits += 1
		_check(item.is_forged() and item.stage_scores["forging"] > 95.0, "аккуратная ковка — высокая оценка")
		var good: float = item.stage_scores["forging"]
		item.strike(item.get_zone_point(0), 1.0)
		_check(item.stage_scores["forging"] < good, "лишний удар снижает оценку")
		_check(item.strike(Vector3(1, 0, 0), 1.0).zone == -1, "удар мимо")
		rack.interact(player)

	# Удар кнопкой мыши: замах, отпускание, анимация молота.
	rack.interact(player)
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
	rack.interact(player)

	rack.interact(player)
	var burnt := player.carried
	forge.interact(player)
	forge.set_pumping(true)
	_simulate(forge, burnt, 40.0)
	_check(burnt.is_scrap(), "сильный перегрев даёт брак")
	forge.set_pumping(false)
	forge.interact(player)
	rack.interact(player)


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
