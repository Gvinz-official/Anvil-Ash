class_name PolishGauge
extends Control
## Сколько отполировано на каждом участке и где сейчас камень.

var _values: PackedFloat32Array = []
var _cursor := 0.0


func show_polish(values: PackedFloat32Array, cursor: float) -> void:
	visible = not values.is_empty()
	_values = values
	_cursor = cursor
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size).grow(2), Color(0.08, 0.06, 0.05, 0.85))
	var step := size.x / _values.size()
	for i in _values.size():
		var color := Color(0.3, 0.27, 0.25).lerp(Color(0.95, 0.95, 1.0), _values[i]) if _values[i] < 1.0 else UIKit.GOOD
		draw_rect(Rect2(i * step + 1, 0, step - 2, size.y), color)
	var x := _cursor * size.x
	draw_colored_polygon([Vector2(x - 7, -11), Vector2(x + 7, -11), Vector2(x, -1)], Color.WHITE)
