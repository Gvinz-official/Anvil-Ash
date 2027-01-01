class_name OrderData
extends Resource
## Заказ клиента.

@export var id: StringName
@export var customer_name: String
@export var note: String
@export var recipe: CraftRecipe
@export_range(0.0, 100.0) var required_quality: float = 50.0
@export var reward: int = 10
## Погода и время главы, если она их задаёт (StoryChapter.sets_mood).
@export var atmosphere: AtmospherePreset
