class_name MenuSettings
extends GridContainer
## Настройки: название, переключатель, значение. Меняют игру сразу.

const LABEL_WIDTH := 230
const CONTROL_WIDTH := 260

## Каждая строка умеет заново прочитать своё значение.
var _refreshers: Array[Callable] = []


func _ready() -> void:
	columns = 3
	_add_heading("Звук")
	_add_slider("Общая громкость", GameState, &"volume", 0.0, 1.0, 0.05, _percent)
	_add_slider("Музыка", Music, &"volume", 0.0, 1.0, 0.05, _percent)
	_add_heading("Изображение")
	_add_note("Видеокарта", Graphics.get_card_name())
	_add_choice("Качество графики", Graphics, &"quality", ["Низкое", "Среднее", "Высокое", "Ультра"])
	_add_slider("Чёткость картинки", Graphics, &"render_scale", 0.5, 1.0, 0.05, _percent)
	_add_toggle("Держать 60 кадров", Graphics, &"auto_scale")
	_add_slider("Угол обзора", GameState, &"fov", 60.0, 100.0, 1.0, func(v: float) -> String: return "%d°" % v)
	_add_toggle("Полный экран", Graphics, &"fullscreen")
	_add_toggle("Вертикальная синхронизация", Graphics, &"vsync")
	_add_toggle("Счётчик кадров", Graphics, &"show_fps")
	_add_heading("Игра")
	_add_toggle("Обучение", GameState, &"tutorial_enabled")
	_add_slider("Чувствительность мыши", GameState, &"mouse_sensitivity", 0.2, 3.0, 0.05, _percent)
	_add_toggle("Перевернуть по вертикали", GameState, &"invert_mouse")


func refresh() -> void:
	for refresher in _refreshers:
		refresher.call()


func _percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _add_heading(text: String) -> void:
	var heading := UIKit.label(text, 22, UIKit.ACCENT)
	heading.custom_minimum_size.y = 36
	heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(heading)
	for i in 2:
		add_child(Control.new())


func _add_label(text: String) -> void:
	var label := UIKit.label(text, 18)
	label.custom_minimum_size.x = LABEL_WIDTH
	add_child(label)


func _add_note(text: String, value: String) -> void:
	_add_label(text)
	var note := UIKit.label(value, 16, UIKit.MUTED)
	note.custom_minimum_size.x = CONTROL_WIDTH
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	add_child(Control.new())


func _add_slider(
	text: String, target: Object, property: StringName, low: float, high: float, step: float, format: Callable
) -> void:
	_add_label(text)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size.x = CONTROL_WIDTH
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(slider)
	var value := UIKit.label("", 18, UIKit.MUTED)
	value.custom_minimum_size.x = 56
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(value)
	slider.value_changed.connect(func(v: float) -> void:
		target.set(property, v)
		value.text = format.call(v)
	)
	_refreshers.append(func() -> void:
		slider.set_value_no_signal(target.get(property))
		value.text = format.call(slider.value)
	)


func _add_choice(text: String, target: Object, property: StringName, options: Array) -> void:
	_add_label(text)
	var button := OptionButton.new()
	for option: String in options:
		button.add_item(option)
	button.size_flags_horizontal = Control.SIZE_FILL
	button.item_selected.connect(func(i: int) -> void: target.set(property, i))
	add_child(button)
	add_child(Control.new())
	_refreshers.append(func() -> void: button.select(target.get(property)))


func _add_toggle(text: String, target: Object, property: StringName) -> void:
	_add_label(text)
	var button := CheckButton.new()
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.toggled.connect(func(on: bool) -> void: target.set(property, on))
	add_child(button)
	add_child(Control.new())
	_refreshers.append(func() -> void: button.set_pressed_no_signal(target.get(property)))
