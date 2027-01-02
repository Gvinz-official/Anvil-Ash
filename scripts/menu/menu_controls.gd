class_name MenuControls
extends GridContainer
## Страница «Управление»: действие, клавиша, кнопка геймпада. Клавишу можно заменить.

const KEY_WIDTH := 150
const WAITING := "Нажмите…"

var _buttons := {}
## Действие, для которого ждём новую клавишу.
var _waiting := &""


func _ready() -> void:
	for title: String in ["Действие", "Клавиша", "Геймпад"]:
		add_child(UIKit.label(title, 20, UIKit.ACCENT))
	for action: StringName in Controls.TITLES:
		add_child(UIKit.label(Controls.TITLES[action], 18))
		var button := UIKit.button("", _wait_for.bind(action))
		button.custom_minimum_size.x = KEY_WIDTH
		add_child(button)
		_buttons[action] = button
		add_child(UIKit.label(Controls.PAD_NAMES[action], 18, UIKit.MUTED))
	for row: Array in [["смотреть, вести инструмент", "Мышь", "Правый стик"], ["пауза, назад", "Esc", "Start, B"]]:
		add_child(UIKit.label(row[0], 18))
		add_child(UIKit.label(row[1], 18, UIKit.MUTED))
		add_child(UIKit.label(row[2], 18, UIKit.MUTED))
	add_child(Control.new())
	add_child(UIKit.button("Вернуть как было", _on_reset))
	refresh()


func refresh() -> void:
	_waiting = &""
	for action: StringName in _buttons:
		(_buttons[action] as Button).text = Controls.get_key_name(action)


func _wait_for(action: StringName) -> void:
	refresh()
	_waiting = action
	(_buttons[action] as Button).text = WAITING


func _input(event: InputEvent) -> void:
	if _waiting.is_empty() or not is_visible_in_tree():
		return
	if event is InputEventMouseMotion or event is InputEventKey and not event.pressed or event is InputEventMouseButton and not event.pressed:
		return
	get_viewport().set_input_as_handled()
	var picked := Controls.clean(event)
	if picked and not event.is_action_pressed("ui_cancel"):
		Controls.rebind(_waiting, picked)
	refresh()


func _on_reset() -> void:
	Controls.reset()
	refresh()
