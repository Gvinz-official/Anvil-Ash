class_name Person
extends Station
## Мирный человек: одежда, ходьба по тропам деревни, взгляд на игрока, разговор.
## Наследники решают, куда ему идти и чем заняться.

const NOTICE_DISTANCE := 5.0
const TURN_SPEED := 6.0
## Перед игроком останавливается, но не навсегда: через PATIENCE обойдёт.
const PERSONAL_SPACE := 1.0
const PATIENCE := 3.0
const DOOR_WAIT := 0.45

## Последнее пройденное место VillageMap.
var spot := ""
var walk_speed := 1.3

var _player: Player
var _panel: StoryPanel
var _time := randf() * 50.0
var _route: Array[String] = []
var _points: Array[Vector3] = []
var _wait := 0.0
var _blocked := 0.0
var _gesture := 0
var _gesture_left := 0.0
var _parts: Array[Node3D] = []

@onready var _figure: PersonRig = $Figure
@onready var _collision: CollisionShape3D = $Collision


func _ready() -> void:
	# Разговор ставит игру на паузу, а собеседник в это время говорит.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
		_panel = get_tree().get_first_node_in_group("story_panel")
		return
	var in_scene := _panel != null and _panel.visible
	if get_tree().paused and not in_scene:
		return
	_time += delta
	var is_my_line := in_scene and _panel.get_speaker() == station_name
	_figure.is_talking = is_my_line and _panel.is_typing()
	if is_my_line:
		_player.look_toward(_figure.global_position + Vector3.UP * 1.5 * _figure.scale.x, delta)
	_live(delta, in_scene, is_my_line)
	_figure.advance(delta)
	_after_advance()


## Кадр жизни наследника; вызывается и в чужих сценах.
func _live(_delta: float, _in_scene: bool, _is_my_line: bool) -> void:
	pass


## Скелет уже в позе: можно вложить вещь в руку.
func _after_advance() -> void:
	pass


## Дошёл до конца пути.
func _on_arrived() -> void:
	pass


func get_prompt(_carrier: Player) -> String:
	return "[E] Поговорить: %s" % station_name


func get_status() -> String:
	return ""


func is_walking() -> bool:
	return not _route.is_empty()


func get_heading() -> Vector3:
	return _figure.velocity.normalized()


func dress(look: PersonLook) -> void:
	for part in _parts:
		part.queue_free()
	_parts = look.build()
	for part in _parts:
		_figure.wear(part)
	_figure.scale = Vector3.ONE * (0.68 if look.is_child else 1.0)
	_figure.set_head_scale(1.22 if look.is_child else 1.0)


## Сразу оказывается на месте.
func put(at: String) -> void:
	spot = at
	_route.clear()
	_points.clear()
	_wait = 0.0
	_figure.velocity = Vector3.ZERO
	global_position = VillageMap.get_point(at)
	_figure.rotation.y = VillageMap.get_yaw(at)


## Идёт к месту по тропам; с полпути поворачивает, дойдя до ближайшей развилки.
func travel(to: String, speed: float) -> void:
	walk_speed = speed
	var start := _route[0] if is_walking() else spot
	var names := VillageMap.find_path(start, to)
	if is_walking():
		names.push_front(start)
	_route = names
	_points.clear()
	var before := global_position
	for i in names.size():
		var after := VillageMap.get_point(names[mini(i + 1, names.size() - 1)])
		_points.append(VillageMap.get_lane_point(before, names[i], after))
		before = VillageMap.get_point(names[i])
	if names.is_empty():
		_on_arrived()
	elif VillageMap.get_house(spot) >= 0:
		_use_door()


func _walk(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		_figure.velocity = Vector3.ZERO
		return
	if _is_blocked(delta):
		_figure.velocity = Vector3.ZERO
		return
	var target := _points[0] + _get_sidestep()
	var line := target - global_position
	var aim := atan2(line.x, line.z)
	_figure.rotation.y = rotate_toward(_figure.rotation.y, aim, TURN_SPEED * delta)
	var facing := clampf(cos(angle_difference(_figure.rotation.y, aim)), 0.0, 1.0)
	var step := walk_speed * facing
	global_position = global_position.move_toward(target, step * delta)
	_figure.velocity = Vector3(line.x, 0.0, line.z).normalized() * step
	if global_position.distance_to(_points[0]) > 0.08:
		return
	spot = _route.pop_front()
	_points.pop_front()
	if _route.is_empty():
		_figure.velocity = Vector3.ZERO
		_on_arrived()
	elif VillageMap.get_house(_route[0]) >= 0 and VillageMap.get_house(spot) < 0:
		_use_door()


## Куда сдвинуться, чтобы разминуться со встречным.
func _get_sidestep() -> Vector3:
	return Vector3.ZERO


func _use_door() -> void:
	_wait = DOOR_WAIT
	var house := VillageMap.get_house(_route[0] if VillageMap.get_house(spot) < 0 else spot)
	get_tree().call_group("village", "open_door", house)


func _is_blocked(delta: float) -> bool:
	var line := (_player.global_position - global_position) * Vector3(1, 0, 1)
	var is_ahead := line.length() < PERSONAL_SPACE and line.dot(_points[0] - global_position) > 0.0
	if not is_ahead or not _player.is_visible_in_tree():
		_blocked = maxf(_blocked - delta, 0.0)
		return false
	_blocked += delta
	if _blocked > PATIENCE:
		_blocked = PATIENCE + 1.5
		return false
	return true


## Стоящего человека обходят; идущий не толкает игрока и не запирает его в углу.
func _update_solidity() -> void:
	var gap := (_player.global_position - global_position) * Vector3(1, 0, 1)
	var solid := not is_walking() and (gap.length() > 0.75 or get_collision_layer_value(1))
	if get_collision_layer_value(1) != solid:
		set_collision_layer_value(1, solid)


func _set_present(present: bool) -> void:
	visible = present
	_collision.set_deferred("disabled", not present)


func _turn_to(yaw: float, delta: float, speed := 2.6) -> void:
	var error := absf(angle_difference(_figure.rotation.y, yaw))
	_figure.rotation.y = rotate_toward(_figure.rotation.y, yaw, delta * clampf(error * 3.0, 0.4, speed))


func _yaw_to(point: Vector3) -> float:
	return atan2(point.x - global_position.x, point.z - global_position.z)


## Жестикулирует, пока is_talking; idle — поза, в которой слушает.
func _gesticulate(delta: float, idle: VillagerPoses.Idle) -> void:
	_figure.pace = 6.5
	_gesture_left -= delta
	if _gesture_left > 0.0:
		return
	_gesture_left = randf_range(0.9, 1.7)
	_gesture = (_gesture + randi_range(1, 3)) % 4 if _figure.is_talking else 0
	_figure.goal = VillagerPoses.talk(_gesture, idle)
	_figure.brows = randf_range(-0.6, 1.0) if _figure.is_talking else 0.0


func _say(text: String) -> void:
	get_tree().call_group("story_panel", "show_pages", _make_pages([text]))


## Реплики этого человека для StoryPanel.
func _make_pages(lines: PackedStringArray) -> Array[StoryPage]:
	var pages: Array[StoryPage] = []
	for line in lines:
		var page := StoryPage.new()
		page.speaker = station_name
		page.text = line
		pages.append(page)
	return pages
