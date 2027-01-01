class_name StoryChapter
extends Resource
## Глава кампании: утренняя сцена, гость, заказ и развязка.

@export var title: String
@export var intro: Array[StoryPage] = []
@export var order: OrderData
## Часы стоят, пока заказ не сдан: в мире держится час и погода заказа (order.atmosphere).
@export var holds_time: bool = false
## Своя погода, пока заказ не сдан: утро, день, вечер, ночь. Пусто или null — обычная.
@export var sky: Array[AtmospherePreset] = []

@export_group("Развязка")
@export var success: Array[StoryPage] = []
## Звучит вместо success, если качество не ниже great_quality.
@export var great: Array[StoryPage] = []
@export var great_quality: float = 85.0
@export var great_bonus: int = 0

@export_group("Вылазка")
## После сдачи заказа играется вылазка, и развязку решает она: great — без потерь.
## В репликах {returned} заменяется числом вернувшихся.
@export var has_sortie: bool = false
@export var before_sortie: Array[StoryPage] = []

@export_group("Выбор после развязки")
@export_multiline var choice_question: String
@export var choice_yes: String
@export var choice_no: String
## Этот флаг ставится, если выбран первый ответ.
@export var choice_flag: StringName

@export_group("Гость")
@export var visitor_name: String
@export var visitor_color: Color = Color(0.4, 0.3, 0.2)
@export var visitor_headwear := PersonLook.Headwear.STRAW_HAT
@export_multiline var visitor_waiting: String
@export_multiline var visitor_done: String
## Говорит вместо visitor_waiting, когда срок заказа вышел.
@export_multiline var visitor_late: String
