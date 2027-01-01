class_name ShopPanel
extends ModalPanel
## Окно прилавка: доска заказов, витрина, металл и улучшения, конец дня. Игра на паузе.

const TABS: Array[String] = ["Заказы", "Витрина", "Металл и мастерская"]

var _tab := 0

@onready var _header: Label = $Center/Panel/Margin/Rows/Header
@onready var _tabs: HBoxContainer = $Center/Panel/Margin/Rows/Tabs
@onready var _pages: Array[Control] = [
	$Center/Panel/Margin/Rows/Orders,
	$Center/Panel/Margin/Rows/Shelf,
	$Center/Panel/Margin/Rows/Supplies,
]
@onready var _orders: HBoxContainer = $Center/Panel/Margin/Rows/Orders
@onready var _batches: GridContainer = $Center/Panel/Margin/Rows/Shelf/Batches
@onready var _batches_hint: Label = $Center/Panel/Margin/Rows/Shelf/BatchesHint
@onready var _metals: GridContainer = $Center/Panel/Margin/Rows/Supplies/Metals
@onready var _upgrades: GridContainer = $Center/Panel/Margin/Rows/Supplies/Upgrades
@onready var _footer: HBoxContainer = $Center/Panel/Margin/Rows/Footer
@onready var _paper: AudioStreamPlayer = $Paper
@onready var _coin: AudioStreamPlayer = $Coin


func _ready() -> void:
	super()


func open() -> void:
	show_modal()
	_tab = 0
	_paper.play()
	_refresh()


func close() -> void:
	hide_modal()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		close()


func _refresh() -> void:
	_header.text = "День %d, %s. %s. Репутация: %d" % [
		GameState.day, Clock.get_text(), UIKit.money_text(), GameState.reputation
	]
	var chapter := Story.get_chapter()
	if chapter:
		_header.text += "   Глава %d из %d: %s" % [Story.index + 1, Story.CHAPTERS.size(), chapter.title]
		if Story.order_done:
			_header.text += " (продолжение утром)"
	UIKit.clear(_tabs)
	for i in TABS.size():
		var tab := UIKit.button(TABS[i], _on_tab.bind(i))
		tab.toggle_mode = true
		tab.set_pressed_no_signal(i == _tab)
		if i == _tab:
			tab.add_theme_color_override("font_pressed_color", UIKit.ACCENT)
		_tabs.add_child(tab)
		_pages[i].visible = i == _tab
	UIKit.clear(_orders)
	for order in GameState.board:
		_orders.add_child(_make_order_card(order))
	if GameState.board.is_empty():
		_orders.add_child(UIKit.label("Все заказы на сегодня выполнены.", 20, UIKit.GOOD))

	UIKit.clear(_batches)
	for recipe in GameState.RECIPES:
		if GameState.certified.has(recipe.id):
			_add_batch_row(recipe)
	_batches_hint.visible = _batches.get_child_count() == 0
	_batches.visible = not _batches_hint.visible

	UIKit.clear(_metals)
	for metal in GameState.METALS:
		_add_metal_row(metal)
	UIKit.clear(_upgrades)
	for upgrade in GameState.UPGRADES:
		_add_upgrade_row(upgrade)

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
	rows.add_child(UIKit.label(order.recipe.item_name, 24, UIKit.ACCENT))
	var customer := order.customer_name
	if order == Story.get_order():
		customer += ", сюжет"
	elif Errands.is_errand_order(order):
		customer += ", поручение"
	rows.add_child(UIKit.label(customer, 17, UIKit.ACCENT if order == Story.get_order() else UIKit.MUTED))
	var note := UIKit.label("«%s»" % order.note, 17)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.y = 68
	rows.add_child(note)
	var material := "Материал: %s" % order.recipe.metal_type.display_name.to_lower()
	if order.recipe.ingots > 1:
		material += " ×%d" % order.recipe.ingots
	rows.add_child(UIKit.label(material, 17))
	rows.add_child(UIKit.label("Качество от %d%%" % order.required_quality, 17))
	var reward := "Награда %d" % order.reward
	if order.recipe.is_unique_unsellable:
		reward = "Не продаётся"
	rows.add_child(UIKit.label(reward, 20, UIKit.GOOD))
	var take := UIKit.button("В работе" if is_active else "Взяться", _on_take.bind(order))
	take.disabled = is_active
	rows.add_child(take)
	return card


func _add_batch_row(recipe: CraftRecipe) -> void:
	_batches.add_child(UIKit.label(recipe.item_name, 18))
	_batches.add_child(UIKit.label("образец %d%%" % GameState.certified[recipe.id], 17, UIKit.MUTED))
	_batches.add_child(UIKit.label("по %d монет" % GameState.get_shelf_price(recipe), 17))
	if GameState.stock.has(recipe.id):
		_batches.add_child(UIKit.label("на витрине: %d" % GameState.stock[recipe.id], 17, UIKit.GOOD))
		return
	var buy := UIKit.button(
		"Партия ×%d за %d" % [GameState.BATCH_SIZE, GameState.get_batch_cost(recipe)],
		_on_buy.bind(recipe)
	)
	buy.disabled = not GameState.can_buy_batch(recipe)
	_batches.add_child(buy)


func _add_metal_row(metal: MetalData) -> void:
	_metals.add_child(UIKit.label(metal.display_name, 18))
	_metals.add_child(UIKit.label("на стеллаже: %d" % GameState.metal.get(metal.id, 0), 17, UIKit.MUTED))
	for count: int in [1, GameState.METAL_PACK]:
		var buy := UIKit.button(
			"Купить %d за %d" % [count, GameState.get_metal_cost(metal, count)], _on_buy_metal.bind(metal, count)
		)
		buy.disabled = not GameState.can_buy_metal(metal, count)
		_metals.add_child(buy)


func _add_upgrade_row(upgrade: UpgradeData) -> void:
	var level := GameState.get_upgrade(upgrade.id)
	_upgrades.add_child(UIKit.label(upgrade.title, 18))
	_upgrades.add_child(UIKit.label(upgrade.description, 17, UIKit.MUTED))
	_upgrades.add_child(UIKit.label("уровень %d из %d" % [level, upgrade.get_max_level()], 17))
	if level >= upgrade.get_max_level():
		_upgrades.add_child(UIKit.label("лучше не бывает", 17, UIKit.GOOD))
		return
	var buy := UIKit.button("Улучшить за %d" % upgrade.prices[level], _on_buy_upgrade.bind(upgrade))
	buy.disabled = not GameState.can_buy_upgrade(upgrade)
	_upgrades.add_child(buy)


func _on_tab(index: int) -> void:
	_tab = index
	_paper.play()
	_refresh()


func _on_buy_metal(metal: MetalData, count: int) -> void:
	GameState.buy_metal(metal, count)
	_coin.play()
	_refresh()


func _on_buy_upgrade(upgrade: UpgradeData) -> void:
	GameState.buy_upgrade(upgrade)
	_coin.play()
	_refresh()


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
	if GameState.shop_open and not GameState.has_buyers():
		GameState.notified.emit("Лавка открыта, но ночью покупателей не будет")
	_refresh()


func _on_end_day() -> void:
	var summary := "День %d окончен: заказов %d, продаж %d, заработано %d" % [
		GameState.day, GameState.day_orders, GameState.day_sales, GameState.day_income
	]
	GameState.start_next_day()
	close()
	get_tree().call_group("story_panel", "show_morning", summary)
