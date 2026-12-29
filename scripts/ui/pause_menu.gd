class_name PauseMenu
extends ModalPanel
## Титульный экран и пауза: управление, настройки, сброс прогресса.

signal closed

@onready var _play: Button = $Center/Panel/Margin/Rows/Play
@onready var _sensitivity: HSlider = $Center/Panel/Margin/Rows/Settings/Sensitivity
@onready var _volume: HSlider = $Center/Panel/Margin/Rows/Settings/Volume
@onready var _music: HSlider = $Center/Panel/Margin/Rows/Settings/Music
@onready var _graphics: OptionButton = $Center/Panel/Margin/Rows/Settings/Graphics
@onready var _fullscreen: CheckButton = $Center/Panel/Margin/Rows/Settings/Fullscreen
@onready var _reset: Button = $Center/Panel/Margin/Rows/Buttons/Reset
@onready var _skip: Button = $Center/Panel/Margin/Rows/Buttons/SkipSortie
@onready var _quit: Button = $Center/Panel/Margin/Rows/Buttons/Quit


func _ready() -> void:
	super()
	_play.pressed.connect(close)
	_reset.pressed.connect(_on_reset)
	_skip.pressed.connect(_on_skip)
	_quit.pressed.connect(func() -> void: get_tree().quit())
	# В браузере закрывать нечего.
	_quit.visible = not OS.has_feature("web")
	_sensitivity.value_changed.connect(func(v: float) -> void: GameState.mouse_sensitivity = v)
	_volume.value_changed.connect(func(v: float) -> void: GameState.volume = v)
	_music.value_changed.connect(func(v: float) -> void: Music.volume = v)
	_graphics.item_selected.connect(func(i: int) -> void: Graphics.quality = i)
	_fullscreen.toggled.connect(func(on: bool) -> void: Graphics.fullscreen = on)


func open(is_title: bool = false) -> void:
	show_modal()
	_play.text = "Начать" if is_title else "Продолжить"
	_reset.text = "Новая игра"
	_skip.visible = get_tree().get_first_node_in_group("sortie") != null
	_sensitivity.set_value_no_signal(GameState.mouse_sensitivity)
	_volume.set_value_no_signal(GameState.volume)
	_music.set_value_no_signal(Music.volume)
	_graphics.select(Graphics.quality)
	_fullscreen.set_pressed_no_signal(Graphics.fullscreen)


func close() -> void:
	hide_modal()
	GameState.save_game()
	closed.emit()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Вылазку можно не играть: её исход решит качество меча.
func _on_skip() -> void:
	close()
	get_tree().call_group("sortie", "skip")


## Второе нажатие подтверждает потерю прогресса.
func _on_reset() -> void:
	if _reset.text == "Новая игра":
		_reset.text = "Стереть прогресс?"
		return
	GameState.reset_progress()
	get_tree().paused = false
	get_tree().reload_current_scene()
