class_name LegendPanel
extends ModalPanel
## Финал кампании; дальше игра идёт без конца.

@onready var _epilogue: Label = $Center/Panel/Margin/Rows/Epilogue
@onready var _stats: Label = $Center/Panel/Margin/Rows/Stats
@onready var _continue: Button = $Center/Panel/Margin/Rows/Continue


func _ready() -> void:
	super()
	_continue.pressed.connect(close)


func open() -> void:
	show_modal()
	_epilogue.text = Story.get_epilogue()
	_stats.text = "Качество клинка %d%%   Попыток: %d   Дней в кузнице: %d   Репутация: %d" % [
		GameState.legend_quality, GameState.legend_attempts, GameState.day, GameState.reputation
	]


func close() -> void:
	hide_modal()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
