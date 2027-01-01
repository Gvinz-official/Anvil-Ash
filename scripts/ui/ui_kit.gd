class_name UIKit
extends RefCounted
## Мелкие помощники для интерфейса, собранного в коде.

const ACCENT := Color(1.0, 0.68, 0.3)
const MUTED := Color(0.75, 0.68, 0.58)
const GOOD := Color(0.6, 0.85, 0.45)
## С этого размера надписи набираются заголовочным шрифтом.
const HEADING_SIZE := 22


static func label(text: String, size: int = 18, color: Color = Color(0.96, 0.91, 0.82)) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	if size >= HEADING_SIZE:
		result.theme_type_variation = &"Heading"
	return result


static func money_text() -> String:
	return "Монеты: %d" % GameState.money if GameState.money >= 0 else "Долг: %d" % -GameState.money


static func button(text: String, on_pressed: Callable) -> Button:
	var result := Button.new()
	result.text = text
	result.pressed.connect(on_pressed)
	return result


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
