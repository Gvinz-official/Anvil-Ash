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
## Носит с собой корзину.
@export var has_basket := false

@export_group("Реплики")
@export var calm: PackedStringArray = []
@export var alarmed: PackedStringArray = []
@export var peaceful: PackedStringArray = []
