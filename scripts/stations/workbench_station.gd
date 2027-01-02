class_name WorkbenchStation
extends FocusStation
## Верстак: детали из recipe.assembly_parts ставятся по очереди. Мышь ведёт
## деталь, рука слегка дрожит, ЛКМ сажает деталь туда, где она сейчас.
## На готовом изделии здесь же режут узор: удерживая ЛКМ, ведут резец по линии.

const HOVER_HEIGHT := 0.015
const PITCH := 50.0
## Деталь занимает эту долю кадра: видно и посадку, и место вокруг.
const PART_FILL := Vector2(0.3, 0.42)
const MIN_PART_WIDTH := 0.3
## От длинной детали показывают только стык: целиком она увела бы камеру далеко.
const MAX_PART_LENGTH := 0.25
const JOINT_VIEW := 0.1
## Возле места посадки рука замирает: остаётся эта доля дрожи.
const STEADY_DRIFT := 0.35
## Где появляется деталь относительно места посадки, в долях ширины кадра.
const START_OFFSET := Vector2(0.17, 0.1)
const GHOST_FAR := Color(0.25, 0.65, 1.0, 0.3)
const GHOST_NEAR := Color(0.3, 1.0, 0.45, 0.4)
const METAL_CLICK := preload("res://assets/audio/metal_click.wav")
const WOOD_KNOCK := preload("res://assets/audio/wood_knock.wav")

## Насколько тиски гасят дрожь за уровень.
const VISE_BONUS := 0.25

## Размах дрожания руки, м.
@export var drift_strength: float = 0.012

## Быстрее резец не идёт, доля узора в секунду.
const CARVE_SPEED := 0.3
## Как далеко вперёд от резца ищется линия, доля узора.
const CARVE_AHEAD := 0.1
## У резца рука твёрже, чем с деталью на весу.
const CARVE_DRIFT := 0.35

var _held: MeshInstance3D
var _ghost: MeshInstance3D
var _time := 0.0

@onready var _graver: Node3D = $Graver
@onready var _guide: Node3D = $Guide
@onready var _carve_sound: AudioStreamPlayer3D = $CarveSound
@onready var _sound: AudioStreamPlayer3D = $FitSound


func _process(delta: float) -> void:
	_time += delta
	if _held:
		var point := _held_point()
		var target := workpiece.get_next_part().target
		var distance := Vector2(point.x - target.x, point.z - target.z).length()
		# Вдали деталь приподнята, чтобы не проходить сквозь изделие.
		_held.position = point + Vector3.UP * (HOVER_HEIGHT * workpiece.recipe.work_scale + minf(distance * 0.6, 0.05))
		# Контур зеленеет, когда деталь над своим местом.
		var fit := clampf(1.0 - distance / (Workpiece.FIT_TOLERANCE * workpiece.recipe.work_scale * 0.5), 0.0, 1.0)
		(_ghost.material_override as StandardMaterial3D).albedo_color = GHOST_FAR.lerp(GHOST_NEAR, fit)
	var is_carving := _player != null and _can_engrave()
	_graver.visible = is_carving
	_guide.visible = is_carving
	if is_carving:
		var presses := Input.is_action_pressed("strike")
		var tip := _graver_point()
		_graver.position = _slot.position + tip + Vector3.UP * (0.0 if presses else 0.012)
		_guide.position = _slot.position + _get_engraving_point(workpiece.engraving_progress) + Vector3.UP * 0.001
		if presses:
			carve(tip, delta)
		if _carve_sound.playing != presses:
			_carve_sound.playing = presses
	elif _carve_sound.playing:
		_carve_sound.stop()


func _can_engrave() -> bool:
	return workpiece != null and workpiece.get_engraving_blocker().is_empty()


## Точка на линии узора: 0 — начало, 1 — конец.
func _get_engraving_point(progress: float) -> Vector3:
	var span := workpiece.recipe.engrave_range
	return workpiece.get_line_point(lerpf(span.x, span.y, progress))


## Ведёт резец к точке; узор растёт, пока она впереди уже нарезанного.
func carve(point: Vector3, delta: float) -> void:
	var best := workpiece.engraving_progress
	var best_distance := INF
	for i in 21:
		var progress := minf(workpiece.engraving_progress + CARVE_AHEAD * i / 20.0, 1.0)
		var spot := _get_engraving_point(progress)
		var distance := Vector2(spot.x - point.x, spot.z - point.z).length()
		if distance < best_distance:
			best_distance = distance
			best = progress
	var band := workpiece.get_shape().end_size.z * 0.35
	if best_distance > band * 2.0:
		_feedback = "Резец ушёл с линии"
		return
	_feedback = ""
	workpiece.engrave(minf(best, workpiece.engraving_progress + CARVE_SPEED * delta), clampf(best_distance / band, 0.0, 1.0))
	if workpiece.is_engraved():
		_feedback = "Узор готов: %d%%" % (workpiece.engraving_quality * 100.0)
		if _player:
			_player.move_focus(_get_view(), VIEW_FOV)


func _graver_point() -> Vector3:
	var drift := _get_drift() * CARVE_DRIFT
	return Vector3(aim.x + drift.x, _get_engraving_point(workpiece.engraving_progress).y, aim.y + drift.y)


func get_prompt(player: Player) -> String:
	if _player == null:
		return super(player)
	if _held:
		return "[ЛКМ] Поставить: %s   [E] Забрать" % workpiece.get_next_part().display_name
	if _can_engrave():
		return "[ЛКМ] Держать и вести резец по линии от метки   [E] Забрать"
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
	if _held == null and _can_engrave():
		var start := _get_engraving_point(0.0)
		var end := _get_engraving_point(1.0)
		var from := _get_engraving_point(workpiece.engraving_progress)
		var place := _frame((start + end) * 0.5, Vector3(absf(end.x - start.x), 0.0, 0.08), PITCH, Vector2(0.55, 0.4), 0.3)
		aim_center = Vector2(start.x + end.x, start.z + end.z) * 0.5
		aim_limit = Vector2(absf(end.x - start.x) * 0.5 + 0.03, 0.06)
		aim = Vector2(from.x, from.z)
		return place
	if _held == null:
		var bounds := workpiece.get_bounds()
		return _frame(bounds.get_center(), bounds.size, PITCH, Vector2(0.62, 0.55), 0.4 * workpiece.recipe.work_scale)
	var part := workpiece.get_next_part()
	var center := part.target
	var extents := part.get_extents()
	if extents[extents.max_axis_index()] > MAX_PART_LENGTH:
		center = part.get_joint()
		extents = extents.min(Vector3.ONE * JOINT_VIEW)
	var view := _frame(center, extents, PITCH, PART_FILL, MIN_PART_WIDTH * workpiece.recipe.work_scale)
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
	_held = part.create_instance(workpiece.style)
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
	var target := workpiece.get_next_part().target
	var distance := aim.distance_to(Vector2(target.x, target.z))
	var near := clampf(distance / (Workpiece.FIT_TOLERANCE * workpiece.recipe.work_scale * 1.5), 0.0, 1.0)
	var drift := _get_drift() * lerpf(STEADY_DRIFT, 1.0, near)
	return Vector3(aim.x + drift.x, target.y, aim.y + drift.y)


func _get_drift() -> Vector2:
	return Vector2(
		sin(_time * 2.3) + 0.5 * sin(_time * 5.1), sin(_time * 1.9 + 1.0) + 0.5 * sin(_time * 4.3)
	) * drift_strength * workpiece.recipe.work_scale * (1.0 - VISE_BONUS * GameState.get_upgrade(&"vise")) / 1.5
