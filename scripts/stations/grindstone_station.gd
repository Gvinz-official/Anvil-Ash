class_name GrindstoneStation
extends FocusStation
## Точильный круг: мышь ведёт вещь вдоль, удержание "strike" прижимает её к камню.
## Каждое место нужно довести до блеска и не снять лишнего.

## Сколько секунд занимает один участок.
const SPOT_TIME := 0.5
const LIFT := 0.03
const SPIN_SPEED := 9.0
const SPIN_UP := 6.0
const PITCH := 42.0

var _u := 0.5
var _spin := 0.0
var _is_pressing := false

@onready var _wheel: Node3D = $Wheel
@onready var _sparks: GPUParticles3D = $Sparks
@onready var _sound: AudioStreamPlayer3D = $GrindSound


func get_prompt(player: Player) -> String:
	if _player == null:
		if player.carried and player.carried.get_polish_blocker():
			return "%s: %s" % [station_name, player.carried.get_polish_blocker().to_lower()]
		return super(player)
	if workpiece.get_polish_blocker():
		return "[E] Забрать"
	return "[ЛКМ] Прижать к камню, мышью вести вдоль   [E] Забрать"


func interact(player: Player) -> void:
	if player.carried and player.carried.get_polish_blocker():
		return
	super(player)
	if workpiece == null:
		set_pressing(false)
		player.set_polish([], 0.0)


func focus_input(event: InputEvent) -> void:
	super(event)
	_u = clampf(0.5 + aim.x / maxf(aim_limit.x * 2.0, 0.001), 0.0, 1.0)


func _process(delta: float) -> void:
	if _player:
		set_pressing(Input.is_action_pressed("strike"))
	advance(delta)


func set_pressing(value: bool) -> void:
	_is_pressing = value and workpiece != null and workpiece.get_polish_blocker().is_empty()


## u — место вещи над камнем, 0..1.
func set_spot(u: float) -> void:
	_u = u


func advance(delta: float) -> void:
	_spin = move_toward(_spin, 1.0 if _is_pressing else 0.0, SPIN_UP * delta * (1.0 if _is_pressing else 0.15))
	_wheel.rotation.x += _spin * SPIN_SPEED * delta
	_sparks.emitting = _is_pressing and _spin > 0.5
	if _sparks.emitting and not _sound.playing:
		_sound.play()
	elif not _sparks.emitting and _sound.playing:
		_sound.stop()
	if workpiece == null:
		return
	if _sparks.emitting:
		if workpiece.grind(_u, delta / SPOT_TIME):
			_feedback = "Здесь уже блестит — ведите дальше, иначе снимете лишнее"
		else:
			_feedback = ""
		if workpiece.stage_scores.has("polishing"):
			_feedback = "Сияет! Полировка %d%%" % workpiece.stage_scores["polishing"]
			set_pressing(false)
	if _player:
		_player.set_polish(workpiece.polish, _u)
	_hold_item()


## Вещь лежит на камне той точкой, которую точат; купол катится по нему боком.
func _hold_item() -> void:
	var step := 1.0 / ForgeMeshBuilder.SEGMENTS
	var along := (workpiece.get_line_point(_u + step) - workpiece.get_line_point(_u - step)).normalized()
	var is_sheet := workpiece.get_shape().is_sheet()
	var up := Vector3(-along.y, along.x, 0.0) if is_sheet else Vector3.UP
	var frame := Basis(along, up, along.cross(up))
	var turn := (Basis(Vector3.RIGHT, PI) if is_sheet else Basis.IDENTITY) * frame.transposed()
	var contact := workpiece.get_line_point(_u)
	if not is_sheet:
		contact.y = 0.0
	var lift := 0.0 if _is_pressing else LIFT * workpiece.recipe.work_scale
	workpiece.transform = Transform3D(turn, Vector3.UP * lift - turn * contact)


func _get_view() -> Transform3D:
	var size := workpiece.get_bounds().size
	_u = 0.5
	aim_limit = Vector2(maxf(size.x, size.z) * 0.5, 0.0)
	return _frame(Vector3.ZERO, Vector3(size.x, 0.05, 0.1), PITCH, Vector2(0.45, 0.5), 0.75 * lerpf(workpiece.recipe.work_scale, 1.0, 0.15))


func _on_workpiece_taken(_item: Workpiece) -> void:
	set_pressing(false)
