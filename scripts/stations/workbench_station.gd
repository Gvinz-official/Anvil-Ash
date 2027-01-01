class_name WorkbenchStation
extends FocusStation
## Верстак: детали из recipe.assembly_parts ставятся по очереди. Мышь ведёт
## деталь, рука слегка дрожит, ЛКМ сажает деталь туда, где она сейчас.

const HOVER_HEIGHT := 0.015
const PITCH := 50.0
## Деталь занимает эту долю кадра: видно и посадку, и место вокруг.
const PART_FILL := Vector2(0.3, 0.42)
const MIN_PART_WIDTH := 0.3
## Где появляется деталь относительно места посадки, в долях ширины кадра.
const START_OFFSET := Vector2(0.17, 0.1)
const GHOST_FAR := Color(0.25, 0.65, 1.0, 0.3)
const GHOST_NEAR := Color(0.3, 1.0, 0.45, 0.4)
const METAL_CLICK := preload("res://assets/audio/metal_click.wav")
const WOOD_KNOCK := preload("res://assets/audio/wood_knock.wav")

## Размах дрожания руки, м.
## Насколько тиски гасят дрожь за уровень.
const VISE_BONUS := 0.25

@export var drift_strength: float = 0.012

var _held: MeshInstance3D
var _ghost: MeshInstance3D
var _time := 0.0

@onready var _sound: AudioStreamPlayer3D = $FitSound


func _process(delta: float) -> void:
	_time += delta
	if _held:
		var point := _held_point()
		var target := workpiece.get_next_part().target
		var distance := Vector2(point.x - target.x, point.z - target.z).length()
		# Вдали деталь приподнята, чтобы не проходить сквозь изделие.
		_held.position = point + Vector3.UP * (HOVER_HEIGHT + minf(distance * 0.6, 0.05))
		# Контур зеленеет, когда деталь над своим местом.
		var fit := clampf(1.0 - distance / (Workpiece.FIT_TOLERANCE * 0.5), 0.0, 1.0)
		(_ghost.material_override as StandardMaterial3D).albedo_color = GHOST_FAR.lerp(GHOST_NEAR, fit)


func get_prompt(player: Player) -> String:
	if _player == null:
		return super(player)
	if _held:
		return "[ЛКМ] Поставить: %s   [E] Забрать" % workpiece.get_next_part().display_name
	if workpiece.is_assembled:
		return "[Пробел] Разобрать   [E] Забрать"
	return "%s   [E] Забрать" % workpiece.get_assembly_blocker()


func focus_input(event: InputEvent) -> void:
	super(event)
	if event.is_action_pressed("strike") and _held:
		fit_part()
	elif event.is_action_pressed("bellows") and workpiece.is_assembled:
		workpiece.clear_parts()
		_feedback = "Разобрано"
		_show_next_part()
		_player.move_focus(_get_view(), VIEW_FOV)


## Посадить деталь, которая сейчас в руке.
func fit_part() -> void:
	var part := workpiece.get_next_part()
	var score := workpiece.place_part(_held_point())
	if score < 0.0:
		_feedback = "Мимо — подведите деталь к контуру"
		return
	_sound.stream = METAL_CLICK if part.metallic > 0.0 else WOOD_KNOCK
	_sound.play()
	_player.shake(0.004)
	if score > 85.0:
		_feedback = "Точно по месту"
	elif score > 50.0:
		_feedback = "Чуть сбито"
	else:
		_feedback = "Криво"
	if workpiece.is_assembled:
		_feedback += ". Сборка %d%%" % workpiece.stage_scores["assembly"]
	_show_next_part()
	_player.move_focus(_get_view(), VIEW_FOV)


## Крупно — место следующей детали; собранное изделие видно целиком.
func _get_view() -> Transform3D:
	if _held == null:
		var bounds := workpiece.get_bounds()
		return _frame(bounds.get_center(), bounds.size, PITCH, Vector2(0.62, 0.55), 0.4)
	var part := workpiece.get_next_part()
	var view := _frame(part.target, part.get_extents(), PITCH, PART_FILL, MIN_PART_WIDTH)
	var width := aim_speed * MOUSE_TRAVEL
	aim_center = Vector2(part.target.x, part.target.z)
	aim_limit = Vector2(0.4, 0.2) * width
	aim = aim_center + START_OFFSET * width
	return view


func _on_workpiece_placed(_item: Workpiece) -> void:
	_show_next_part()


func _on_workpiece_taken(_item: Workpiece) -> void:
	_clear_held()


func _show_next_part() -> void:
	_clear_held()
	if workpiece.get_assembly_blocker():
		return
	var part := workpiece.get_next_part()
	if part == null:
		return
	_held = part.create_instance()
	_slot.add_child(_held)
	_ghost = part.create_instance()
	_ghost.position = part.target
	# Контур видно сквозь изделие.
	var material := _ghost.material_override as StandardMaterial3D
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.emission_enabled = false
	material.albedo_color = GHOST_FAR
	_slot.add_child(_ghost)


func _clear_held() -> void:
	if _held:
		_held.queue_free()
		_ghost.queue_free()
	_held = null
	_ghost = null


func _held_point() -> Vector3:
	var drift := Vector2(
		sin(_time * 2.3) + 0.5 * sin(_time * 5.1), sin(_time * 1.9 + 1.0) + 0.5 * sin(_time * 4.3)
	) * drift_strength * (1.0 - VISE_BONUS * GameState.get_upgrade(&"vise")) / 1.5
	var height := workpiece.get_next_part().target.y
	return Vector3(aim.x + drift.x, height, aim.y + drift.y)
