class_name MaterialRack
extends Station
## Стеллаж: выдаёт заготовку под активный заказ и принимает её обратно.

@export var workpiece_scene: PackedScene


func get_prompt(player: Player) -> String:
	if player.carried:
		return "[E] Выбросить брак" if player.carried.is_scrap() else "[E] Вернуть заготовку"
	if GameState.active_order == null:
		return "Сначала выберите заказ на доске"
	return "[E] Взять заготовку: %s" % GameState.active_order.recipe.item_name


func interact(player: Player) -> void:
	if player.carried:
		player.release().queue_free()
	elif GameState.active_order:
		var item := workpiece_scene.instantiate() as Workpiece
		item.setup(GameState.active_order.recipe)
		player.carry(item)
