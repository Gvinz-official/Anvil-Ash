class_name Visitor
extends Station
## Гость текущей главы: стоит у входа, поворачивается к игроку, с ним можно поговорить.

var _player: Player
var _time := 0.0

@onready var _figure: Node3D = $Figure
@onready var _robe: MeshInstance3D = $Figure/Robe
@onready var _shoulders: MeshInstance3D = $Figure/Shoulders
@onready var _headwear: Array[Node3D] = [
	$Figure/StrawHat, $Figure/Scarf, $Figure/Helmet, $Figure/Hood
]


func _ready() -> void:
	Story.changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_figure.scale.y = 1.0 + 0.008 * sin(_time * 1.8)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
		return
	var offset := _player.global_position - global_position
	_figure.rotation.y = lerp_angle(_figure.rotation.y, atan2(offset.x, offset.z), delta * 3.0)


func get_prompt(_carrier: Player) -> String:
	return "[E] Поговорить: %s" % station_name


func get_status() -> String:
	return ""


func interact(_carrier: Player) -> void:
	var chapter := Story.get_chapter()
	var page := StoryPage.new()
	page.speaker = chapter.visitor_name
	page.text = chapter.visitor_done if Story.order_done else chapter.visitor_waiting
	var pages: Array[StoryPage] = [page]
	get_tree().call_group("story_panel", "show_pages", pages)


func _refresh() -> void:
	var chapter := Story.get_chapter()
	visible = chapter != null
	($Collision as CollisionShape3D).set_deferred("disabled", not visible)
	if chapter == null:
		return
	station_name = chapter.visitor_name
	for i in _headwear.size():
		_headwear[i].visible = i == chapter.visitor_headwear
	var material := StandardMaterial3D.new()
	material.albedo_color = chapter.visitor_color
	material.roughness = 0.95
	_robe.material_override = material
	_shoulders.material_override = material
