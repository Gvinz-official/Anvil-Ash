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
## Куёт партии на малой наковальне во дворе; working — что говорит за работой.
@export var is_apprentice := false
@export var working: PackedStringArray = []
## После этого поручения человек носит новый головной убор.
@export var headwear_errand: StringName
@export var new_headwear := PersonLook.Headwear.GUARD_NEW
## Носит с собой корзину.
@export var has_basket := false

@export_group("Чужак")
## Приходит в деревню с этой главы (счёт с нуля).
@export var first_chapter: int = 0
## Пока это поручение не сделано, живёт по outcast_routine и говорит outcast.
@export var welcome_errand: StringName
@export var outcast_routine: Array[VillagerStop] = []
@export var outcast: PackedStringArray = []

@export_group("Реплики")
@export var calm: PackedStringArray = []
@export var alarmed: PackedStringArray = []
@export var peaceful: PackedStringArray = []
