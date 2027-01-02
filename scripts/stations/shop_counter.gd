class_name ShopCounter
extends Station
## Прилавок: с пустыми руками открывает доску заказов, с изделием — сдаёт его.
## Сюжетную вещь гость берёт сразу, остальные ждут здесь, пока заказчик не придёт.

var _message := ""
## Pickup -> вещь на прилавке.
var _waiting := {}

@onready var _papers: Array[Node3D] = [$Model/Paper, $Model/Paper2, $Model/Paper3]
@onready var _pins: Array[Node3D] = [$Model/Pin, $Model/Pin2, $Model/Pin3]
@onready var _spots: Array[Marker3D] = [$PickupSpot1, $PickupSpot2]
@onready var _coin: AudioStreamPlayer3D = $CoinSound


func _ready() -> void:
	add_to_group("shop_counter")
	GameState.board_changed.connect(_update_papers)
	GameState.pickup_collected.connect(_on_collected)
	_update_papers()


func get_prompt(player: Player) -> String:
	return "[E] Сдать изделие" if player.carried else "[E] Заказы и лавка"


func get_status() -> String:
	return _message if _message else _get_waiting_text()


## Покупатель расплатился.
func ring_coins() -> void:
	_coin.play()


func on_target_lost() -> void:
	_message = ""


func interact(player: Player) -> void:
	_message = ""
	if player.carried:
		_deliver(player)
	else:
		get_tree().call_group("shop_panel", "open")


func _deliver(player: Player) -> void:
	var order := GameState.active_order
	_message = _get_refusal(player.carried, order)
	if _message:
		return
	var item := player.release()
	var quality := item.get_quality()
	if Renown.is_special(order):
		item.queue_free()
		_coin.play()
		GameState.complete_special(quality, item)
		return
	if order == Story.get_order():
		item.queue_free()
		var payment := GameState.complete_order(quality, item)
		_coin.play()
		_message = "%s: заказ принят. Качество %d%%, +%d монет" % [order.customer_name, quality, payment]
		return
	_lay_out(item, GameState.hand_over(quality, item))
	_message = "Качество %d%%. %s" % [quality, _get_waiting_text()]


func _lay_out(item: Workpiece, pickup: GameState.Pickup) -> void:
	# Вещь уже не заготовка: стеллаж и подсказки её не считают.
	item.remove_from_group("workpieces")
	for spot in _spots:
		if spot.get_child_count() == 0:
			spot.add_child(item)
			item.transform = Transform3D.IDENTITY
			break
	_waiting[pickup] = item


func _on_collected(pickup: GameState.Pickup) -> void:
	_coin.play()
	if _waiting.has(pickup):
		(_waiting[pickup] as Node).queue_free()
		_waiting.erase(pickup)


func _get_waiting_text() -> String:
	if GameState.pickups.is_empty():
		return ""
	var when := "придёт за заказом утром" if Clock.is_night() else "идёт за заказом"
	return "%s %s, %d монет" % [GameState.pickups[0].order.customer_name, when, GameState.pickups[0].payment]


## Почему изделие не примут; пустая строка — примут.
func _get_refusal(item: Workpiece, order: OrderData) -> String:
	if order == null:
		return "Нет активного заказа"
	if Errands.is_errand_order(order) and item.recipe == order.recipe:
		return "Это поручение. Вещь ждёт %s, отдайте лично" % order.customer_name
	if item.is_scrap():
		return "Брак не сдать — сдайте его в лом на стеллаже"
	if item.recipe.is_unique_unsellable:
		return "Эту вещь нельзя продать. Её место на крюках у стены"
	if item.recipe != order.recipe:
		return "Заказ другой: %s" % order.recipe.item_name
	if not item.is_tested:
		return "Украшение ещё не закончено: %s" % item.get_status() if item.recipe.is_jewelry() else "Сначала проверьте изделие на тест-стенде"
	if item.get_quality() < order.required_quality:
		return "Не приняли: качество %d%%, нужно %d%%" % [item.get_quality(), order.required_quality]
	if order == Story.get_order():
		var visitor: Visitor = get_tree().get_first_node_in_group("visitor")
		if visitor and not visitor.is_here():
			return "%s уже дома. Отдадите утром" % order.customer_name
	elif not Renown.is_special(order) and GameState.pickups.size() >= GameState.MAX_PICKUPS:
		return "Прилавок занят: подождите, пока заберут готовое"
	return ""


func _update_papers() -> void:
	for i in _papers.size():
		_papers[i].visible = i < GameState.board.size()
		_pins[i].visible = _papers[i].visible
