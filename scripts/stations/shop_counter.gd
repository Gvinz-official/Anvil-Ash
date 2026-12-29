class_name ShopCounter
extends Station
## Прилавок: доска заказов, открытие лавки, витрина партий.

@export var orders: Array[OrderData] = []


func get_prompt(_player: Player) -> String:
	return "[E] Следующий заказ"


func interact(_player: Player) -> void:
	if orders.is_empty():
		return
	# find() вернёт -1, если заказа ещё нет, и тогда выберется первый.
	var next := (orders.find(GameState.active_order) + 1) % orders.size()
	GameState.active_order = orders[next]
	# TODO: интерфейс доски, сдача изделия и награда, GameState.shop_open, партии.
