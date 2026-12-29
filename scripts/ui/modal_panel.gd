class_name ModalPanel
extends CanvasLayer
## Общее для окон поверх игры: пауза и свободный курсор, пока окно открыто.


func _ready() -> void:
	visible = false
	add_to_group("modals")


## Браузер захватывает курсор с задержкой: запрос мог сработать уже при открытом окне.
func _process(_delta: float) -> void:
	if visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func show_modal() -> void:
	visible = true
	get_tree().call_group("hud_hints", "hide")
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func hide_modal() -> void:
	visible = false
	for panel: CanvasLayer in get_tree().get_nodes_in_group("modals"):
		if panel.visible:
			return
	get_tree().paused = false
	get_tree().call_group("hud_hints", "show")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
