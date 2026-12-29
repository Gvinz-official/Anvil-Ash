class_name Player
extends CharacterBody3D
## Ходьба от первого лица, взаимодействие со станциями, перенос заготовки.

@export var speed: float = 3.5
@export var mouse_sensitivity: float = 0.0025

var carried: Workpiece
var _target: Station
## Станция, за которой закреплена камера; ходьба и обзор на это время отключены.
var _focused_station: Station
var _camera_rest: Transform3D
var _camera_tween: Tween
var _shake_tween: Tween

@onready var _camera: Camera3D = $Camera
@onready var _ray: RayCast3D = $Camera/InteractRay
@onready var _carry_slot: Marker3D = $Camera/CarrySlot
@onready var _prompt: Label = $HUD/Prompt
@onready var _status: Label = $HUD/Status
@onready var _power: ProgressBar = $HUD/Power
@onready var _order_label: Label = $HUD/Order


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameState.active_order_changed.connect(_update_order_label.unbind(1))
	GameState.money_changed.connect(_update_order_label.unbind(1))
	_update_order_label()


func _unhandled_input(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _focused_station and captured:
		_focused_station.focus_input(event)
	if event is InputEventMouseMotion:
		if _focused_station or not captured:
			return
		rotate_y(-event.relative.x * mouse_sensitivity)
		_camera.rotation.x = clampf(
			_camera.rotation.x - event.relative.y * mouse_sensitivity, -PI * 0.49, PI * 0.49
		)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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

	_update_target(delta)


func get_target_station() -> Station:
	return _focused_station if _focused_station else _ray.get_collider() as Station


## Закрепляет камеру над рабочей зоной станции.
func enter_focus(station: Station, view: Transform3D) -> void:
	_kill_camera_tween()
	_camera_rest = _camera.transform
	_focused_station = station
	$HUD/Crosshair.visible = false
	_camera_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_camera_tween.tween_property(_camera, "global_transform", view, 0.3)


func exit_focus() -> void:
	_kill_camera_tween()
	_focused_station = null
	$HUD/Crosshair.visible = true
	_camera.transform = _camera_rest


func shake(strength: float) -> void:
	if _shake_tween:
		_shake_tween.kill()
	_shake_tween = create_tween()
	for i in 4:
		var amount := strength * (1.0 - i / 4.0)
		_shake_tween.tween_property(_camera, "v_offset", amount * (-1.0 if i % 2 == 0 else 1.0), 0.03)
	_shake_tween.tween_property(_camera, "v_offset", 0.0, 0.03)


## Выпад изделием в руках; on_hit вызывается в момент удара.
func thrust_carried(on_hit: Callable) -> Tween:
	var rest := _carry_slot.transform
	var tween := create_tween()
	tween.tween_property(_carry_slot, "rotation:y", PI * 0.5, 0.12)
	tween.parallel().tween_property(_carry_slot, "position:z", -0.6, 0.12)
	tween.tween_property(_carry_slot, "position:z", -1.3, 0.08)
	tween.tween_callback(on_hit)
	tween.tween_property(_carry_slot, "transform", rest, 0.25)
	return tween


## Полоса силы замаха; 0 прячет её.
func set_power(value: float) -> void:
	_power.visible = value > 0.0
	_power.value = value


func carry(item: Workpiece) -> void:
	carried = item
	_carry_slot.add_child(item)
	item.transform = Transform3D.IDENTITY


func release() -> Workpiece:
	var item := carried
	carried = null
	_carry_slot.remove_child(item)
	return item


func _update_target(delta: float) -> void:
	var station := get_target_station()
	if station != _target:
		if _target:
			_target.on_target_lost()
		_target = station
	if station:
		station.while_targeted(self, delta)
	_prompt.text = station.get_prompt(self) if station else ""
	_status.text = station.get_status() if station else ""
	if carried:
		_status.text = (_status.text + "\n" + carried.get_status()).strip_edges()


func _kill_camera_tween() -> void:
	if _camera_tween:
		_camera_tween.kill()


func _update_order_label() -> void:
	var order := GameState.active_order
	_order_label.text = "Монеты: %d\n" % GameState.money
	if order == null:
		_order_label.text += "Нет активного заказа"
	else:
		_order_label.text += "Заказ: %s — %s, качество от %d%%, награда %d" % [
			order.customer_name, order.recipe.item_name, order.required_quality, order.reward
		]
