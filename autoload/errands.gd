extends Node
## Поручения жителей: кто что просит, что уже взято, найдено и сделано.

signal changed

const MAX_ACTIVE := 3

const ALL: Array[ErrandData] = [
	preload("res://data/errands/nail.tres"),
	preload("res://data/errands/pie.tres"),
	preload("res://data/errands/hinge.tres"),
	preload("res://data/errands/bell.tres"),
	preload("res://data/errands/herbs.tres"),
	preload("res://data/errands/bundle.tres"),
	preload("res://data/errands/helmet.tres"),
	preload("res://data/errands/pledge.tres"),
	preload("res://data/errands/debt.tres"),
]
const DAY := preload("res://data/atmosphere/day.tres")
const COIN := preload("res://assets/audio/coin.wav")
const PICK_UP := preload("res://assets/audio/metal_click.wav")

## id -> номера уже подобранных мест.
var active: Dictionary = {}
var done: Array = []
## Жители на улице: в дождь, ночью и в осаду просить некому.
var is_street_busy := true:
	set(value):
		if is_street_busy != value:
			is_street_busy = value
			changed.emit()

var _orders := {}
var _sound := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sound.volume_db = -6.0
	add_child(_sound)
	# Предложения зависят от главы.
	Story.changed.connect(changed.emit)


func get_active() -> Array[ErrandData]:
	return ALL.filter(func(e: ErrandData) -> bool: return active.has(e.id))


func is_done(id: StringName) -> bool:
	return id in done


## Поручения, которые сейчас можно взять.
func get_offers() -> Array[ErrandData]:
	if active.size() >= MAX_ACTIVE:
		return []
	return ALL.filter(_is_available)


func get_offer(giver: String) -> ErrandData:
	for errand in get_offers():
		if errand.giver == giver:
			return errand
	return null


func get_active_from(giver: String) -> ErrandData:
	for errand in get_active():
		if errand.giver == giver:
			return errand
	return null


## Поручение, которое можно закрыть, отдав этому жителю вещь; item — изделие в руках игрока.
func get_delivery(receiver: String, item: Workpiece) -> ErrandData:
	for errand in get_active():
		if errand.get_receiver() == receiver and is_ready(errand, item):
			return errand
	return null


## Кузнечное поручение, по которому этот житель ждёт изделие item, даже если оно пока не годится.
func get_expected(receiver: String, item: Workpiece) -> ErrandData:
	for errand in get_active():
		if item and errand.get_receiver() == receiver and errand.recipe == item.recipe:
			return errand
	return null


func is_ready(errand: ErrandData, item: Workpiece) -> bool:
	match errand.kind:
		ErrandData.Kind.FORGE:
			return item != null and item.recipe == errand.recipe and get_refusal(errand, item).is_empty()
		ErrandData.Kind.FIND:
			return get_found(errand).size() >= errand.spots.size()
	return true


## Почему житель не возьмёт изделие; пустая строка — возьмёт.
func get_refusal(errand: ErrandData, item: Workpiece) -> String:
	if item.is_scrap():
		return "Это уже не починишь. Попробуй ещё раз, я подожду."
	if not item.is_tested:
		return "А на стенде проверял? Сначала проверь, потом неси."
	if item.get_quality() < errand.required_quality:
		return "Качество тут %d%%, а надо хотя бы %d%%. Не обижайся, мне с этим жить." % [
			item.get_quality(), errand.required_quality
		]
	return ""


func get_found(errand: ErrandData) -> Array:
	return active.get(errand.id, [])


## Вещь поручения уже у игрока.
func has_item(errand: ErrandData) -> bool:
	return errand.kind == ErrandData.Kind.DELIVER or not get_found(errand).is_empty()


func accept(errand: ErrandData) -> void:
	active[errand.id] = []
	if errand.kind == ErrandData.Kind.FORGE:
		var order := get_order(errand)
		GameState.board.append(order)
		GameState.board_changed.emit()
		if GameState.active_order == null:
			GameState.active_order = order
	elif errand.kind == ErrandData.Kind.DELIVER:
		_play(PICK_UP)
	changed.emit()
	GameState.save_game()


