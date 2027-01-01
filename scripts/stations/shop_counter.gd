class_name ShopCounter
extends Station
## Прилавок: с пустыми руками открывает доску заказов, с изделием — сдаёт его.

var _message := ""

@onready var _papers: Array[Node3D] = [$Model/Paper, $Model/Paper2, $Model/Paper3]
@onready var _pins: Array[Node3D] = [$Model/Pin, $Model/Pin2, $Model/Pin3]
@onready var _coin: AudioStreamPlayer3D = $CoinSound


func _ready() -> void:
	add_to_group("shop_counter")
	GameState.board_changed.connect(_update_papers)
	_update_papers()


func get_prompt(player: Player) -> String:
	return "[E] Сдать изделие" if player.carried else "[E] Заказы и лавка"


func get_status() -> String:
	return _message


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
	item.queue_free()
	var payment := GameState.complete_order(quality)
	_coin.play()
	_message = "%s: заказ принят. Качество %d%%, +%d монет" % [order.customer_name, quality, payment]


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
		return "Сначала проверьте изделие на тест-стенде"
	if item.get_quality() < order.required_quality:
		return "Не приняли: качество %d%%, нужно %d%%" % [item.get_quality(), order.required_quality]
	return ""


func _update_papers() -> void:
	for i in _papers.size():
		_papers[i].visible = i < GameState.board.size()
		_pins[i].visible = _papers[i].visible
