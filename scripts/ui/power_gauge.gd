class_name PowerGauge
extends Control
## Полоса силы замаха. Если приёму нужна своя сила, её окно отмечено.

var _value := 0.0
var _window := Vector2(0.0, 1.0)


func show_power(value: float, window: Vector2) -> void:
	_value = value
	_window = window
	modulate.a = 1.0 if value > 0.0 or window != Vector2(0.0, 1.0) else 0.0
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size).grow(2), Color(0.08, 0.06, 0.05, 0.85))
	var fits := _value >= _window.x and _value <= _window.y
	draw_rect(Rect2(0, 0, size.x * _value, size.y), UIKit.GOOD if fits and _window != Vector2(0.0, 1.0) else UIKit.ACCENT)
	if _window != Vector2(0.0, 1.0):
		draw_rect(Rect2(size.x * _window.x, -3, size.x * (_window.y - _window.x), size.y + 6), Color.WHITE, false, 2.0)
