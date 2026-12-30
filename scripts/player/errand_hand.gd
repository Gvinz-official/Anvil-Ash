class_name ErrandHand
extends Node3D
## Вещь из поручения в левой руке: пирог, узелок, находка.

var _shown: ErrandData


func _ready() -> void:
	Errands.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var held: ErrandData = null
	for errand in Errands.get_active():
		if errand.kind != ErrandData.Kind.FORGE and Errands.has_item(errand):
			held = errand
	if held == _shown:
		return
	_shown = held
	for child in get_children():
		child.queue_free()
	if held:
		add_child(held.item_model.instantiate())
