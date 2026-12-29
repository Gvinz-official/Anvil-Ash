extends Node
## Глобальное состояние игры: деньги, активный заказ, открыта ли лавка.

signal money_changed(amount: int)
signal active_order_changed(order: OrderData)
signal shop_open_changed(is_open: bool)

var money: int = 0:
	set(value):
		money = value
		money_changed.emit(money)

var active_order: OrderData:
	set(value):
		active_order = value
		active_order_changed.emit(active_order)

var shop_open: bool = false:
	set(value):
		shop_open = value
		shop_open_changed.emit(shop_open)
