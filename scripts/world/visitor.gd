class_name Visitor
extends Station
## Гость текущей главы: стоит у входа, следит за игроком взглядом, жестикулирует в разговоре.

enum Idle { RELAXED, HIPS, FRONT, CROSSED, CHIN }

const CLOTH := preload("res://assets/materials/models/cloth_red.tres")
const CLOTH_GAIN := 1.875
## Привычные позы: старик, женщина в платке, Рута в шлеме, беглец в капюшоне.
const HABITS: Array[Array] = [
	[Idle.CHIN, Idle.HIPS, Idle.RELAXED],
	[Idle.FRONT, Idle.HIPS, Idle.FRONT],
	[Idle.HIPS, Idle.CROSSED, Idle.RELAXED],
	[Idle.CROSSED, Idle.FRONT, Idle.CROSSED],
]
## Ближе этого гость замечает игрока и поворачивает голову.
const NOTICE_DISTANCE := 6.0
const GREET_DISTANCE := 3.6
const WAVE_TIME := 1.9

var _player: Player
var _panel: StoryPanel
var _time := 0.0
var _habit := 0
var _pose_left := 0.0
var _gesture := 0
var _gesture_left := 0.0
var _wave_left := 0.0
var _has_greeted := false
var _turning := false
var _glance := Vector3.INF

@onready var _figure: PersonRig = $Figure
@onready var _robe: MeshInstance3D = $Figure/Robe.find_children("*", "MeshInstance3D", true, false)[0]
@onready var _headwear: Array[Node3D] = [
	$Figure/StrawHat, $Figure/Scarf, $Figure/Helmet, $Figure/Hood
]


func _ready() -> void:
	# Разговор ставит игру на паузу, а гость в это время говорит.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Story.changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	if not visible:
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
	_follow_player(delta, in_scene)
	if is_my_line:
		_player.look_toward(_figure.global_position + Vector3.UP * 1.5, delta)
		_talk(delta)
	elif _wave_left > 0.0:
		_wave_left -= delta
		_figure.goal = _waving_pose()
	else:
		_rest(delta)
	_figure.advance(delta)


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


## Сначала поворачивается голова, а корпус — только если шеи уже не хватает.
func _follow_player(delta: float, in_scene: bool) -> void:
	var offset := _player.global_position - global_position
	var distance := offset.length()
	var aim := atan2(offset.x, offset.z)
	var error := absf(angle_difference(_figure.rotation.y, aim))
	if distance > NOTICE_DISTANCE and not in_scene:
		_figure.look_target = _glance
		return
	_figure.look_target = _player.global_position + Vector3.UP * Player.EYE_HEIGHT
	if error > (0.12 if in_scene else 0.75) or (_turning and error > 0.12):
		_turning = true
		_figure.rotation.y = rotate_toward(_figure.rotation.y, aim, delta * clampf(error * 3.0, 0.4, 2.6))
	else:
		_turning = false
	if distance < GREET_DISTANCE and not _has_greeted and not in_scene and error < 0.9:
		_has_greeted = true
		_wave_left = WAVE_TIME


func _rest(delta: float) -> void:
	_figure.pace = 3.5
	_pose_left -= delta
	if _pose_left > 0.0:
		return
	_pose_left = randf_range(6.0, 11.0)
	_habit += 1
	var habits: Array = HABITS[_get_type()]
	_figure.goal = _idle_pose(habits[_habit % habits.size()])
	# Пока рядом никого, оглядывается по сторонам.
	var angle := _figure.global_rotation.y + randf_range(-0.9, 0.9)
	_glance = global_position + Vector3(sin(angle) * 5.0, randf_range(1.0, 2.2), cos(angle) * 5.0)


func _talk(delta: float) -> void:
	_figure.pace = 6.5
	_gesture_left -= delta
	if _gesture_left > 0.0:
		return
	_gesture_left = randf_range(0.9, 1.7)
	_pose_left = 0.6
	_gesture = (_gesture + randi_range(1, 3)) % 4 if _figure.is_talking else 0
	_figure.goal = _talking_pose(_gesture)
	_figure.brows = randf_range(-0.6, 1.0) if _figure.is_talking else 0.0


