class_name Visitor
extends Person
## Гость текущей главы: утром приходит в кузницу и ждёт заказ у входа.
## На ночь уходит домой, а получив заказ — насовсем.

const GREET_DISTANCE := 3.6
const WAVE_TIME := 1.9
## Привычные позы: старик, женщина в платке, Рута в шлеме, беглец в капюшоне.
const HABITS: Array[Array] = [
	[VillagerPoses.Idle.CHIN, VillagerPoses.Idle.HIPS, VillagerPoses.Idle.RELAXED],
	[VillagerPoses.Idle.FRONT, VillagerPoses.Idle.HIPS, VillagerPoses.Idle.FRONT],
	[VillagerPoses.Idle.HIPS, VillagerPoses.Idle.CROSSED, VillagerPoses.Idle.RELAXED],
	[VillagerPoses.Idle.CROSSED, VillagerPoses.Idle.FRONT, VillagerPoses.Idle.CROSSED],
]
## Пока заставка дня темна, гость стоит за порогом.
const ARRIVAL_DELAY := 1.4
const ARRIVAL_SPEED := 1.5
## Сколько гость ещё стоит, получив заказ; после разговора уходит сразу.
const LINGER := 30.0
const GUEST_HOUSES := {&"Рута": 4, &"Кай": 3}

var _habit := 0
var _pose_left := 0.0
var _wave_left := 0.0
var _has_greeted := false
var _turning := false
var _glance := Vector3.INF
var _linger := LINGER
var _is_leaving := false
## Ушёл домой до утра, заказ ещё не готов.
var _is_home := false

## Место у входа, где гость ждёт.
@onready var _post := global_position


func _ready() -> void:
	super()
	add_to_group("visitor")
	Story.changed.connect(_refresh)
	Clock.ticked.connect(_follow_clock)
	Clock.jumped.connect(_on_clock_jumped)
	_refresh()


func interact(_carrier: Player) -> void:
	var chapter := Story.get_chapter()
	var is_late := chapter.order.days > 0 and not chapter.order.is_on_time()
	var waiting := chapter.visitor_late if is_late and chapter.visitor_late else chapter.visitor_waiting
	_say(chapter.visitor_done if Story.order_done else waiting)
	if Story.order_done:
		_linger = 0.0


## Заходит с улицы; зовёт StoryPanel, показывая утро новой главы.
func arrive() -> void:
	if Story.get_chapter() == null or _is_sleeping_hour():
		return
	_is_home = false
	_is_leaving = false
	_set_present(true)
	put("yard1")
	_route = ["door", "inside"]
	_points = [VillageMap.get_point("door"), _post]
	walk_speed = ARRIVAL_SPEED
	_wait = ARRIVAL_DELAY


func is_leaving() -> bool:
	return _is_leaving


## Отдать заказ можно, только пока гость в кузнице.
func is_here() -> bool:
	return visible and not _is_leaving


## Ночью ждут дома. Если глава остановила часы, гость ждёт здесь.
func _is_sleeping_hour() -> bool:
	return Clock.is_night() and Story.get_mood() == null


func _follow_clock() -> void:
	if _is_sleeping_hour() and is_here() and not Story.order_done and not is_walking():
		_is_home = true
		_leave()


## Время прыгнуло: ночью гостя нет, утром он снова входит во двор.
func _on_clock_jumped() -> void:
	if Story.get_chapter() == null or Story.order_done:
		return
	if _is_sleeping_hour():
		_is_home = true
		_set_present(false)
	elif _is_home or not visible:
		arrive()


## Ночной гость исчезает до рассвета: к утру его здесь не было.
func slip_away() -> void:
	if Story.order_done and Story.get_chapter().holds_time:
		_is_leaving = true
		_set_present(false)


## Боевая проверка занимает двор: уходящий гость уже скрылся.
func finish_leaving() -> void:
	if _is_leaving:
		_set_present(false)


