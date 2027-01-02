extends Node
## Цели после Звёздного клинка: большие заказы замка и ярмарка кузнецов.

## Заказы замка по порядку; следующий приходит утром после сданного.
const COMMISSIONS: Array[OrderData] = [
	preload("res://data/orders/castle_axe.tres"),
	preload("res://data/orders/castle_coif.tres"),
	preload("res://data/orders/castle_sword.tres"),
	preload("res://data/orders/castle_crown.tres"),
]
const THANKS: Array[String] = [
	"Топор уже висит в караульной. Часовые спорят, кому с ним стоять.",
	"Рута надела капюшон и не сняла до вечера. Говорит, ни одно кольцо не звякнуло.",
	"Меч вынесли на двор, и стало тихо. Кай сказал, что узнал бы эту руку из сотни.",
	"Венец лёг как влитой. Отныне на вашей вывеске можно писать: придворный кузнец.",
]
const HERALD := "Гонец из замка"
const JUDGE := "Ярмарочный судья"
## Ярмарка бывает каждый шестой день, когда о кузнице уже знают.
const FAIR_PERIOD := 6
const FAIR_REPUTATION := 4
const FAIR_ID := &"fair"
const PRIZES: Array[int] = [300, 140, 60]
const RIVALS: Array[String] = ["Мастер Ерофей с Заречья", "Братья Молотовы", "Тётка Прасковья, серебряных дел"]

signal changed

var commission: int = 0
var commission_day: int = 0
var cups: int = 0
var fair_day: int = 0
var _fair: OrderData


func is_court_smith() -> bool:
	return commission >= COMMISSIONS.size()


func is_fair_day() -> bool:
	return GameState.day % FAIR_PERIOD == 0 and GameState.reputation >= FAIR_REPUTATION and fair_day != GameState.day


## Особый заказ на сегодня или null. Ярмарка важнее: она на один день.
func get_order() -> OrderData:
	if is_fair_day():
		if _fair == null or _fair.posted_day != GameState.day:
			_fair = _make_fair_order()
		return _fair
	if Story.get_chapter() == null and not is_court_smith() and commission_day < GameState.day:
		return COMMISSIONS[commission]
	return null


func is_special(order: OrderData) -> bool:
	return order != null and (order.id == FAIR_ID or order in COMMISSIONS)


func _make_fair_order() -> OrderData:
	var rng := RandomNumberGenerator.new()
	rng.seed = GameState.day * 7919
	var choice := GameState.get_unlocked_recipes()
	var order := OrderData.new()
	order.id = FAIR_ID
	order.customer_name = JUDGE
	order.recipe = choice[rng.randi() % choice.size()]
	order.note = "Состязание кузнецов! Одна вещь от мастера, до вечера. Смотрим на качество, полировку и узор."
	order.required_quality = 50.0
	order.reward = PRIZES[0]
	order.days = 1
	order.posted_day = GameState.day
	return order


## Сдаёт особый заказ и возвращает реплики, которые услышит игрок.
func complete(order: OrderData, quality: float, item: Workpiece) -> Array[StoryPage]:
	var pages := _judge(quality, item) if order.id == FAIR_ID else _deliver(order, quality, item)
	changed.emit()
	return pages


func _deliver(order: OrderData, quality: float, item: Workpiece) -> Array[StoryPage]:
	var payment := GameState.get_payment(order, quality, item)
	GameState.earn(payment, 3)
	var text := THANKS[commission]
	commission += 1
	commission_day = GameState.day
	return [_page(HERALD, text), _page(HERALD, "Вот плата: %d монет." % payment)]


## Очки ярмарки: качество и всё, что бросается в глаза.
static func get_score(quality: float, item: Workpiece) -> float:
	var score := quality
	if item.stage_scores.has("polishing"):
		score += 4.0
	if item.is_engraved():
		score += 6.0 * item.engraving_quality
	return score


func _judge(quality: float, item: Workpiece) -> Array[StoryPage]:
	fair_day = GameState.day
	var mine := get_score(quality, item)
	var rng := RandomNumberGenerator.new()
	rng.seed = GameState.day * 104729
	var place := 0
	var lines: PackedStringArray = []
	for rival in RIVALS:
		# С каждым кубком соперники готовятся серьёзнее.
		var score := rng.randf_range(58.0, 84.0) + minf(cups * 2.0, 14.0)
		lines.append("%s — %d" % [rival, score])
		if score > mine:
			place += 1
	var pages: Array[StoryPage] = [_page(JUDGE, "Очки такие. %s. Ваша работа — %d." % [". ".join(lines), mine])]
	if place == 0:
		cups += 1
		pages.append(_page(JUDGE, "Первое место! Кубок ваш и %d монет к нему. Поставьте на видное место." % PRIZES[0]))
	elif place < PRIZES.size():
		pages.append(_page(JUDGE, "%s место, %d монет. Через %d дней приезжайте снова." % [["", "Второе", "Третье"][place], PRIZES[place], FAIR_PERIOD]))
	else:
		pages.append(_page(JUDGE, "Сегодня без приза. Судьи советуют: ровнее удар и полировка, её видно издалека."))
	GameState.earn(PRIZES[place] if place < PRIZES.size() else 0, maxi(3 - place, 1))
	return pages


func _page(speaker: String, text: String) -> StoryPage:
	var page := StoryPage.new()
	page.speaker = speaker
	page.text = text
	return page


func reset() -> void:
	commission = 0
	commission_day = 0
	cups = 0
	fair_day = 0
	changed.emit()


func write_save(file: ConfigFile) -> void:
	for key: String in ["commission", "commission_day", "cups", "fair_day"]:
		file.set_value("renown", key, get(key))


func read_save(file: ConfigFile) -> void:
	for key: String in ["commission", "commission_day", "cups", "fair_day"]:
		set(key, file.get_value("renown", key, 0))
	changed.emit()
