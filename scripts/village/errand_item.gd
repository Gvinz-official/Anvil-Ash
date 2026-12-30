class_name ErrandItem
extends Station
## Потерянная вещь: лежит в деревне и поблёскивает, пока её не подберут.

var errand: ErrandData
var spot: int

var _time := randf() * 10.0

@onready var _glint: MeshInstance3D = $Glint


func setup(new_errand: ErrandData, new_spot: int) -> void:
	errand = new_errand
	spot = new_spot


func _ready() -> void:
	position = errand.spots[spot]
	add_child(errand.item_model.instantiate())


func _process(delta: float) -> void:
	_time += delta
	# Короткая вспышка раз в пару секунд.
	var flash := pow(maxf(sin(_time * 2.6), 0.0), 6.0)
	_glint.scale = Vector3.ONE * (0.15 + 0.85 * flash)


func get_prompt(_player: Player) -> String:
	return "[E] Подобрать: %s" % errand.get_item_label()


func interact(_player: Player) -> void:
	Errands.pick_up(errand, spot)
