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


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", label)
