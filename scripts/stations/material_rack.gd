class_name MaterialRack
extends Station
## Стеллаж: выдаёт заготовку под активный заказ из купленных слитков,
## принимает её обратно, а начатое и брак берёт в лом.

@export var workpiece_scene: PackedScene


func get_prompt(player: Player) -> String:
	if player.carried:
		return _get_return_prompt(player.carried)
	if _is_legend_taken():
		return "Звёздный слиток один, и он уже в работе"
	if GameState.active_order == null:
		return "Сначала выберите заказ на доске"
	var recipe := GameState.active_order.recipe
	var metal_name := recipe.metal_type.display_name.to_lower()
	var missing := GameState.get_missing_metal(recipe)
	if missing:
		var cost := GameState.get_metal_cost(recipe.metal_type, missing)
		var on_credit := "" if GameState.money >= cost else " в долг"
		return "[E] Докупить %s%s: слитков %d, монет %d" % [metal_name, on_credit, missing, cost]
	if recipe.is_unique_unsellable:
		return "[E] Взять заготовку: %s" % recipe.item_name
	return "[E] Взять заготовку: %s (%s, слитков %d)" % [recipe.item_name, metal_name, recipe.ingots]


func get_status() -> String:
	var parts: PackedStringArray = []
	for metal in GameState.METALS:
		parts.append("%s: %d" % [metal.display_name, GameState.metal.get(metal.id, 0)])
	return "На стеллаже %s" % ", ".join(parts).to_lower()


func interact(player: Player) -> void:
	if player.carried:
		if player.carried.is_scrap():
			player.carried.burst()
		var item := player.release()
		item.queue_free()
		GameState.return_workpiece(item)
	elif GameState.active_order and not _is_legend_taken():
		if GameState.get_missing_metal(GameState.active_order.recipe):
			GameState.buy_missing_metal(GameState.active_order.recipe)
			return
		var order := GameState.active_order
		var panel: DesignPanel = get_tree().get_first_node_in_group("design_panel")
		if panel and not Design.get_options(order.recipe).is_empty():
			panel.open(order, _give.bind(player, order.recipe))
		else:
			_give({}, player, order.recipe)


func _give(style: Dictionary, player: Player, recipe: CraftRecipe) -> void:
	if recipe.is_unique_unsellable:
		GameState.legend_attempts += 1
	GameState.take_metal(recipe)
	var item := workpiece_scene.instantiate() as Workpiece
	item.setup(recipe)
	item.style = style
	player.carry(item)
	GameState.save_game()


func _get_return_prompt(item: Workpiece) -> String:
	if item.is_legendary():
		return "[E] Переплавить и начать заново"
	if item.is_untouched():
		return "[E] Вернуть заготовку"
	return "[E] Сдать в лом: +%d" % GameState.get_scrap_price(item.recipe)


## Металла упавшей звезды хватает только на одну заготовку сразу.
func _is_legend_taken() -> bool:
	if GameState.active_order != GameState.LEGEND_ORDER:
		return false
	return get_tree().get_nodes_in_group("workpieces").any(
		func(item: Workpiece) -> bool: return item.is_legendary() and not item.is_queued_for_deletion()
	)
