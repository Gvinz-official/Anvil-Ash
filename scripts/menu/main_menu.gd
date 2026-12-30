class_name MainMenu
extends MenuScreen
## Главное меню. Мир за ним живёт: камеру водит MenuStage.

signal continue_requested
signal new_game_requested

@onready var _continue: Button = $Column/Items/Continue


func _ready() -> void:
	super()
	_continue.pressed.connect(continue_requested.emit)
	$Column/Items/NewGame.pressed.connect(_on_new_game)
	$Column/Items/Settings.pressed.connect(_open_page.bind(&"Settings"))
	$Column/Items/Controls.pressed.connect(_open_page.bind(&"Controls"))
	$Column/Items/Quit.pressed.connect(func() -> void: get_tree().quit())
	# В браузере закрывать нечего.
	$Column/Items/Quit.visible = not OS.has_feature("web")
	$Version.text = "Версия %s" % ProjectSettings.get_setting("application/config/version")


## В отличие от паузы мир не останавливает.
func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_continue.visible = GameState.has_progress()
	_note.visible = _continue.visible
	_note.text = describe_progress()
	_focus_first()


func _on_new_game() -> void:
	if not GameState.has_progress():
		new_game_requested.emit()
		return
	_confirm(
		"Начать сначала? Прежний прогресс сотрётся: %s" % describe_progress().replace("\n", ". "),
		"Стереть и начать", new_game_requested.emit
	)
