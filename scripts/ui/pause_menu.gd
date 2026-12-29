class_name PauseMenu
extends CanvasLayer
## Титульный экран и пауза: управление, настройки, сброс прогресса.

@onready var _play: Button = $Center/Panel/Margin/Rows/Play
@onready var _sensitivity: HSlider = $Center/Panel/Margin/Rows/Settings/Sensitivity
@onready var _volume: HSlider = $Center/Panel/Margin/Rows/Settings/Volume
@onready var _reset: Button = $Center/Panel/Margin/Rows/Buttons/Reset
@onready var _quit: Button = $Center/Panel/Margin/Rows/Buttons/Quit


func _ready() -> void:
	visible = false
	_play.pressed.connect(close)
	_reset.pressed.connect(_on_reset)
	_quit.pressed.connect(func() -> void: get_tree().quit())
	# В браузере закрывать нечего.
	_quit.visible = not OS.has_feature("web")
	_sensitivity.value_changed.connect(func(v: float) -> void: GameState.mouse_sensitivity = v)
	_volume.value_changed.connect(func(v: float) -> void: GameState.volume = v)


func open(is_title: bool = false) -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_play.text = "Начать" if is_title else "Продолжить"
	_reset.text = "Новая игра"
	_sensitivity.set_value_no_signal(GameState.mouse_sensitivity)
	_volume.set_value_no_signal(GameState.volume)


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameState.save_game()


## Браузер захватывает курсор с задержкой: запрос мог сработать уже при открытом окне.
func _process(_delta: float) -> void:
	if visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Второе нажатие подтверждает потерю прогресса.
func _on_reset() -> void:
	if _reset.text == "Новая игра":
		_reset.text = "Стереть прогресс?"
		return
	GameState.reset_progress()
	get_tree().paused = false
	get_tree().reload_current_scene()
