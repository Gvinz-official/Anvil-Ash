class_name StoryPage
extends Resource
## Одна реплика. Пустой speaker — слова рассказчика.

@export var speaker: String
@export_multiline var text: String
## Реплика звучит, только если выбор сделан (requires_flag) или не сделан (unless_flag).
@export var requires_flag: StringName
@export var unless_flag: StringName
