class_name HUD
extends CanvasLayer
## Игровой интерфейс: деньги, заказ, этапы, шкала жара, подсказки, сообщения.

const TOAST_TIME := 4.0

var _toast_tween: Tween

@onready var _crosshair: ColorRect = $Crosshair
@onready var _summary: Label = $Order/Margin/Rows/Summary
@onready var _order: Label = $Order/Margin/Rows/Order
@onready var _stages: RichTextLabel = $Order/Margin/Rows/Stages
@onready var _errands: Label = $Order/Margin/Rows/Errands
@onready var _status: Label = $Bottom/Status
@onready var _gauge: HeatGauge = $Bottom/Gauge
@onready var _power: PowerGauge = $Bottom/Power
@onready var _polish: PolishGauge = $Bottom/Polish
@onready var _prompt: Label = $Bottom/Prompt
@onready var _toast: PanelContainer = $Toast


func _ready() -> void:
	GameState.money_changed.connect(_refresh.unbind(1))
	GameState.active_order_changed.connect(_refresh.unbind(1))
	GameState.day_changed.connect(_refresh.unbind(1))
	GameState.shop_open_changed.connect(_refresh.unbind(1))
	GameState.stock_changed.connect(_refresh)
	GameState.notified.connect(show_toast)
	Clock.ticked.connect(_refresh)
	Errands.changed.connect(_refresh)
	_toast.modulate.a = 0.0
	_refresh()


func show_state(prompt: String, status: String, item: Workpiece, gauge := Vector3.ZERO) -> void:
	_prompt.text = Controls.describe(prompt)
	_prompt.visible = not prompt.is_empty()
	# Прицел загорается на станции, с которой можно что-то сделать.
	_crosshair.color = UIKit.ACCENT if prompt else Color(1, 1, 1, 0.7)
	_crosshair.scale = Vector2.ONE * (1.6 if prompt else 1.0)
	_status.text = Controls.describe(status if status else _get_goal(item))
	if gauge != Vector3.ZERO:
		_gauge.show_window(gauge.x, Vector2(gauge.y, gauge.z))
	else:
		_gauge.show_item(item)
	var stages := item.get_stage_summary() if item else ""
	if _stages.text != stages:
		_stages.text = stages
	_stages.visible = not stages.is_empty()


func set_crosshair_visible(value: bool) -> void:
	_crosshair.visible = value


func set_power(value: float, window := Vector2(0.0, 1.0)) -> void:
	_power.show_power(value, window)


func set_polish(values: PackedFloat32Array, cursor: float) -> void:
	_polish.show_polish(values, cursor)


func show_toast(text: String) -> void:
	($Toast/Margin/Text as Label).text = Controls.describe(text)
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.2)
	_toast_tween.tween_interval(TOAST_TIME)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


## Куда идти, если игрок ни на что не смотрит и ничего не несёт.
func _get_goal(item: Workpiece) -> String:
	if item:
		return ""
	if GameState.active_order:
		return ""
	if Story.order_done and Story.get_chapter():
		return "Глава завершена, продолжение утром. Можно взять ещё заказ или лечь спать"
	if Clock.hour >= Clock.LAST_HOUR and Story.get_mood() == null:
		return "Уже поздно. Лежанка в углу, у окна"
	if GameState.board.is_empty():
		return "Заказы на сегодня кончились. Можно отдохнуть на лежанке"
	for order in GameState.board:
		if order.id == Renown.FAIR_ID:
			return "Сегодня ярмарка! Условия состязания у прилавка"
		if Renown.is_special(order):
			return "Замок прислал заказ, он на доске у прилавка"
	return "Выберите заказ у прилавка"


func _refresh() -> void:
	var shop := "лавка открыта" if GameState.shop_open else "лавка закрыта"
	_summary.text = "День %d, %s   %s   Репутация: %d   %s" % [
		GameState.day, Clock.get_text(), UIKit.money_text(), GameState.reputation, shop
	]
	_errands.text = Errands.get_summary()
	_errands.visible = not _errands.text.is_empty()
	var order := GameState.active_order
	_order.visible = order != null
	if order:
		if order.recipe.is_unique_unsellable:
			_order.text = "%s, от %d%%" % [order.recipe.item_name, order.required_quality]
			return
		_order.text = "%s: %s, от %d%%, %d монет" % [
			order.customer_name, order.recipe.item_name.to_lower(), order.required_quality, order.reward
		]
		if order.days > 0:
			_order.text += "\nСрок: %s" % order.get_deadline_text()
