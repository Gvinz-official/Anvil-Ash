class_name Visitor
extends Station
## Гость текущей главы: стоит у входа, поворачивается к игроку, с ним можно поговорить.

const CLOTH := preload("res://assets/materials/models/cloth_red.tres")
const CLOTH_GAIN := 1.875

var _player: Player
var _time := 0.0

@onready var _figure: Node3D = $Figure
@onready var _robe: MeshInstance3D = $Figure/Robe/Mesh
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
	# Та же ткань, что у остальных, но своего цвета; запас яркости — как в modelkit.
	var material: StandardMaterial3D = CLOTH.duplicate()
	material.albedo_color = (chapter.visitor_color.srgb_to_linear() * CLOTH_GAIN).linear_to_srgb()
	_robe.material_override = material
