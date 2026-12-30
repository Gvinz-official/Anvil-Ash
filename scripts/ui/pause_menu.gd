class_name PauseMenu
extends MenuScreen
## Пауза: продолжить, настройки, выход в главное меню.

signal title_requested


func _ready() -> void:
	super()
	$Column/Items/Resume.pressed.connect(close)
	$Column/Items/SkipSortie.pressed.connect(_on_skip)
	$Column/Items/Settings.pressed.connect(_open_page.bind(&"Settings"))
	$Column/Items/Controls.pressed.connect(_open_page.bind(&"Controls"))
	$Column/Items/Title.pressed.connect(_leave.bind("Выйти в меню", title_requested.emit))
	$Column/Items/Quit.pressed.connect(_leave.bind("Выйти из игры", _quit))
	$Column/Items/Quit.visible = not OS.has_feature("web")


func open() -> void:
	show_modal()
	$Column/Items/SkipSortie.visible = get_tree().get_first_node_in_group("sortie") != null
	_note.text = describe_progress()
	_focus_first()


func close() -> void:
	_pages.close()
	hide_modal()
	GameState.save_game()


func _on_back() -> void:
	close()


## Вылазку можно не играть: её исход решит качество меча.
func _on_skip() -> void:
	close()
	get_tree().call_group("sortie", "skip")


## Спрашивает, только если есть что терять.
func _leave(action: String, on_confirmed: Callable) -> void:
	if get_tree().get_first_node_in_group("sortie"):
		_confirm("Бой не сохраняется, его придётся начать заново.", action, on_confirmed)
	elif GameState.active_order:
		_confirm("Прогресс сохранён, но начатая работа пропадёт. Заказ останется на доске, если он сюжетный.", action, on_confirmed)
	else:
		on_confirmed.call()


func _quit() -> void:
	GameState.save_game()
	get_tree().quit()