func _live(delta: float, in_scene: bool, is_my_line: bool) -> void:
	_update_solidity()
	if is_walking():
		_figure.look_target = _player.global_position + Vector3.UP * Player.EYE_HEIGHT if in_scene else Vector3.INF
		if in_scene and not _is_leaving:
			_player.look_toward(global_position + Vector3.UP * 1.5, delta)
		if is_my_line:
			_gesticulate(delta, VillagerPoses.Idle.RELAXED)
		else:
			_figure.goal = PersonPose.new()
		# Уходящего можно окликнуть: дослушает и пойдёт дальше.
		if _is_leaving and in_scene:
			_figure.velocity = Vector3.ZERO
		else:
			_walk(delta)
		return
	_follow_player(delta, in_scene)
	if is_my_line:
		_gesticulate(delta, VillagerPoses.Idle.FRONT if _get_type() == 1 else VillagerPoses.Idle.RELAXED)
		_pose_left = 0.6
	elif _wave_left > 0.0:
		_wave_left -= delta
		_pose_left = 0.0
		_figure.pace = 9.0
		_figure.goal = VillagerPoses.wave(_time)
	else:
		_rest(delta)
	if Story.order_done and not in_scene and Story.sortie_sword < 0.0:
		_linger -= delta
		if _linger <= 0.0:
			_leave()


func _leave() -> void:
	_is_leaving = true
	spot = "inside"
	var village := get_tree().get_first_node_in_group("village") as Village
	var house: int = GUEST_HOUSES.get(StringName(station_name), 2)
	if village:
		house = village.get_home(station_name, house)
	travel("home_%d" % house, 1.3)


func _on_arrived() -> void:
	if _is_leaving:
		_set_present(false)


## Сначала поворачивается голова, а корпус — только если шеи уже не хватает.
func _follow_player(delta: float, in_scene: bool) -> void:
	var distance := _player.global_position.distance_to(global_position)
	var aim := _yaw_to(_player.global_position)
	var error := absf(angle_difference(_figure.rotation.y, aim))
	if distance > NOTICE_DISTANCE + 1.0 and not in_scene:
		_figure.look_target = _glance
		return
	_figure.look_target = _player.global_position + Vector3.UP * Player.EYE_HEIGHT
	if error > (0.12 if in_scene else 0.75) or (_turning and error > 0.12):
		_turning = true
		_turn_to(aim, delta)
	else:
		_turning = false
	if distance < GREET_DISTANCE and not _has_greeted and not in_scene and error < 0.9:
		_has_greeted = true
		Voice.exclaim(station_name, self)
		_wave_left = WAVE_TIME


func _rest(delta: float) -> void:
	_figure.pace = 3.5
	_pose_left -= delta
	if _pose_left > 0.0:
		return
	_pose_left = randf_range(6.0, 11.0)
	_habit += 1
	var habits: Array = HABITS[_get_type()]
	_figure.goal = VillagerPoses.rest(habits[_habit % habits.size()], 0.014 if _habit % 2 else -0.014)
	# Пока рядом никого, оглядывается по сторонам.
	var angle := _figure.global_rotation.y + randf_range(-0.9, 0.9)
	_glance = global_position + Vector3(sin(angle) * 5.0, randf_range(1.0, 2.2), cos(angle) * 5.0)


func _get_type() -> int:
	var chapter := Story.get_chapter()
	return chapter.visitor_headwear if chapter else 0


func _refresh() -> void:
	var chapter := Story.get_chapter()
	if chapter == null:
		_set_present(false)
		return
	# Пока глава та же, уходящий гость не возвращается.
	if station_name == chapter.visitor_name and Story.order_done:
		return
	if station_name != chapter.visitor_name:
		station_name = chapter.visitor_name
		_has_greeted = false
		_pose_left = 0.0
		var look := PersonLook.new()
		look.color = chapter.visitor_color
		look.headwear = chapter.visitor_headwear
		dress(look)
	_is_leaving = false
	_is_home = _is_sleeping_hour()
	_linger = LINGER
	_route.clear()
	_points.clear()
	_figure.velocity = Vector3.ZERO
	global_position = _post
	_set_present(not _is_home)
