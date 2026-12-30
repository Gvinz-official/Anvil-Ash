class_name Person
extends Station
## Мирный человек: одежда, ходьба по тропам деревни, взгляд на игрока, разговор.
## Наследники решают, куда ему идти и чем заняться.

const NOTICE_DISTANCE := 5.0
const TURN_SPEED := 6.0
## Перед игроком останавливается, но не навсегда: через PATIENCE обойдёт.
const PERSONAL_SPACE := 1.0
const PATIENCE := 1.2
const DOOR_WAIT := 0.45
## Не пускают столько секунд — на время перестаёт уступать.
const STUCK_TIME := 2.5
const PUSH_TIME := 1.5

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
var _slow := 0.0
var _push := 0.0
var _gesture := 0
var _gesture_left := 0.0
var _parts: Array[Node3D] = []

@onready var _figure: PersonRig = $Figure
@onready var _collision: CollisionShape3D = $Collision
@onready var _agent: CrowdAgent = $Agent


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
	if not is_walking():
		_stand()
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
		_stand()
		_figure.velocity = Vector3.ZERO
		return
	if _is_blocked(delta):
		_stand()
		_figure.velocity = Vector3.ZERO
		return
	var target := _points[0]
	var line := (target - global_position) * Vector3(1, 0, 1)
	var wish := _find_way(target).limit_length(1.0) * walk_speed
	var course := _steer(wish, delta)
	if not course.is_zero_approx():
		var aim := atan2(course.x, course.z)
		_figure.rotation.y = rotate_toward(_figure.rotation.y, aim, TURN_SPEED * delta)
		course *= clampf(cos(angle_difference(_figure.rotation.y, aim)), 0.0, 1.0)
	if course.length() * delta >= line.length() and course.dot(line) > 0.0:
		global_position = target
	else:
		global_position += course * delta
	_figure.velocity = course
	# Развилку можно срезать, если на ней кто-то стоит; конец пути — нет.
	var reach := 0.7 if _points.size() > 1 and _slow > 0.3 else 0.08
	if (global_position - target).length() > reach:
		return
	spot = _route.pop_front()
	_points.pop_front()
	if _route.is_empty():
		_figure.velocity = Vector3.ZERO
		_on_arrived()
	elif VillageMap.get_house(_route[0]) >= 0 and VillageMap.get_house(spot) < 0:
		_use_door()


## Направление к точке; если обход увёл за угол, путь ищет навигационная сетка.
func _find_way(target: Vector3) -> Vector3:
	var straight := (target - global_position) * Vector3(1, 0, 1)
	if _slow <= 0.0 or _is_at_door():
		return straight.normalized()
	var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, target, true)
	if path.size() < 3 or (path[-1] - target).length() > 0.5:
		return straight.normalized()
	return ((path[1] - global_position) * Vector3(1, 0, 1)).normalized()


## Просит навигацию развести людей. Обход не заводит в стену.
func _steer(wish: Vector3, delta: float) -> Vector3:
	_agent.tell(global_position, wish, walk_speed * 1.15, true)
	var course := _agent.get_advice(wish)
	_push = maxf(_push - delta, 0.0)
	if _push > 0.0 or _is_at_door():
		return wish
	if course.distance_to(wish) < 0.05:
		_slow = maxf(_slow - delta, 0.0)
		return wish
	_slow = _slow + delta if course.dot(wish) < wish.length_squared() * 0.35 else maxf(_slow - delta * 0.5, 0.01)
	if _slow > STUCK_TIME:
		_slow = 0.0
		_push = PUSH_TIME
	var next := global_position + course * 0.15
	var floor_point := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, next)
	if ((floor_point - next) * Vector3(1, 0, 1)).length() > 0.03:
		return wish
	return course


func _stand() -> void:
	_agent.tell(global_position, Vector3.ZERO, walk_speed, false)


func _is_at_door() -> bool:
	return VillageMap.get_house(spot) >= 0 or not _route.is_empty() and VillageMap.get_house(_route[0]) >= 0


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
	_agent.set_present(present)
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
