class_name DesignPanel
extends ModalPanel
## Эскиз перед ковкой: форма, отделка, камень, узор и клеймо. Вещь видно сразу.

const WORKPIECE := preload("res://scenes/Workpiece.tscn")
const SPIN := 0.5
## Какую долю кадра занимает вещь.
const FILL := 0.92

var _order: OrderData
var _style := {}
var _on_done: Callable
var _item: Workpiece

@onready var _title: Label = $Center/Panel/Columns/Rows/Title
@onready var _wish: Label = $Center/Panel/Columns/Rows/Wish
@onready var _options: GridContainer = $Center/Panel/Columns/Rows/Options
@onready var _footer: HBoxContainer = $Center/Panel/Columns/Rows/Footer
@onready var _turntable: Node3D = $Center/Panel/Columns/View/Viewport/Turntable
@onready var _camera: Camera3D = $Center/Panel/Columns/View/Viewport/Camera
@onready var _paper: AudioStreamPlayer = $Paper


func _ready() -> void:
	super()
	var start := UIKit.button("К горну", confirm)
	start.theme_type_variation = &"Sign"
	var cancel := UIKit.button("Отложить", close)
	cancel.theme_type_variation = &"Sign"
	_footer.add_child(start)
	_footer.add_child(cancel)


func open(order: OrderData, on_done: Callable) -> void:
	_order = order
	_on_done = on_done
	_style = (GameState.sketches.get(order.recipe.id, {}) as Dictionary).duplicate()
	for key: StringName in Design.get_options(order.recipe):
		if not _style.has(key):
			_style[key] = 0
	# Пожелание заказчика сразу на эскизе: его можно поменять, но не забыть.
	_style.merge(order.wish, true)
	_title.text = order.recipe.item_name
	_wish.text = "%s просит: %s (+%d%%)" % [
		order.customer_name, Design.get_wish_text(order.recipe, order.wish), GameState.WISH_RATE * 100.0
	] if order.wish else "Особых пожеланий нет, решайте сами"
	show_modal()
	_paper.play()
	_build_options()
	_show_item()
	(_footer.get_child(0) as Button).grab_focus()


func confirm() -> void:
	GameState.sketches[_order.recipe.id] = _style.duplicate()
	hide_modal()
	_clear_item()
	_on_done.call(_style)


func close() -> void:
	hide_modal()
	_clear_item()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventKey and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		confirm()


func _process(delta: float) -> void:
	super(delta)
	if visible:
		_turntable.rotate_y(SPIN * delta)


func _build_options() -> void:
	UIKit.clear(_options)
	var all := Design.get_options(_order.recipe)
	for key: StringName in all:
		_add_row(Design.TITLES[key], all[key], _style[key], _on_picked.bind(key))
	_add_row("Клеймо", Design.EMBLEMS, GameState.emblem, _on_emblem)


func _add_row(title: String, names: Array, current: int, on_picked: Callable) -> void:
	_options.add_child(UIKit.label(title, 19, UIKit.INK))
	var picker := OptionButton.new()
	for text: String in names:
		picker.add_item(text)
	picker.select(current)
	picker.custom_minimum_size.x = 240
	picker.item_selected.connect(on_picked)
	_options.add_child(picker)


func _on_picked(index: int, key: StringName) -> void:
	_style[key] = index
	_show_item()


func _on_emblem(index: int) -> void:
	GameState.emblem = index
	_show_item()


func _show_item() -> void:
	_clear_item()
	_item = WORKPIECE.instantiate()
	_item.setup(_order.recipe)
	_item.style = _style.duplicate()
	_item.engraving_progress = 1.0
	_item.finish()
	_turntable.add_child(_item)
	_item.remove_from_group("workpieces")
	var box := _item.get_full_bounds()
	_item.position = -box.get_center()
	var radius := maxf(box.size.length() * 0.5, 0.01)
	var distance := radius / sin(deg_to_rad(_camera.fov * 0.5)) / FILL * 0.9
	_camera.look_at_from_position(Vector3(0.0, 0.62, 0.78) * distance, Vector3.ZERO)


func _clear_item() -> void:
	if _item:
		_item.queue_free()
		_item = null
