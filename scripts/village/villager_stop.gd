class_name VillagerStop
extends Resource
## Остановка в распорядке жителя.

enum Activity { REST, SIT, HOE, SWEEP, DRAW_WATER, SELL, PLAY, GUARD }

## Имя места из VillageMap; "home" — свой дом.
@export var place: String = "home"
@export var activity := Activity.REST
@export var duration: float = 15.0
