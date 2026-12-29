class_name Hen
extends Node3D
## Курица: бродит, клюёт, разбегается от людей.

const ROAM := 1.5
const FLEE_DISTANCE := 1.3
const WALK := 0.45
const RUN := 2.4
const NECK := Vector3(0, 0.23, 0.09)
const HIPS := Vector3(0.035, 0.14, 0.0)
## Колодец: туда не заходят.
const WELL := Vector3(6.5, 0, 9.5)
const WELL_RADIUS := 1.15

var _home := Vector3.ZERO
var _goal := Vector3.ZERO
var _left := 0.0
var _is_pecking := false
var _phase := randf() * TAU
var _time := randf() * 10.0
var _speed := 0.0

@onready var _body: Node3D = find_child("Body", true, false)
@onready var _head: Node3D = find_child("Head", true, false)
@onready var _legs: Array[Node3D] = [find_child("LegR", true, false), find_child("LegL", true, false)]


func _ready() -> void:
	_home = position
	_goal = position
	_head.position = NECK
	_legs[0].position = HIPS * Vector3(-1, 1, 1)
	_legs[1].position = HIPS


func _process(delta: float) -> void:
	_time += delta
	_left -= delta
	var threat := _find_threat()
	var speed := WALK
	if threat != Vector3.INF:
		speed = RUN
		_is_pecking = false
		_goal = position + ((position - threat) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, 0.5) * 1.2
		_left = 0.8
	elif _left <= 0.0:
		_is_pecking = randf() < 0.6
		_left = randf_range(1.5, 4.0)
		var angle := randf() * TAU
		_goal = position if _is_pecking else _home + Vector3(cos(angle), 0, sin(angle)) * ROAM * sqrt(randf())
	_goal = _home + (_goal - _home).limit_length(ROAM * 1.7)
	var well := (_goal - WELL) * Vector3(1, 0, 1)
	if well.length() < WELL_RADIUS:
		_goal = WELL + well.normalized() * WELL_RADIUS

	var line := _goal - position
	var is_moving := line.length() > 0.05
	_speed = lerpf(_speed, speed if is_moving else 0.0, 1.0 - exp(-9.0 * delta))
	if is_moving:
		rotation.y = rotate_toward(rotation.y, atan2(line.x, line.z), 7.0 * delta)
		position = position.move_toward(_goal, _speed * delta)
	_animate(delta)


func _animate(delta: float) -> void:
	_phase += _speed * delta * 24.0
	var stride := clampf(_speed / WALK, 0.0, 1.0)
	for i in 2:
		_legs[i].rotation.x = sin(_phase + i * PI) * 0.6 * stride
	_body.position.y = absf(cos(_phase)) * 0.008 * stride
	# На ходу голова дёргается вперёд, при клевании достаёт до земли.
	var peck := 0.0
	if _is_pecking:
		peck = smoothstep(-0.2, 0.7, sin(_time * 1.7)) * (0.86 + 0.14 * sin(_time * 19.0))
	_head.rotation.x = lerpf(_head.rotation.x, peck * 2.1, 1.0 - exp(-14.0 * delta))
	_head.position = NECK + Vector3(0, _body.position.y, sin(_phase * 2.0) * 0.016 * stride)


func _find_threat() -> Vector3:
	for person: Node3D in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("villagers"):
		if person.is_visible_in_tree() and person.global_position.distance_to(global_position) < FLEE_DISTANCE:
			return person.global_position
	return Vector3.INF
