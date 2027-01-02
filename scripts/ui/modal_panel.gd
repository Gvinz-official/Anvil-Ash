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
	# С геймпада по кнопкам ходят выделением, поэтому что-то всегда должно быть выделено.
	if visible and Controls.uses_gamepad and get_viewport().gui_get_focus_owner() == null:
		for button: BaseButton in find_children("*", "BaseButton", true, false):
			if button.is_visible_in_tree() and not button.disabled:
				button.grab_focus()
				break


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
