class_name Player
extends CharacterBody3D
## Ходьба от первого лица, взаимодействие со станциями, перенос заготовки.

@export var speed: float = 3.5
@export var mouse_sensitivity: float = 0.0025

var carried: Workpiece

@onready var _camera: Camera3D = $Camera
@onready var _ray: RayCast3D = $Camera/InteractRay
@onready var _carry_slot: Marker3D = $Camera/CarrySlot
@onready var _prompt: Label = $HUD/Prompt
@onready var _order_label: Label = $HUD/Order


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameState.active_order_changed.connect(_update_order_label)
	_update_order_label(GameState.active_order)


func _unhandled_input(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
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
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := basis * Vector3(input.x, 0.0, input.y)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()

	var station := get_target_station()
	_prompt.text = station.get_prompt(self) if station else ""


func get_target_station() -> Station:
	return _ray.get_collider() as Station


func carry(item: Workpiece) -> void:
	carried = item
	_carry_slot.add_child(item)
	item.transform = Transform3D.IDENTITY


func release() -> Workpiece:
	var item := carried
	carried = null
	_carry_slot.remove_child(item)
	return item


func _update_order_label(order: OrderData) -> void:
	if order == null:
		_order_label.text = "Нет активного заказа"
	else:
		_order_label.text = "Заказ: %s — %s, качество от %d%%, награда %d" % [
			order.customer_name, order.recipe.item_name, order.required_quality, order.reward
		]
