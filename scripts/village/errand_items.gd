class_name ErrandItems
extends Node3D
## Раскладывает по деревне вещи, которые просили найти.

@export var item_scene: PackedScene


func _ready() -> void:
	Errands.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var lying := {}
	for item: ErrandItem in get_children():
		if Errands.active.has(item.errand.id) and item.spot not in Errands.get_found(item.errand):
			lying["%s_%d" % [item.errand.id, item.spot]] = true
		else:
			item.queue_free()
	for errand in Errands.get_active():
		if errand.kind != ErrandData.Kind.FIND:
			continue
		for i in errand.spots.size():
			if i in Errands.get_found(errand) or lying.has("%s_%d" % [errand.id, i]):
				continue
			var item: ErrandItem = item_scene.instantiate()
			item.setup(errand, i)
			add_child(item)
