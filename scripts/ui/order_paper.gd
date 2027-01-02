class_name OrderPaper
extends Control
## Заказ на доске: старый лист, прибитый гвоздём. Висит чуть криво,
## под курсором выпрямляется и выходит вперёд.

signal taken(order: OrderData)

const SHEETS: Array[Texture2D] = [
	preload("res://assets/ui/board/paper_0.png"),
	preload("res://assets/ui/board/paper_1.png"),
	preload("res://assets/ui/board/paper_2.png"),
	preload("res://assets/ui/board/paper_3.png"),
]
const NAIL := preload("res://assets/ui/board/nail.png")
const SEAL := preload("res://assets/ui/board/seal.png")
const TILTS: Array[float] = [-1.6, 1.1, -0.7, 1.9, -1.2, 0.8]
const PADDING := Vector2(31, 54)
const HOVER_SCALE := 1.04

var _tilt := 0.0
var _tween: Tween


func setup(order: OrderData, index: int, paper_size: Vector2) -> void:
	size = paper_size
	pivot_offset = Vector2(size.x * 0.5, 34)
	_tilt = deg_to_rad(TILTS[index % TILTS.size()])
	rotation = _tilt
	_add_picture(SHEETS[index % SHEETS.size()], Vector2.ZERO, size)
	_add_picture(NAIL, pivot_offset - Vector2(18, 18), Vector2(36, 36))
	_add_text(order)
	if order == Story.get_order() or Renown.is_special(order):
		_add_picture(SEAL, Vector2(size.x - 92, size.y - 176), Vector2(64, 64))
	mouse_entered.connect(_lean.bind(0.0, HOVER_SCALE, 1))
	mouse_exited.connect(_lean.bind(_tilt, 1.0, 0))


func _add_text(order: OrderData) -> void:
	var rows := VBoxContainer.new()
	rows.position = PADDING
	rows.size = Vector2(size.x - PADDING.x * 2.0, size.y - PADDING.y - 46)
	rows.add_theme_constant_override("separation", 3)
	rows.mouse_filter = MOUSE_FILTER_PASS
	add_child(rows)

	rows.add_child(_wrapped(order.recipe.item_name, 25, UIKit.INK))
	var customer := order.customer_name
	var is_story := order == Story.get_order()
	if is_story:
		customer += ", сюжет"
	elif Errands.is_errand_order(order):
		customer += ", поручение"
	elif order.id == Renown.FAIR_ID:
		customer += ", ярмарка"
	elif Renown.is_special(order):
		customer += ", большой заказ"
	rows.add_child(_wrapped(customer, 18, UIKit.INK_RED if is_story else UIKit.INK_MUTED))
	var note := _wrapped("«%s»" % order.get_note(), 20 if size.x > 240.0 else 17, UIKit.INK)
	note.size_flags_vertical = SIZE_EXPAND_FILL
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rows.add_child(note)

	var material := order.recipe.metal_type.display_name
	if order.recipe.ingots > 1:
		material += " ×%d" % order.recipe.ingots
	rows.add_child(UIKit.label(material, 18, UIKit.INK_MUTED))
	if order.wish:
		rows.add_child(_wrapped("Просит: %s, +%d%%" % [Design.get_wish_text(order.recipe, order.wish), GameState.WISH_RATE * 100.0], 17, UIKit.INK_RED))
	rows.add_child(UIKit.label("Качество от %d%%" % order.required_quality, 18, UIKit.INK_MUTED))
	if order.days > 0:
		rows.add_child(UIKit.label("Срок: %s" % order.get_deadline_text(), 18, UIKit.INK_MUTED))
	var reward := "%d монет" % order.reward
	if order.id == Renown.FAIR_ID:
		reward = "До %d монет" % order.reward
	elif order.is_on_time():
		reward += ", в срок +%d" % roundi(order.reward * GameState.RUSH_RATE)
	if order.recipe.is_unique_unsellable:
		reward = "Не продаётся"
	rows.add_child(UIKit.label(reward, 22, UIKit.INK_GREEN))
	if order == GameState.active_order:
		_add_stamp(rows)
		return
	var take := UIKit.button("Взяться", func() -> void: taken.emit(order))
	take.theme_type_variation = &"InkButton"
	rows.add_child(take)


## Контейнер выпрямляет свои части, поэтому штамп лежит в пустом месте под кнопку.
func _add_stamp(rows: VBoxContainer) -> void:
	var place := Control.new()
	place.custom_minimum_size.y = 38
	rows.add_child(place)
	var stamp := UIKit.label("В РАБОТЕ", 22, UIKit.INK_RED)
	stamp.add_theme_stylebox_override("normal", get_theme_stylebox("stamp", "InkButton"))
	stamp.rotation = -0.09
	stamp.position = Vector2(8, 6)
	place.add_child(stamp)


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var label := UIKit.label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _add_picture(texture: Texture2D, at: Vector2, picture_size: Vector2) -> void:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.position = at
	picture.size = picture_size
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(picture)


func _lean(angle: float, zoom: float, layer: int) -> void:
	z_index = layer
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "rotation", angle, 0.25)
	_tween.tween_property(self, "scale", Vector2.ONE * zoom, 0.25)
