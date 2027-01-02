class_name HeatGauge
extends Control
## Шкала каления: цвета, текущая температура и окно, в которое нужно попасть.

const MIN_TEMP := 0.0
const MAX_TEMP := 1500.0
const STRIPES := 60

var _temperature := 0.0
var _window := Vector2.ZERO


func show_item(item: Workpiece) -> void:
	show_window(item.temperature if item else 0.0, item.get_target_window() if item else Vector2.ZERO)


func show_window(temperature: float, window: Vector2) -> void:
	_window = window
	_temperature = temperature
	visible = _window != Vector2.ZERO
	if visible:
		queue_redraw()


func _draw() -> void:
	var bar := Rect2(0, 14, size.x, 14)
	draw_rect(bar.grow(3), Color(0.08, 0.06, 0.05, 0.85))
	for i in STRIPES:
		var temp := lerpf(MIN_TEMP, MAX_TEMP, (i + 0.5) / STRIPES)
		var color := Color(0.16, 0.15, 0.15) + HeatScale.get_color(temp) * 0.85
		draw_rect(Rect2(bar.position.x + bar.size.x * i / STRIPES, 14, bar.size.x / STRIPES + 1.0, 14), color)
	var left := _to_x(_window.x)
	var inside := _temperature >= _window.x and _temperature <= _window.y
	var frame := UIKit.GOOD if inside else Color.WHITE
	draw_rect(Rect2(left, 9, _to_x(_window.y) - left, 24), frame, false, 2.0)
	var x := _to_x(_temperature)
	draw_colored_polygon([Vector2(x - 7, 0), Vector2(x + 7, 0), Vector2(x, 11)], frame)
	draw_line(Vector2(x, 9), Vector2(x, 31), Color.BLACK, 2.0)


func _to_x(temp: float) -> float:
	return clampf(inverse_lerp(MIN_TEMP, MAX_TEMP, temp), 0.0, 1.0) * size.x
