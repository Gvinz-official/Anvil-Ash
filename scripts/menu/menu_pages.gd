class_name MenuPages
extends PanelContainer
## Страницы меню: настройки, управление и вопрос с подтверждением.

signal closed

const FADE_TIME := 0.18

var _on_confirmed: Callable
var _tween: Tween

@onready var _title: Label = $Margin/Rows/Title
@onready var _body: Control = $Margin/Rows/Body
@onready var _back: Button = $Margin/Rows/Footer/Back
@onready var _yes: Button = $Margin/Rows/Footer/Yes


func _ready() -> void:
	visible = false
	_back.pressed.connect(close)
	_yes.pressed.connect(_on_yes)


func is_open() -> bool:
	return visible


func open(page: StringName) -> void:
	_show(page)
	_title.text = {&"Settings": "Настройки", &"Controls": "Управление"}[page]
	_yes.visible = false
	_back.text = "Назад"
	if page == &"Settings":
		(_body.get_node("Settings") as MenuSettings).refresh()
	elif page == &"Controls":
		(_body.get_node("Controls") as MenuControls).refresh()
	_back.grab_focus()


func ask(text: String, action: String, on_confirmed: Callable) -> void:
	_show(&"Question")
	_title.text = "Вы уверены?"
	($Margin/Rows/Body/Question as Label).text = text
	_yes.visible = true
	_yes.text = action
	_back.text = "Отмена"
	_on_confirmed = on_confirmed
	# Безопасный ответ под рукой: случайный Enter ничего не сотрёт.
	_back.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _show(page: StringName) -> void:
	for child: Control in _body.get_children():
		child.visible = child.name == page
	visible = true
	# Панель подстраивается под страницу, а не под самую большую из них.
	offset_top = 0.0
	offset_bottom = 0.0
	offset_left = offset_right
	modulate.a = 0.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, FADE_TIME)


func _on_yes() -> void:
	visible = false
	_on_confirmed.call()
