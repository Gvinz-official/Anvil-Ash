extends Node
## Ход кампании: текущая глава, сделанный выбор, качество сюжетных заказов.
## После последней главы get_chapter() возвращает null, и игра становится песочницей.

signal changed

const CHAPTERS: Array[StoryChapter] = [
	preload("res://data/story/chapter_1.tres"),
	preload("res://data/story/chapter_2.tres"),
	preload("res://data/story/chapter_3.tres"),
	preload("res://data/story/chapter_4.tres"),
	preload("res://data/story/chapter_5.tres"),
	preload("res://data/story/chapter_6.tres"),
	preload("res://data/story/chapter_7.tres"),
	preload("res://data/story/chapter_8.tres"),
]
const SAVED_KEYS: Array[String] = ["index", "order_done", "intro_seen", "flags", "qualities", "sortie_sword", "start_day"]
## Сколько бойцов вернулось с вылазки, словами.
const COUNTS: Array[String] = [
	"никто", "один", "двое", "трое", "четверо", "пятеро", "шестеро", "семеро", "восемь", "все девять",
]

var index: int = 0
## Заказ главы сдан; следующая глава начнётся утром.
var order_done: bool = false
var intro_seen: bool = false
## День, когда началась глава: от него считается срок её заказа.
var start_day: int = 1
var flags: Dictionary = {}
var qualities: Array = []
## Качество меча, с которым ждёт вылазка; меньше нуля — вылазки нет.
var sortie_sword: float = -1.0


func get_chapter() -> StoryChapter:
	return CHAPTERS[index] if index < CHAPTERS.size() else null


## Заказ главы для доски или null, если он сдан или кампания пройдена.
func get_order() -> OrderData:
	var chapter := get_chapter()
	return chapter.order if chapter and not order_done else null


## Атмосфера главы, которая остановила часы, или null.
func get_mood() -> AtmospherePreset:
	var chapter := get_chapter()
	return chapter.order.atmosphere if chapter and chapter.holds_time and not order_done else null


## Погода главы на утро, день, вечер и ночь; пусто — обычная.
func get_sky() -> Array[AtmospherePreset]:
	var chapter := get_chapter()
	if chapter and not order_done:
		return chapter.sky
	return []


## Чем глава запоминается: этот вид стоит за главным меню. null — ничем особенным.
func get_portrait() -> AtmospherePreset:
	var order := get_order()
	return order.atmosphere if order else null


## Вызывается утром, до обновления доски.
func advance() -> void:
	if get_chapter() == null or not order_done:
		return
	index += 1
	start_day = GameState.day
	order_done = false
	intro_seen = false
	changed.emit()


## Реплики утренней сцены; второй раз за главу не повторяются.
func take_intro() -> Array[StoryPage]:
	var chapter := get_chapter()
	if chapter == null or intro_seen:
		return []
	intro_seen = true
	GameState.save_game()
	return filter_pages(chapter.intro)


## Отмечает заказ главы сданным и возвращает реплики развязки.
func complete(quality: float) -> Array[StoryPage]:
	var chapter := get_chapter()
	order_done = true
	qualities.append(quality)
	if chapter.has_sortie:
		sortie_sword = quality
		changed.emit()
		return filter_pages(chapter.before_sortie)
	return _get_outcome(quality >= chapter.great_quality and not chapter.great.is_empty())


func is_sortie_pending() -> bool:
	return sortie_sword >= 0.0


## Качество щита из предыдущей главы: с ним Рута идёт на вылазку.
func get_shield_quality() -> float:
	return qualities[qualities.size() - 2] if qualities.size() > 1 else 70.0


## Итог вылазки: сохраняет потери и возвращает реплики развязки.
func finish_sortie(fallen: int) -> Array[StoryPage]:
	sortie_sword = -1.0
	flags[&"sortie_all_back"] = fallen == 0
	var pages: Array[StoryPage] = []
	for page in _get_outcome(fallen == 0):
		var copy: StoryPage = page.duplicate()
		copy.text = copy.text.format({"returned": COUNTS[COUNTS.size() - 1 - fallen]})
		pages.append(copy)
	GameState.save_game()
	return pages


func _get_outcome(is_great: bool) -> Array[StoryPage]:
	var chapter := get_chapter()
	if is_great and chapter.great_bonus > 0:
		GameState.money += chapter.great_bonus
	changed.emit()
	return filter_pages(chapter.great if is_great else chapter.success)


func choose(chapter: StoryChapter, accepted: bool) -> void:
	flags[chapter.choice_flag] = accepted
	GameState.save_game()


func has_flag(flag: StringName) -> bool:
	return flags.get(flag, false)


func filter_pages(pages: Array[StoryPage]) -> Array[StoryPage]:
	return pages.filter(func(page: StoryPage) -> bool:
		if page.requires_flag and not has_flag(page.requires_flag):
			return false
		return not (page.unless_flag and has_flag(page.unless_flag))
	)


func get_average_quality() -> float:
	if qualities.is_empty():
		return 0.0
	var total := 0.0
	for value: float in qualities:
		total += value
	return total / qualities.size()


func get_epilogue() -> String:
	var parts: PackedStringArray = []
	if has_flag(&"told_ruta"):
		parts.append("Кай ушёл на рассвете, не попрощавшись. На пороге осталась подкова, та самая, первая.")
	else:
		parts.append("Кай вернулся весной и привёл с гор старика с обожжёнными руками. Бран долго смотрел на клинок и молча кивнул.")
	if get_average_quality() >= 85.0:
		parts.append("Клеймо Пепельного Брода теперь узнают по всей долине.")
	else:
		parts.append("Не всё выходило с первого удара, но огонь в горне больше не гас.")
	if has_flag(&"sortie_all_back"):
		parts.append("У заставы девять кружек на полке, и все девять в ходу.")
	if Errands.is_done(&"pledge"):
		parts.append("Радим по утрам качает мехи и слушает огонь. Молот в залог он больше не отдавал.")
	return "\n".join(parts)


func reset() -> void:
	index = 0
	start_day = 1
	order_done = false
	intro_seen = false
	flags = {}
	qualities = []
	sortie_sword = -1.0
	changed.emit()


func write_save(file: ConfigFile) -> void:
	for key in SAVED_KEYS:
		file.set_value("story", key, get(key))


func read_save(file: ConfigFile) -> void:
	for key in SAVED_KEYS:
		set(key, file.get_value("story", key, get(key)))
	if not file.has_section_key("story", "start_day"):
		start_day = GameState.day
	# Сохранение без кампании, но с готовым клинком: история уже рассказана.
	if not file.has_section("story") and GameState.legend_quality > 0.0:
		index = CHAPTERS.size()
	changed.emit()
