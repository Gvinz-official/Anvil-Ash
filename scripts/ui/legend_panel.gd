class_name LegendPanel
extends CanvasLayer
## Финал истории о легендарном клинке; дальше игра идёт без конца.

@onready var _stats: Label = $Center/Panel/Margin/Rows/Stats
@onready var _continue: Button = $Center/Panel/Margin/Rows/Continue


func _ready() -> void:
	visible = false
	_continue.pressed.connect(close)


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_stats.text = "Качество %d%%   Попыток: %d   Дней в кузнице: %d   Репутация: %d" % [
		GameState.legend_quality, GameState.legend_attempts, GameState.day, GameState.reputation
	]


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Браузер захватывает курсор с задержкой: запрос мог сработать уже при открытом окне.
func _process(_delta: float) -> void:
	if visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
