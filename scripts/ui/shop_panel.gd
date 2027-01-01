class_name ShopPanel
extends ModalPanel
## Окно прилавка: деревянная доска, на ней бумаги с заказами, витрина, металл и улучшения, конец дня. Игра на паузе.

const TABS: Array[String] = ["Заказы", "Витрина", "Металл и мастерская"]

const PAPER_SIZE := Vector2(280, 440)
## Уже этого листы не делаем: лишние заходят краем друг на друга.
const MIN_PAPER_WIDTH := 212.0
const PAPER_GAP := 24.0

var _tab := 0

@onready var _header: Label = $Center/Panel/Rows/Top/Header
@onready var _tabs: HBoxContainer = $Center/Panel/Rows/Top/Tabs
@onready var _orders: Control = $Center/Panel/Rows/Pages/Orders
@onready var _pages: Array[Control] = [
	_orders, $Center/Panel/Rows/Pages/Shelf, $Center/Panel/Rows/Pages/Supplies,
]
@onready var _batches: GridContainer = $Center/Panel/Rows/Pages/Shelf/Rows/Batches
@onready var _batches_hint: Label = $Center/Panel/Rows/Pages/Shelf/Rows/BatchesHint
@onready var _metals: GridContainer = $Center/Panel/Rows/Pages/Supplies/Rows/Metals
@onready var _upgrades: GridContainer = $Center/Panel/Rows/Pages/Supplies/Rows/Upgrades
@onready var _footer: HBoxContainer = $Center/Panel/Rows/Footer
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
	_header.text = "День %d, %s   %s   Репутация: %d" % [
		GameState.day, Clock.get_text(), UIKit.money_text(), GameState.reputation
	]
	var chapter := Story.get_chapter()
	if chapter:
		_header.text += "\nГлава %d из %d: %s" % [Story.index + 1, Story.CHAPTERS.size(), chapter.title]
		if Story.order_done:
			_header.text += " (продолжение утром)"
	UIKit.clear(_tabs)
	for i in TABS.size():
		var tab := _make_sign(TABS[i], _on_tab.bind(i))
		tab.toggle_mode = true
		tab.set_pressed_no_signal(i == _tab)
		_tabs.add_child(tab)
		_pages[i].visible = i == _tab
	_pin_orders()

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
	_footer.add_child(_make_sign(
		"Закрыть лавку" if GameState.shop_open else "Открыть лавку", _on_toggle_shop
	))
	var end_day := _make_sign("Закончить день", _on_end_day)
	end_day.disabled = GameState.shop_open
	end_day.tooltip_text = "Сначала закройте лавку" if GameState.shop_open else ""
	_footer.add_child(end_day)
	_footer.add_child(_make_sign("К работе", close))


func _pin_orders() -> void:
	UIKit.clear(_orders)
	var count := GameState.board.size()
	# Размер доски известен заранее, а контейнеры посчитают свой только к следующему кадру.
	var board_width := ($Center/Panel as Control).custom_minimum_size.x - 120.0
	if count == 0:
		var done := UIKit.label("Все заказы на сегодня выполнены", 26, UIKit.ACCENT)
		done.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_orders.add_child(done)
		return
	var width := clampf((board_width - PAPER_GAP * (count - 1)) / count, MIN_PAPER_WIDTH, PAPER_SIZE.x)
	var gap := minf((board_width - width * count) / maxi(count - 1, 1), 70.0)
	var left := (board_width - width * count - gap * (count - 1)) * 0.5
	for i in count:
		var paper := OrderPaper.new()
		_orders.add_child(paper)
		paper.setup(GameState.board[i], i, Vector2(width, PAPER_SIZE.y))
		paper.position = Vector2(left + (width + gap) * i, 4.0 + 7.0 * (i % 2))
		paper.taken.connect(_on_take)


func _make_sign(text: String, on_pressed: Callable) -> Button:
	var result := UIKit.button(text, on_pressed)
	result.theme_type_variation = &"Sign"
	return result


func _make_ink_button(text: String, on_pressed: Callable) -> Button:
	var result := UIKit.button(text, on_pressed)
	result.theme_type_variation = &"InkButton"
	return result


func _add_batch_row(recipe: CraftRecipe) -> void:
	_batches.add_child(UIKit.label(recipe.item_name, 18, UIKit.INK))
	_batches.add_child(UIKit.label("образец %d%%" % GameState.certified[recipe.id], 17, UIKit.INK_MUTED))
	_batches.add_child(UIKit.label("по %d монет" % GameState.get_shelf_price(recipe), 17, UIKit.INK))
	if GameState.stock.has(recipe.id):
		_batches.add_child(UIKit.label("на витрине: %d" % GameState.stock[recipe.id], 17, UIKit.INK_GREEN))
		return
	var buy := _make_ink_button(
		"Партия ×%d за %d" % [GameState.BATCH_SIZE, GameState.get_batch_cost(recipe)],
		_on_buy.bind(recipe)
	)
	buy.disabled = not GameState.can_buy_batch(recipe)
	_batches.add_child(buy)


func _add_metal_row(metal: MetalData) -> void:
	_metals.add_child(UIKit.label(metal.display_name, 18, UIKit.INK))
	_metals.add_child(UIKit.label("на стеллаже: %d" % GameState.metal.get(metal.id, 0), 17, UIKit.INK_MUTED))
	for count: int in [1, GameState.METAL_PACK]:
		var buy := _make_ink_button(
			"Купить %d за %d" % [count, GameState.get_metal_cost(metal, count)], _on_buy_metal.bind(metal, count)
		)
		buy.disabled = not GameState.can_buy_metal(metal, count)
		_metals.add_child(buy)


func _add_upgrade_row(upgrade: UpgradeData) -> void:
	var level := GameState.get_upgrade(upgrade.id)
	_upgrades.add_child(UIKit.label(upgrade.title, 18, UIKit.INK))
	_upgrades.add_child(UIKit.label(upgrade.description, 17, UIKit.INK_MUTED))
	_upgrades.add_child(UIKit.label("уровень %d из %d" % [level, upgrade.get_max_level()], 17, UIKit.INK))
	if level >= upgrade.get_max_level():
		_upgrades.add_child(UIKit.label("лучше не бывает", 17, UIKit.INK_GREEN))
		return
	var buy := _make_ink_button("Улучшить за %d" % upgrade.prices[level], _on_buy_upgrade.bind(upgrade))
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
