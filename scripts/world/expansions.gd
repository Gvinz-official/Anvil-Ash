extends Node3D
## Чем кузница обрастает: вывеска, вторая жаровня, витрина, кубки ярмарки и знамя замка.

@onready var _cups: Node3D = $CupShelf/Cups


func _ready() -> void:
	GameState.upgraded.connect(_refresh)
	Renown.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	$Sign.visible = GameState.get_upgrade(&"sign") > 0
	var has_forge := GameState.get_upgrade(&"second_forge") > 0
	$SecondForge.visible = has_forge
	($SecondForge/Body/Collision as CollisionShape3D).set_deferred("disabled", not has_forge)
	$Vitrine.visible = GameState.get_upgrade(&"vitrine") > 0
	$CupShelf.visible = Renown.cups > 0
	for i in _cups.get_child_count():
		(_cups.get_child(i) as Node3D).visible = i < Renown.cups
	$CourtBanner.visible = Renown.is_court_smith()
