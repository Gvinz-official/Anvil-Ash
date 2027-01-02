class_name Player
extends CharacterBody3D
## Ходьба от первого лица, взаимодействие со станциями, перенос заготовки.

@export var speed: float = 3.5
@export var mouse_sensitivity: float = 0.0025

const EYE_HEIGHT := 1.65
const STEP_LENGTH := 1.5
const STEPS: Array[AudioStream] = [
	preload("res://assets/audio/step_1.wav"),
	preload("res://assets/audio/step_2.wav"),
	preload("res://assets/audio/step_3.wav"),
]
const GROUND_STEPS: Array[AudioStream] = [
	preload("res://assets/audio/step_ground_1.wav"),
	preload("res://assets/audio/step_ground_2.wav"),
	preload("res://assets/audio/step_ground_3.wav"),
]
## Стены кузницы: внутри шаги по доскам, снаружи по земле.
const INDOORS := Rect2(-5.0, -4.0, 10.0, 8.0)
## Горячее этого заготовку держат клещами.
const TONGS_TEMP := 60.0
const LINEN := preload("res://assets/materials/models/linen.tres")

var carried: Workpiece

var _thrust: Tween
var _target: Station
## Станция, за которой закреплена камера; ходьба и обзор на это время отключены.
var _focused_station: Station
var _camera_rest: Transform3D
var _camera_tween: Tween
var _shake_tween: Tween
var _walked := 0.0
var _was_captured := false

@onready var _camera: Camera3D = $Camera
@onready var _ray: RayCast3D = $Camera/InteractRay
## Жители видят, куда идёт игрок, и обходят его.
@onready var _agent: CrowdAgent = $Agent
@onready var _carry_slot: Marker3D = $Camera/CarrySlot
@onready var _errand_hand: ErrandHand = $Camera/ErrandHand
@onready var _tongs: Node3D = $Camera/CarrySlot/Tongs
@onready var _fist: Node3D = $Camera/CarrySlot/Fist
@onready var _open_pose := _carry_slot.transform
@onready var _steps: AudioStreamPlayer = $Steps
@onready var _hud: HUD = $HUD


func _ready() -> void:
	_tongs.visible = false
	# Рубаха у кузнеца льняная, красный рукав — у бойцов.
	for mesh: MeshInstance3D in _fist.get_node("Sleeve").find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = LINEN
	_camera.fov = GameState.fov
	GameState.fov_changed.connect(_on_fov_changed)


func _on_fov_changed(fov: float) -> void:
	if _focused_station == null:
		_camera.fov = fov


func _notification(what: int) -> void:
	# После паузы браузер захватывает курсор не сразу; это не нажатие Esc.
	if what == NOTIFICATION_UNPAUSED:
		_was_captured = false


