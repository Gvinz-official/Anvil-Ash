class_name GoodsShelf
extends Station
## Полка у прилавка: здесь лежат вещи из партий, пока их не раскупят.

const WORKPIECE := preload("res://scenes/Workpiece.tscn")
## Доски полки и место на каждой: два вида изделий рядом.
const BOARDS: Array[float] = [1.3, 0.87, 0.44]
const SECTION := Vector2(0.58, 0.34)
## Следующий слой кладут чуть утопив в предыдущий: шлемы входят друг в друга.
const NESTING := 0.45
const GAP := 0.012

## id рецепта -> Array[Node3D], последнюю вещь забирают первой.
var _goods := {}
## id рецепта -> номер места.
var _sections := {}


func _ready() -> void:
	GameState.stock_changed.connect(_refresh)
	_refresh()


func get_prompt(_player: Player) -> String:
	return ""


func interact(_player: Player) -> void:
	pass


func get_status() -> String:
	var parts: PackedStringArray = []
	for id: StringName in GameState.stock:
		parts.append("%s: %d" % [GameState.get_recipe(id).item_name.to_lower(), GameState.stock[id]])
	if not parts.is_empty():
		return "На полке %s" % ", ".join(parts)
	return "Партия ещё куётся, будет утром" if GameState.jobs else "Полка пуста. Партии заказывают у прилавка"


func _refresh() -> void:
	for id: StringName in _goods.keys():
		var items: Array = _goods[id]
		while items.size() > GameState.stock.get(id, 0):
			(items.pop_back() as Node).queue_free()
		if items.is_empty():
			_goods.erase(id)
			_sections.erase(id)
	for id: StringName in GameState.stock:
		if not _goods.has(id):
			_goods[id] = []
			_sections[id] = _find_free_section()
		while (_goods[id] as Array).size() < GameState.stock[id]:
			_add_item(id)


func _find_free_section() -> int:
	var i := 0
	while i in _sections.values():
		i += 1
	return i


func _add_item(id: StringName) -> void:
	var section: int = _sections[id]
	var item: Workpiece = WORKPIECE.instantiate()
	item.setup(GameState.get_recipe(id))
	item.finish(GameState.certified.get(id, 100.0))
	_slot.add_child(item)
	# Товар уже не заготовка: ни подсказки, ни стеллаж его не считают.
	item.remove_from_group("workpieces")
	item.set_process(false)
	var items: Array = _goods[id]
	# Седьмой и восьмой вид на полку не помещаются, они лежат под прилавком.
	item.visible = section < BOARDS.size() * 2
	var box := item.get_full_bounds()
	var across := maxi(int(SECTION.x / (box.size.x + GAP)), 1)
	var deep := maxi(int(SECTION.y / (box.size.z + GAP)), 1)
	var place := items.size() % (across * deep)
	var layer := items.size() / (across * deep)
	var cell := Vector2(SECTION.x / across, SECTION.y / deep)
	var corner := Vector3((section % 2 - 0.5) * SECTION.x, BOARDS[(section / 2) % BOARDS.size()], 0.0)
	var flat := Vector3(
		(place % across + 0.5) * cell.x - SECTION.x * 0.5, 0.0,
		(place / across + 0.5) * cell.y - SECTION.y * 0.5
	)
	var step := box.size.y * (NESTING if box.size.y > 0.08 else 1.0)
	item.position = corner + flat - box.get_center() * Vector3(1, 0, 1) + Vector3.UP * (layer * step - box.position.y)
	item.rotation.y = 0.05 * sin(items.size() * 2.4 + section)
	items.append(item)
