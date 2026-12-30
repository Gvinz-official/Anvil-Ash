class_name MaterialRack
extends Station
## Стеллаж: выдаёт заготовку под активный заказ и принимает её обратно.

@export var workpiece_scene: PackedScene


func get_prompt(player: Player) -> String:
	if player.carried:
		return _get_return_prompt(player.carried)
	if _is_legend_taken():
		return "Звёздный слиток один, и он уже в работе"
	if GameState.active_order == null:
		return "Сначала выберите заказ на доске"
	return "[E] Взять заготовку: %s" % GameState.active_order.recipe.item_name


func interact(player: Player) -> void:
	if player.carried:
		if player.carried.is_scrap():
			player.carried.burst()
		player.release().queue_free()
	elif GameState.active_order and not _is_legend_taken():
		if GameState.active_order == GameState.LEGEND_ORDER:
			GameState.legend_attempts += 1
		var item := workpiece_scene.instantiate() as Workpiece
		item.setup(GameState.active_order.recipe)
		player.carry(item)


func _get_return_prompt(item: Workpiece) -> String:
	if item.is_legendary():
		return "[E] Переплавить и начать заново"
	return "[E] Выбросить брак" if item.is_scrap() else "[E] Вернуть заготовку"


## Металла упавшей звезды хватает только на одну заготовку сразу.
func _is_legend_taken() -> bool:
	if GameState.active_order != GameState.LEGEND_ORDER:
		return false
	return get_tree().get_nodes_in_group("workpieces").any(
		func(item: Workpiece) -> bool: return item.is_legendary() and not item.is_queued_for_deletion()
	)
