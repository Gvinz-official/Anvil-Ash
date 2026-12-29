class_name ShopPanel
extends CanvasLayer
## Окно прилавка: доска заказов, партии на витрине, конец дня. Игра на паузе.

@onready var _header: Label = $Center/Panel/Margin/Rows/Header
@onready var _orders: HBoxContainer = $Center/Panel/Margin/Rows/Orders
@onready var _batches: GridContainer = $Center/Panel/Margin/Rows/Batches
@onready var _batches_hint: Label = $Center/Panel/Margin/Rows/BatchesHint
@onready var _footer: HBoxContainer = $Center/Panel/Margin/Rows/Footer
@onready var _paper: AudioStreamPlayer = $Paper
@onready var _coin: AudioStreamPlayer = $Coin


func _ready() -> void:
	visible = false


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_paper.play()
	_refresh()


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Браузер захватывает курсор с задержкой: запрос мог сработать уже при открытом окне.
func _process(_delta: float) -> void:
	if visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		close()


func _refresh() -> void:
	_header.text = "День %d. Монеты: %d. Репутация: %d" % [
		GameState.day, GameState.money, GameState.reputation
	]
	UIKit.clear(_orders)
	for order in GameState.board:
		_orders.add_child(_make_order_card(order))
	if GameState.board.is_empty():
		_orders.add_child(UIKit.label("Все заказы на сегодня выполнены.", 18, UIKit.GOOD))

	UIKit.clear(_batches)
	for recipe in GameState.RECIPES:
		if GameState.certified.has(recipe.id):
			_add_batch_row(recipe)
	_batches_hint.visible = _batches.get_child_count() == 0
	_batches.visible = not _batches_hint.visible

	UIKit.clear(_footer)
	_footer.add_child(UIKit.button(
		"Закрыть лавку" if GameState.shop_open else "Открыть лавку", _on_toggle_shop
	))
	var end_day := UIKit.button("Закончить день", _on_end_day)
	end_day.disabled = GameState.shop_open
	end_day.tooltip_text = "Сначала закройте лавку" if GameState.shop_open else ""
	_footer.add_child(end_day)
	_footer.add_child(UIKit.button("К работе", close))


func _make_order_card(order: OrderData) -> Control:
	var is_active := order == GameState.active_order
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.custom_minimum_size = Vector2(250, 0)
	var rows := VBoxContainer.new()
	card.add_child(rows)
	rows.add_child(UIKit.label(order.recipe.item_name, 22, UIKit.ACCENT))
	rows.add_child(UIKit.label(order.customer_name, 15, UIKit.MUTED))
	var note := UIKit.label("«%s»" % order.note, 15)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.y = 68
	rows.add_child(note)
	rows.add_child(UIKit.label("Материал: %s" % order.recipe.metal_type.display_name.to_lower(), 15))
	rows.add_child(UIKit.label("Качество от %d%%" % order.required_quality, 15))
	var reward := "Награда %d" % order.reward
	if order.recipe.is_unique_unsellable:
		reward = "Не продаётся"
	rows.add_child(UIKit.label(reward, 18, UIKit.GOOD))
	var take := UIKit.button("В работе" if is_active else "Взяться", _on_take.bind(order))
	take.disabled = is_active
	rows.add_child(take)
	return card


func _add_batch_row(recipe: CraftRecipe) -> void:
	_batches.add_child(UIKit.label(recipe.item_name, 16))
	_batches.add_child(UIKit.label("образец %d%%" % GameState.certified[recipe.id], 15, UIKit.MUTED))
	_batches.add_child(UIKit.label("по %d монет" % GameState.get_shelf_price(recipe), 15))
	if GameState.stock.has(recipe.id):
		_batches.add_child(UIKit.label("на витрине: %d" % GameState.stock[recipe.id], 15, UIKit.GOOD))
		return
	var buy := UIKit.button(
		"Партия ×%d за %d" % [GameState.BATCH_SIZE, GameState.get_batch_cost(recipe)],
		_on_buy.bind(recipe)
	)
	buy.disabled = not GameState.can_buy_batch(recipe)
	_batches.add_child(buy)


func _on_take(order: OrderData) -> void:
	GameState.active_order = order
	_paper.play()
	close()


func _on_buy(recipe: CraftRecipe) -> void:
	GameState.buy_batch(recipe)
	_coin.play()
	_refresh()


func _on_toggle_shop() -> void:
	GameState.shop_open = not GameState.shop_open
	_refresh()


func _on_end_day() -> void:
	var summary := "День %d окончен: заказов %d, продаж %d, заработано %d" % [
		GameState.day, GameState.day_orders, GameState.day_sales, GameState.day_income
	]
	GameState.start_next_day()
	GameState.notified.emit(summary)
	_paper.play()
	_refresh()