func pick_up(errand: ErrandData, spot: int) -> void:
	var found := get_found(errand)
	if spot in found or not active.has(errand.id):
		return
	found.append(spot)
	_play(PICK_UP)
	if is_ready(errand, null):
		GameState.notified.emit("%s: %s" % [errand.item_name, errand.goal_ready])
	else:
		GameState.notified.emit("%s: %d из %d" % [errand.item_name, found.size(), errand.spots.size()])
	changed.emit()
	GameState.save_game()


func complete(errand: ErrandData) -> void:
	active.erase(errand.id)
	done.append(errand.id)
	if errand.kind == ErrandData.Kind.FORGE:
		var order := get_order(errand)
		GameState.board.erase(order)
		if GameState.active_order == order:
			GameState.active_order = null
		GameState.board_changed.emit()
	_play(COIN)
	var prize := "репутация +%d" % errand.reputation
	if errand.reward > 0:
		prize = "+%d монет, %s" % [errand.reward, prize]
	GameState.notified.emit("Поручение выполнено: %s" % prize)
	GameState.earn(errand.reward, errand.reputation)
	changed.emit()
	GameState.save_game()


## Кузнечное поручение висит на доске рядом с заказами: по нему выдают заготовку.
func get_order(errand: ErrandData) -> OrderData:
	if not _orders.has(errand.id):
		var order := OrderData.new()
		order.id = StringName("errand_%s" % errand.id)
		order.customer_name = errand.giver
		order.note = errand.waiting
		order.recipe = errand.recipe
		order.required_quality = errand.required_quality
		order.reward = errand.reward
		order.atmosphere = DAY
		_orders[errand.id] = order
	return _orders[errand.id]


func get_active_orders() -> Array[OrderData]:
	var orders: Array[OrderData] = []
	for errand in get_active():
		if errand.kind == ErrandData.Kind.FORGE:
			orders.append(get_order(errand))
	return orders


func is_errand_order(order: OrderData) -> bool:
	return order in _orders.values()


func get_later_lines(giver: String) -> PackedStringArray:
	var lines: PackedStringArray = []
	for errand in ALL:
		if errand.giver == giver and is_done(errand.id) and errand.later:
			lines.append(errand.later)
	return lines


## Список дел для HUD; пока дел нет — кто ждёт помощи.
func get_summary() -> String:
	var lines: PackedStringArray = []
	for errand in get_active():
		var goal := errand.goal
		if errand.kind == ErrandData.Kind.FIND:
			if is_ready(errand, null):
				goal = errand.goal_ready
			elif errand.spots.size() > 1:
				goal += " (%d из %d)" % [get_found(errand).size(), errand.spots.size()]
		lines.append("%s: %s" % [errand.giver, goal])
	if lines.is_empty() and is_street_busy:
		var names: PackedStringArray = []
		var guest := Story.get_chapter().visitor_name if Story.get_chapter() else ""
		for errand in get_offers():
			if errand.giver != guest:
				names.append(errand.giver)
		if not names.is_empty():
			lines.append("В деревне ждут помощи: %s" % ", ".join(names))
	return "\n".join(lines)


func reset() -> void:
	active = {}
	done = []
	changed.emit()


func write_save(file: ConfigFile) -> void:
	file.set_value("errands", "active", active)
	file.set_value("errands", "done", done)


func read_save(file: ConfigFile) -> void:
	active = file.get_value("errands", "active", {})
	done = file.get_value("errands", "done", [])
	changed.emit()


func _is_available(errand: ErrandData) -> bool:
	if active.has(errand.id) or is_done(errand.id):
		return false
	if Story.index < errand.first_chapter or Story.index > errand.last_chapter:
		return false
	if errand.after and not is_done(errand.after):
		return false
	# Ковать сразу для двоих не просят.
	return errand.kind != ErrandData.Kind.FORGE or get_active_orders().is_empty()


func _play(stream: AudioStream) -> void:
	_sound.stream = stream
	_sound.play()
