class_name ShopCounter
extends Station
## Прилавок: доска заказов и сдача готового изделия.

## С этого качества клиент доплачивает.
const BONUS_QUALITY := 90.0
const BONUS_RATE := 0.25

@export var orders: Array[OrderData] = []

var _message := ""


func get_prompt(player: Player) -> String:
	return "[E] Сдать изделие" if player.carried else "[E] Следующий заказ"


func get_status() -> String:
	return _message


func on_target_lost() -> void:
	_message = ""


func interact(player: Player) -> void:
	if player.carried:
		_deliver(player)
	elif not orders.is_empty():
		_message = ""
		# find() вернёт -1, если заказа ещё нет, и тогда выберется первый.
		var next := (orders.find(GameState.active_order) + 1) % orders.size()
		GameState.active_order = orders[next]
	# TODO: интерфейс доски, GameState.shop_open, партии на витрине.


func _deliver(player: Player) -> void:
	var order := GameState.active_order
	var refusal := _get_refusal(player.carried, order)
	if refusal:
		_message = refusal
		return
	var item := player.release()
	var quality := item.get_quality()
	item.queue_free()
	var payment := order.reward
	if quality >= BONUS_QUALITY:
		payment += roundi(order.reward * BONUS_RATE)
	GameState.money += payment
	GameState.active_order = null
	_message = "%s доволен заказом: качество %d%%, +%d монет" % [order.customer_name, quality, payment]


## Почему изделие не примут; пустая строка — примут.
func _get_refusal(item: Workpiece, order: OrderData) -> String:
	if order == null:
		return "Нет активного заказа"
	if item.is_scrap():
		return "Брак не сдать — выбросьте его на стеллаже"
	if item.recipe.is_unique_unsellable:
		return "Эту вещь нельзя продать"
	if item.recipe != order.recipe:
		return "Заказ другой: %s" % order.recipe.item_name
	if not item.is_tested:
		return "Сначала проверьте изделие на тест-стенде"
	if item.get_quality() < order.required_quality:
		return "Не приняли: качество %d%%, нужно %d%%" % [item.get_quality(), order.required_quality]
	return ""
