class_name SortieFighter
extends CharacterBody3D
## Боец от первого лица: Рута на вылазке или кузнец на боевой проверке.
## Удержание ЛКМ — замах, отпускание — удар;
## ПКМ или пробел — щит. Щит, поднятый перед самым ударом врага, парирует.

signal downed
signal health_changed
## Удар принят на щит или отбит.
signal guarded

const WORKPIECE := preload("res://scenes/Workpiece.tscn")
const SWORD := preload("res://data/recipes/short_sword.tres")
const SHIELD := preload("res://data/recipes/round_shield.tres")
const RING := preload("res://assets/audio/test_ring.wav")
const KNOCK := preload("res://assets/audio/wood_knock.wav")
const HIT := preload("res://assets/audio/hit_armor.wav")
const WHOOSH := preload("res://assets/audio/whoosh.wav")

const EYE_HEIGHT := 1.65
const SPEED := 3.9
const MOUSE_SENSITIVITY := 0.0025
const MAX_HEALTH := 100.0
const MAX_GUARD := 100.0
const GUARD_REGEN := 16.0
const GUARD_BREAK_TIME := 1.6
const PARRY_TIME := 0.28
const PARRY_STAGGER := 1.6
const MIN_POWER := 0.35
const SWING_TIME := 0.42

## Положение и наклон меча в руке, градусы.
const SWORD_REST := [Vector3(0.34, -0.36, -0.62), Vector3(-28, 0, -14)]
const SWORD_RAISED := [Vector3(0.46, -0.12, -0.5), Vector3(18, -10, -46)]
const SWORD_LOW := [Vector3(-0.22, -0.4, -0.72), Vector3(-92, 0, 48)]
## Плечо героя относительно камеры, за краем кадра: к нему всегда тянется рукав.
const SHOULDER := Vector3(0.42, -0.55, 0.12)
const WRIST_TO_SLEEVE := 0.21
const SHIELD_REST := Vector3(-0.5, -0.52, -0.68)
const SHIELD_RAISED := Vector3(-0.1, -0.24, -0.6)

var health := MAX_HEALTH
var guard := MAX_GUARD
## Острота клинка: плохой меч тупится от каждого удара.
var edge := 1.0
var sword_quality := 1.0
var shield_quality := 1.0
## Чем бьёт; менять до add_child().
var weapon: CraftRecipe = SWORD
## Доля урона, которую гасит доспех.
var armor := 0.0
var is_blocking := false
## 0, пока замаха нет.
var charge := 0.0

var _charging := false
var _block_time := 0.0
var _swing_left := 0.0
var _swing_power := 0.0
var _swing_landed := false
var _broken_left := 0.0
var _was_captured := false
var _walked := 0.0
var _shake := 0.0

@onready var _camera: Camera3D = $Camera
@onready var _sword: Node3D = $Camera/Sword
@onready var _shield: Node3D = $Camera/Shield
@onready var _sound: AudioStreamPlayer = $Sound
@onready var _impact: AudioStreamPlayer = $Impact
@onready var _steps: AudioStreamPlayer = $Steps


## Качество 0..100; вызывать до add_child().
func setup(sword: float, shield: float) -> void:
	sword_quality = clampf(sword / 100.0, 0.0, 1.0)
	shield_quality = clampf(shield / 100.0, 0.0, 1.0)


func _ready() -> void:
	_sword.get_node("Hold").add_child(_make_item(weapon, _get_grip_offset()))
	_shield.get_node("Hold").add_child(_make_item(SHIELD, Vector3.ZERO))
	_pose(_sword, SWORD_REST, 1.0)
	_reach_from_shoulder()
	_shield.position = SHIELD_REST
	_camera.fov = GameState.fov
	GameState.fov_changed.connect(_camera.set_fov)


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_was_captured = false