func _idle_pose(idle: Idle) -> PersonPose:
	var pose := PersonPose.new()
	var lean := 0.014 if _habit % 2 else -0.014
	pose.set_body(Vector3(lean, -0.008, 0.0), Vector3(0.02, 0.0, -lean))
	match idle:
		Idle.HIPS:
			for side in 2:
				var x := -1.0 if side == PersonPose.RIGHT else 1.0
				pose.set_hand(
					side, Vector3(x * 0.235, 1.03, 0.075),
					PersonPose.point(Vector3(-x * 0.55, -0.5, 0.65), Vector3(0, 1, 0.3)),
					0.3, Vector3(x, 0.0, -0.45)
				)
		Idle.FRONT:
			pose.set_hand(
				PersonPose.RIGHT, Vector3(-0.085, 1.0, 0.245),
				PersonPose.point(Vector3(0.9, -0.35, 0.25), Vector3(0, 0.6, 1)), 0.45
			)
			pose.set_hand(
				PersonPose.LEFT, Vector3(0.09, 0.985, 0.275),
				PersonPose.point(Vector3(-0.9, -0.25, 0.1), Vector3(0, 0.6, 1)), 0.45
			)
			pose.head.x = 0.04
		Idle.CROSSED:
			pose.set_hand(
				PersonPose.RIGHT, Vector3(0.05, 1.17, 0.225),
				PersonPose.point(Vector3(1.0, 0.18, -0.1), Vector3(0, 1, 0)), 0.3, Vector3(-0.8, -0.8, 0.2)
			)
			pose.set_hand(
				PersonPose.LEFT, Vector3(-0.05, 1.2, 0.28),
				PersonPose.point(Vector3(-1.0, 0.1, -0.3), Vector3(0, 1, 0)), 0.35, Vector3(0.8, -0.8, 0.2)
			)
			pose.chest.x = 0.05
		Idle.CHIN:
			pose.set_hand(
				PersonPose.RIGHT, Vector3(-0.075, 1.35, 0.215),
				PersonPose.point(Vector3(0.45, 0.85, -0.25), Vector3(-0.3, 0.3, -1)), 0.45, Vector3(-0.5, -1, 0.1)
			)
			pose.set_hand(
				PersonPose.LEFT, Vector3(-0.02, 1.08, 0.22),
				PersonPose.point(Vector3(-1.0, 0.1, 0.0), Vector3(0, 1, 0)), 0.3, Vector3(0.7, -0.8, -0.2)
			)
			pose.head = Vector3(0.05, 0.0, 0.05)
	return pose


func _talking_pose(gesture: int) -> PersonPose:
	var pose := _idle_pose(Idle.FRONT if _get_type() == 1 else Idle.RELAXED)
	match gesture:
		1:
			# Ладонь вверх: «вот так».
			pose.set_hand(
				PersonPose.RIGHT, Vector3(-0.27, 1.1, 0.29),
				PersonPose.point(Vector3(-0.15, 0.15, 1), Vector3(-1, 0.25, 0)), 0.2, Vector3(-0.5, -0.8, -0.5)
			)
			pose.chest = Vector3(0.04, 0.12, 0.0)
		2:
			# Обе руки разведены.
			for side in 2:
				var x := -1.0 if side == PersonPose.RIGHT else 1.0
				pose.set_hand(
					side, Vector3(x * 0.3, 1.13, 0.26),
					PersonPose.point(Vector3(x * 0.45, 0.2, 1), Vector3(x, 0.4, 0)), 0.2, Vector3(x * 0.5, -0.8, -0.5)
				)
			pose.head.z = 0.05
		3:
			# Указывает пальцем в такт словам.
			pose.set_hand(
				PersonPose.LEFT, Vector3(0.2, 1.22, 0.3),
				PersonPose.point(Vector3(-0.1, 0.75, 0.7), Vector3(-1, 0.2, -0.2)), 0.6, Vector3(0.6, -0.9, -0.2)
			)
			pose.chest = Vector3(0.05, -0.1, 0.0)
	return pose


func _waving_pose() -> PersonPose:
	_figure.pace = 9.0
	_pose_left = 0.0
	var pose := PersonPose.new()
	var swing := sin(_time * 11.0)
	pose.set_hand(
		PersonPose.RIGHT, Vector3(-0.4 + swing * 0.035, 1.5, 0.16),
		PersonPose.point(Vector3(-0.1 + swing * 0.28, 1, 0.1), Vector3(1, 0, 0)), 0.05, Vector3(-0.8, -1, -0.2)
	)
	pose.chest.z = -0.03
	return pose


func _get_type() -> int:
	var chapter := Story.get_chapter()
	return chapter.visitor_headwear if chapter else 0


func _refresh() -> void:
	var chapter := Story.get_chapter()
	visible = chapter != null
	($Collision as CollisionShape3D).set_deferred("disabled", not visible)
	if chapter == null:
		return
	if station_name != chapter.visitor_name:
		_has_greeted = false
		_pose_left = 0.0
	station_name = chapter.visitor_name
	for i in _headwear.size():
		_headwear[i].visible = i == chapter.visitor_headwear
	# Та же ткань, что у остальных, но своего цвета; запас яркости — как в modelkit.
	var material: StandardMaterial3D = CLOTH.duplicate()
	material.albedo_color = (chapter.visitor_color.srgb_to_linear() * CLOTH_GAIN).linear_to_srgb()
	_robe.material_override = material
