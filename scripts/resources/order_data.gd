class_name OrderData
extends Resource
## Заказ клиента.

@export var id: StringName
@export var customer_name: String
@export var note: String
@export var recipe: CraftRecipe
@export_range(0.0, 100.0) var required_quality: float = 50.0
@export var reward: int = 10
## За сколько дней нужно успеть, считая день заказа; 0 — срока нет.
## Опоздание не штрафуют, но доплата за срок пропадает.
@export var days: int = 0
## Записка, когда срок уже вышел; пусто — прежняя.
@export var late_note: String
## Пожелание к виду вещи: ключ Design -> номер варианта. За него доплачивают.
@export var wish: Dictionary = {}
## Погода и время главы, если она их задаёт (StoryChapter.sets_mood).
@export var atmosphere: AtmospherePreset

## В какой день заказ появился; у сюжетных это начало главы.
var posted_day: int = 1


func is_wish_met(style: Dictionary) -> bool:
	for key: StringName in wish:
		if style.get(key, 0) != wish[key]:
			return false
	return true


func get_days_left() -> int:
	var start := Story.start_day if self == Story.get_order() else posted_day
	return start + days - 1 - GameState.day


func is_on_time() -> bool:
	return days > 0 and get_days_left() >= 0


## Срок словами; пусто, если его нет.
func get_deadline_text() -> String:
	if days == 0:
		return ""
	match get_days_left():
		0:
			return "сегодня"
		1:
			return "до завтрашнего вечера"
		var left when left > 1:
			return "ещё дней: %d" % left
	return "вышел"


func get_note() -> String:
	return late_note if late_note and days > 0 and not is_on_time() else note
