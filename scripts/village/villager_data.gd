class_name VillagerData
extends Resource
## Житель деревни: внешность, дом, распорядок, реплики.

@export var name: String
@export var look: PersonLook
## Номер дома в VillageMap.HOUSES.
@export var house: int = 0
@export var speed: float = 1.25
## Повторяется по кругу.
@export var routine: Array[VillagerStop] = []
## Ходит в лавку за покупками.
@export var is_customer := true
## Остаётся на улице ночью и в осаду, с фонарём и копьём.
@export var is_watchman := false
## После этого поручения человек носит новый головной убор.
@export var headwear_errand: StringName
@export var new_headwear := PersonLook.Headwear.GUARD_NEW
## Носит с собой корзину.
@export var has_basket := false

@export_group("Реплики")
@export var calm: PackedStringArray = []
@export var alarmed: PackedStringArray = []
@export var peaceful: PackedStringArray = []