func _unhandled_input(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _focused_station and captured:
		_focused_station.focus_input(event)
	if event is InputEventMouseMotion:
		if _focused_station or _is_camera_moving() or not captured:
			return
		var turn: Vector2 = GameState.scale_look(event.relative) * mouse_sensitivity
		rotate_y(-turn.x)
		_camera.rotation.x = clampf(_camera.rotation.x - turn.y, -PI * 0.49, PI * 0.49)
	elif event.is_action_pressed("ui_cancel"):
		_open_pause()
	elif event is InputEventMouseButton and event.pressed and not captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("interact"):
		var station := get_target_station()
		if station:
			station.interact(self)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if _focused_station == null:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := basis * Vector3(input.x, 0.0, input.y)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	_agent.tell(global_position, velocity * Vector3(1, 0, 1), speed, false)
	_update_steps(delta)
	_update_target(delta)

	# Браузер сам отпускает курсор по Esc и не присылает нажатие.
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _was_captured and not captured:
		_open_pause()
	_was_captured = captured


func get_target_station() -> Station:
	return _focused_station if _focused_station else _ray.get_collider() as Station


## Закрепляет камеру над рабочей зоной станции.
func enter_focus(station: Station, view: Transform3D, fov: float) -> void:
	if not _is_camera_moving():
		_camera_rest = _camera.transform
		_camera_rest.origin = Vector3.UP * EYE_HEIGHT
	_focused_station = station
	_hud.set_crosshair_visible(false)
	move_focus(view, fov)


## Переводит закреплённую камеру к другой точке той же станции.
func move_focus(view: Transform3D, fov: float) -> void:
	_kill_camera_tween()
	_camera_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_camera_tween.tween_property(_camera, "global_transform", view, 0.3)
	_camera_tween.parallel().tween_property(_camera, "fov", fov, 0.3)


## Плавно поворачивает взгляд к точке: в разговоре — к собеседнику.
func look_toward(point: Vector3, delta: float) -> void:
	if _focused_station or _is_camera_moving():
		return
	var line := point - _camera.global_position
	var weight := 1.0 - exp(-5.0 * delta)
	rotation.y = lerp_angle(rotation.y, atan2(-line.x, -line.z), weight)
	var pitch := atan2(line.y, Vector2(line.x, line.z).length())
	_camera.rotation.x = lerp_angle(_camera.rotation.x, pitch, weight)


func exit_focus() -> void:
	_kill_camera_tween()
	_focused_station = null
	_hud.set_crosshair_visible(true)
	_camera_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_camera_tween.tween_property(_camera, "transform", _camera_rest, 0.2)
	_camera_tween.parallel().tween_property(_camera, "fov", GameState.fov, 0.2)


func shake(strength: float) -> void:
	if _shake_tween:
		_shake_tween.kill()
	_shake_tween = create_tween().set_trans(Tween.TRANS_SINE)
	for i in 4:
		var amount := strength * (1.0 - i / 4.0)
		_shake_tween.tween_property(_camera, "v_offset", amount * (-1.0 if i % 2 == 0 else 1.0), 0.045)
	_shake_tween.tween_property(_camera, "v_offset", 0.0, 0.06)


## Выпад изделием в руках; on_hit вызывается в момент удара.
func thrust_carried(on_hit: Callable) -> Tween:
	var is_pole := WeaponGrip.is_pole(carried.recipe)
	var drawn := WeaponGrip.get_pose(WeaponGrip.POLE_DRAWN if is_pole else WeaponGrip.SWORD_DRAWN)
	var thrust := WeaponGrip.get_pose(WeaponGrip.POLE_THRUST if is_pole else WeaponGrip.SWORD_THRUST)
	var tween := create_tween()
	_thrust = tween
	tween.tween_property(_carry_slot, "transform", drawn, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_carry_slot, "transform", thrust, 0.08).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(on_hit)
	tween.tween_property(_carry_slot, "transform", _get_rest_pose(carried), 0.25)
	return tween


## Полоса силы замаха; 0 прячет её. window — какая сила нужна приёму.
func set_power(value: float, window := Vector2(0.0, 1.0)) -> void:
	_hud.set_power(value, window)


## Шкала полировки; пустой массив прячет её.
func set_polish(values: PackedFloat32Array, cursor: float) -> void:
	_hud.set_polish(values, cursor)


func carry(item: Workpiece) -> void:
	carried = item
	_carry_slot.add_child(item)
	# Мелкую вещь подносят ближе к глазам.
	var closeness := 1.0 - item.recipe.work_scale
	item.transform = Transform3D(Basis.IDENTITY, Vector3(-0.14, 0.12, 0.4) * closeness)
	_fist.visible = _is_held_by_grip(item)
	if _fist.visible:
		item.transform = WeaponGrip.get_item_transform(item.recipe)
	_carry_slot.transform = _get_rest_pose(item)


## Собранную вещь держат за рукоять, заготовку — клещами.
func _is_held_by_grip(item: Workpiece) -> bool:
	return item.is_assembled and WeaponGrip.get_grip(item.recipe) != null


func _get_rest_pose(item: Workpiece) -> Transform3D:
	if not _is_held_by_grip(item):
		return _open_pose
	return WeaponGrip.get_pose(WeaponGrip.POLE_REST if WeaponGrip.is_pole(item.recipe) else WeaponGrip.SWORD_REST)


func _process(_delta: float) -> void:
	if _fist.visible:
		WeaponGrip.reach(_carry_slot, [$Camera/CarrySlot/Fist/Bracer, $Camera/CarrySlot/Fist/Sleeve])


func release() -> Workpiece:
	var item := carried
	carried = null
	_carry_slot.remove_child(item)
	if _thrust:
		_thrust.kill()
	_fist.visible = false
	_carry_slot.transform = _open_pose
	return item


func _update_target(delta: float) -> void:
	_errand_hand.visible = carried == null and _focused_station == null
	var station := get_target_station()
	if station != _target:
		# Подобранная вещь к этому времени уже удалена.
		if is_instance_valid(_target):
			_target.on_target_lost()
		_target = station
	if station:
		station.while_targeted(self, delta)
	var prompt := station.get_prompt(self) if station else ""
	var status := station.get_status() if station else ""
	var item := carried
	if carried:
		status = (status + "\n" + carried.get_status()).strip_edges()
		_tongs.visible = carried.temperature > TONGS_TEMP and not _fist.visible
	else:
		_tongs.visible = false
		if station and station.workpiece and station.workpiece.is_in_group("workpieces"):
			item = station.workpiece
		if status.is_empty() and GameState.active_order and _is_world_empty():
			status = "Возьмите заготовку на стеллаже у горна"
	_hud.show_state(prompt, status.strip_edges(), item, station.get_gauge() if station else Vector3.ZERO)


## Нет ни одной заготовки ни в руках, ни на станциях.
func _is_world_empty() -> bool:
	return get_tree().get_first_node_in_group("workpieces") == null


## Шаги и лёгкое покачивание камеры.
func _update_steps(delta: float) -> void:
	if _focused_station or _is_camera_moving():
		return
	var pace := Vector2(velocity.x, velocity.z).length() if is_on_floor() else 0.0
	var before := int(_walked / STEP_LENGTH)
	_walked += pace * delta
	if int(_walked / STEP_LENGTH) != before:
		var is_inside := INDOORS.has_point(Vector2(global_position.x, global_position.z))
		_steps.stream = (STEPS if is_inside else GROUND_STEPS).pick_random()
		_steps.pitch_scale = randf_range(0.9, 1.1)
		_steps.play()
	var bob := sin(_walked / STEP_LENGTH * TAU) * 0.02 * minf(pace / speed, 1.0)
	_camera.position.y = lerpf(_camera.position.y, EYE_HEIGHT + bob, minf(delta * 12.0, 1.0))


func _open_pause() -> void:
	_was_captured = false
	get_tree().call_group("pause_menu", "open")


func _is_camera_moving() -> bool:
	return _camera_tween != null and _camera_tween.is_running()


func _kill_camera_tween() -> void:
	if _camera_tween:
		_camera_tween.kill()
