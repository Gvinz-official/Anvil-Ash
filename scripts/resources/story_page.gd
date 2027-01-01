class_name StoryPage
extends Resource
## Одна реплика. Пустой speaker — слова рассказчика.

@export var speaker: String
@export_multiline var text: String
## Реплика звучит, только если выбор сделан (requires_flag) или не сделан (unless_flag).
@export var requires_flag: StringName
@export var unless_flag: StringName
## К этой реплике проходит время: мир темнеет и светлеет уже в этот час. Меньше нуля — не проходит.
@export var hour: float = -1.0
## Только вперёд: если на часах уже позже, ничего не меняется.
@export var only_later := false