func _unhandled_input(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		var turn: Vector2 = GameState.scale_look(event.relative) * MOUSE_SENSITIVITY
		rotate_y(-turn.x)
		_camera.rotation.x = clampf(_camera.rotation.x - turn.y, -1.2, 1.2)
	elif event.is_action_pressed("ui_cancel"):
		get_tree().call_group("pause_menu", "open")
	elif event is InputEventMouseButton and event.pressed and not captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var pace := SPEED * (0.55 if is_blocking else 1.0)
	velocity = basis * Vector3(input.x, 0.0, input.y) * pace
	move_and_slide()
	position.y = 0.0
	_update_guard(delta)
	_update_strike(delta)
	_animate(delta)

	# Браузер сам отпускает курсор по Esc и не присылает нажатие.
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _was_captured and not captured:
		get_tree().call_group("pause_menu", "open")
	_was_captured = captured


func make_current() -> void:
	_camera.make_current()


func is_guard_broken() -> bool:
	return _broken_left > 0.0


## Урон удара с учётом качества и остроты клинка.
func get_damage(power: float) -> float:
	return weapon.strike_damage * power * lerpf(0.55, 1.0, sword_quality) * edge


func receive_hit(damage: float, attacker: SortieSoldier) -> void:
	if health <= 0.0:
		return
	var to_attacker := ((attacker.global_position - global_position) * Vector3(1, 0, 1)).normalized()
	if is_blocking and to_attacker.dot(-global_basis.z) > 0.3:
		if _block_time <= PARRY_TIME:
			guarded.emit()
			attacker.stagger(PARRY_STAGGER)
			attacker.push_back(global_position, 3.0)
			_play_impact(RING, 1.0)
			_shake = 0.012
			return
		# Крепкий щит гасит удар, плохой быстро отбивает руку.
		guard -= damage * lerpf(2.6, 1.4, shield_quality)
		_play_impact(KNOCK, 0.8)
		_shake = 0.02
		if guard <= 0.0:
			guard = 0.0
			_broken_left = GUARD_BREAK_TIME
			is_blocking = false
		guarded.emit()
		return
	health = maxf(health - damage * (1.0 - armor), 0.0)
	_play_impact(HIT, 0.8)
	_shake = 0.05
	health_changed.emit()
	if health <= 0.0:
		downed.emit()


func heal(amount: float) -> void:
	health = minf(health + amount, MAX_HEALTH)
	health_changed.emit()


func _update_guard(delta: float) -> void:
	_broken_left = maxf(_broken_left - delta, 0.0)
	var wants := (Input.is_action_pressed("block") or Input.is_action_pressed("bellows")) and _broken_left <= 0.0 and _swing_left <= 0.0
	if wants and not is_blocking:
		_block_time = 0.0
		_charging = false
		charge = 0.0
	is_blocking = wants
	if is_blocking:
		_block_time += delta
	else:
		guard = minf(guard + GUARD_REGEN * delta, MAX_GUARD)


func _update_strike(delta: float) -> void:
	if _swing_left > 0.0:
		_swing_left -= delta
		if not _swing_landed and _swing_left < SWING_TIME * 0.65:
			_swing_landed = true
			_land_strike()
		return
	if is_blocking:
		return
	if Input.is_action_just_pressed("strike"):
		_charging = true
	if not _charging:
		return
	if Input.is_action_pressed("strike"):
		charge = minf(charge + delta / weapon.strike_charge, 1.0)
		return
	_swing_power = maxf(charge, MIN_POWER)
	_charging = false
	charge = 0.0
	_swing_left = SWING_TIME
	_swing_landed = false
	_sound.stream = WHOOSH
	_sound.pitch_scale = lerpf(1.35, 0.9, _swing_power)
	_sound.play()


## Бьёт ближайшего врага перед собой, а полным замахом — всех, кого задел.
func _land_strike() -> void:
	get_tree().call_group("breakables", "hit_from", global_position, -global_basis.z, weapon.strike_reach)
	var targets: Array[SortieSoldier] = []
	for enemy: SortieSoldier in get_tree().get_nodes_in_group("sortie_enemies"):
		var offset := (enemy.global_position - global_position) * Vector3(1, 0, 1)
		if enemy.is_down() or offset.length() > weapon.strike_reach:
			continue
		if offset.normalized().dot(-global_basis.z) > 0.72:
			targets.append(enemy)
	if targets.is_empty():
		return
	targets.sort_custom(func(a: SortieSoldier, b: SortieSoldier) -> bool:
		return (
			global_position.distance_squared_to(a.global_position)
			< global_position.distance_squared_to(b.global_position)
		)
	)
	if _swing_power < 1.0:
		targets.resize(1)
	var blocked := false
	for enemy in targets:
		var result := enemy.take_hit(get_damage(_swing_power), _swing_power, global_position)
		blocked = blocked or result == SortieSoldier.HitResult.BLOCKED
	edge = maxf(edge - lerpf(0.05, 0.0, sword_quality), 0.5)
	_play_impact(KNOCK if blocked else HIT, lerpf(1.2, 0.9, _swing_power))
	_shake = 0.015 * _swing_power


func _animate(delta: float) -> void:
	var weight := minf(delta * 12.0, 1.0)
	if _swing_left > 0.0:
		_pose(_sword, SWORD_LOW, minf(delta * 22.0, 1.0))
	elif _charging:
		_pose(_sword, SWORD_RAISED, weight)
	else:
		_pose(_sword, SWORD_REST, weight)
	_reach_from_shoulder()
	_shield.position = _shield.position.lerp(
		SHIELD_RAISED if is_blocking else SHIELD_REST, minf(delta * 20.0, 1.0)
	)

	var before := int(_walked / 1.6)
	_walked += velocity.length() * delta
	if int(_walked / 1.6) != before:
		_steps.stream = Player.STEPS.pick_random()
		_steps.play()
	_shake = move_toward(_shake, 0.0, delta * 0.12)
	# Плавное покачивание вместо дрожи: соседние кадры близки друг к другу.
	var beat := Time.get_ticks_msec() * 0.001
	_camera.h_offset = _shake * 0.7 * sin(beat * 31.0)
	_camera.v_offset = _shake * 0.7 * sin(beat * 43.0 + 1.0)
	_camera.position.y = EYE_HEIGHT + sin(_walked / 1.6 * TAU) * 0.025


func _reach_from_shoulder() -> void:
	var along := (SHOULDER - _sword.position).normalized()
	var side := Vector3.UP.cross(along).normalized()
	var arm := Transform3D(
		Basis(side, along.cross(side), along), _sword.position + along * WRIST_TO_SLEEVE
	)
	for part: Node3D in [$Camera/Sword/Bracer, $Camera/Sword/Sleeve]:
		part.transform = _sword.transform.affine_inverse() * arm


func _pose(node: Node3D, pose: Array, weight: float) -> void:
	var goal := Quaternion.from_euler((pose[1] as Vector3) * PI / 180.0)
	node.position = node.position.lerp(pose[0], weight)
	node.quaternion = node.quaternion.slerp(goal, weight)


func _play_impact(stream: AudioStream, pitch: float) -> void:
	_impact.stream = stream
	_impact.pitch_scale = pitch * randf_range(0.93, 1.07)
	_impact.play()


## Рукоять ложится в кулак, какой бы длины ни был клинок.
func _get_grip_offset() -> Vector3:
	for part in weapon.assembly_parts:
		if part.id == &"grip":
			return Vector3(-part.target.x, 0.0, -part.target.z if weapon.hold_turn else 0.0)
	return Vector3.ZERO


func _make_item(recipe: CraftRecipe, offset: Vector3) -> Workpiece:
	var item: Workpiece = WORKPIECE.instantiate()
	item.setup(recipe)
	item.finish()
	# Топор и копьё держат поперёк: боёк смотрит вперёд.
	item.rotation.y = deg_to_rad(recipe.hold_turn)
	item.position = offset.rotated(Vector3.UP, item.rotation.y)
	# Это не заготовка в кузнице, подсказки её учитывать не должны.
	item.remove_from_group("workpieces")
	return item
