class_name ErrandData
extends Resource
## Поручение жителя: выковать вещь, найти потерянное или отнести что-то соседу.

enum Kind { FORGE, FIND, DELIVER }

@export var id: StringName
@export var kind := Kind.FIND
## Кто просит и кому отдать; пустой receiver — тому же, кто просил.
@export var giver: String
@export var receiver: String

@export_group("Когда просят")
## Номера глав считаются с нуля; после кампании Story.index равен 8.
@export var first_chapter: int = 0
@export var last_chapter: int = 99
## Сначала должно быть сделано это поручение.
@export var after: StringName

@export_group("Что нужно")
@export var recipe: CraftRecipe
@export_range(0.0, 100.0) var required_quality: float = 50.0
## Вещь для FIND и DELIVER: название, модель и места, где она лежит.
@export var item_name: String
@export var item_model: PackedScene
@export var spots: PackedVector3Array = []

@export_group("Награда")
@export var reward: int = 0
@export var reputation: int = 1

@export_group("Тексты")
@export var offer: PackedStringArray = []
@export var question := "Взяться за поручение?"
@export var yes := "Помогу"
@export var no := "Не сейчас"
## Строки для HUD: что делать сейчас и что — когда всё найдено.
@export var goal: String
@export var goal_ready: String
@export_multiline var waiting: String
## Говорит тот, кому отдали.
@export var thanks: PackedStringArray = []
## Реплика просившего на будущее, когда дело сделано.
@export_multiline var later: String


## Название вещи внутри фразы: со строчной буквы, имена не трогаем.
func get_item_label() -> String:
	var label := recipe.item_name if recipe else item_name
	return label.left(1).to_lower() + label.substr(1)


func get_receiver() -> String:
	return receiver if receiver else giver
