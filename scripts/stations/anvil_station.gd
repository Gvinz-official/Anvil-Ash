class_name AnvilStation
extends FocusStation
## Наковальня: мышь ведёт молот, удержание "strike" набирает силу, отпускание бьёт.

signal struck(result: Workpiece.StrikeResult, power: float)

const CHARGE_TIME := 0.7
## На сколько улучшенный молот сокращает замах за уровень.
const CHARGE_BONUS := 0.18
const MIN_POWER := 0.15
const HOVER_HEIGHT := 0.07
const RAISE_HEIGHT := 0.11
## Наклон молота на полном замахе, рад.
const RAISE_TILT := 0.3
## Угол взгляда вниз: на прут смотрим круче, на лист — сбоку, чтобы видеть купол.
const BAR_PITCH := 52.0
const SHEET_PITCH := 40.0
const DOME_HEIGHT := 0.13
## Цвет метки и совет для каждого приёма (CraftRecipe.Technique).
const TECHNIQUE_COLORS: Array[Color] = [
	Color(0.0, 0.2, 0.9), Color(0.0, 0.55, 0.75), Color(0.45, 0.1, 0.8), Color(0.85, 0.05, 0.05), Color(0.95, 0.55, 0.0),
]
const TECHNIQUE_HINTS: Array[String] = [
	"бейте по метке", "частые удары вполсилы", "ровный удар чуть сильнее среднего",
	"бейте со всего маху", "нужен белый жар и крепкий удар",
]
const HITSTOP_TIME := 0.03
const HOT_HITS: Array[AudioStream] = [
	preload("res://assets/audio/hammer_hot_1.wav"),
	preload("res://assets/audio/hammer_hot_2.wav"),
	preload("res://assets/audio/hammer_hot_3.wav"),
]
const COLD_HIT := preload("res://assets/audio/hammer_cold.wav")
const EMPTY_HIT := preload("res://assets/audio/anvil_ring.wav")
const CRACK := preload("res://assets/audio/crack.wav")

var _charge := -1.0
var _swing: Tween
var _markers: Array[MeshInstance3D] = []

@onready var _hammer: Node3D = $Hammer
@onready var _tongs: Node3D = $Tongs
@onready var _sparks: GPUParticles3D = $Sparks
@onready var _scale: GPUParticles3D = $Scale
@onready var _sound: AudioStreamPlayer3D = $HitSound


func _process(delta: float) -> void:
	if _player == null:
		return
	if _charge >= 0.0:
		_charge = minf(_charge + delta / (CHARGE_TIME * (1.0 - CHARGE_BONUS * GameState.get_upgrade(&"hammer"))), 1.0)
	_player.set_power(maxf(_charge, 0.0), CraftRecipe.POWER_WINDOWS[_get_aimed_technique()])
	if not _is_swinging():
		var raise := (HOVER_HEIGHT + RAISE_HEIGHT * maxf(_charge, 0.0)) * _hammer.scale.x
		_hammer.position = _aim_position() + Vector3.UP * raise
		_hammer.rotation.z = -RAISE_TILT * maxf(_charge, 0.0)
	_update_markers()


func _get_aimed_technique() -> CraftRecipe.Technique:
	var zone := workpiece.find_zone(Vector3(aim.x, 0.0, aim.y)) if workpiece else -1
	return workpiece.recipe.get_technique(zone) if zone >= 0 and not workpiece.is_zone_done(zone) else CraftRecipe.Technique.SHAPE


func get_status() -> String:
	var technique := _get_aimed_technique()
	if workpiece == null or technique == CraftRecipe.Technique.SHAPE or _feedback:
		return super()
	return "%s: %s\n%s" % [
		CraftRecipe.TECHNIQUE_NAMES[technique].capitalize(), TECHNIQUE_HINTS[technique], workpiece.get_status()
	]


func get_prompt(player: Player) -> String:
	if _player:
		return "[ЛКМ] Держать — замах, отпустить — удар   [E] Забрать"
	return super(player)


func focus_input(event: InputEvent) -> void:
	super(event)
	if event.is_action_pressed("strike") and not _is_swinging():
		_charge = 0.0
	elif event.is_action_released("strike") and _charge >= 0.0:
		swing(maxf(_charge, MIN_POWER))
		_charge = -1.0


func swing(power: float) -> void:
	_swing = create_tween()
	_swing.tween_property(_hammer, "position", _aim_position(), 0.07).set_ease(Tween.EASE_IN).set_trans(
		Tween.TRANS_QUAD
	)
	_swing.parallel().tween_property(_hammer, "rotation:z", 0.0, 0.07)
	_swing.tween_callback(_impact.bind(power))
	_swing.tween_property(_hammer, "position", _aim_position() + Vector3.UP * HOVER_HEIGHT * _hammer.scale.x, 0.14)


func _impact(power: float) -> void:
	var point := to_global(_aim_position())
	var result := workpiece.strike(workpiece.to_local(point), power)
	_feedback = _describe(result)
	_play_effects(result, power, point)
	_update_tongs()
	struck.emit(result, power)


## Камера встаёт так, чтобы изделие крупно лежало на наковальне.
func _get_view() -> Transform3D:
	var shape := workpiece.get_shape()
	var footprint := shape.get_footprint()
	var height := DOME_HEIGHT if shape.is_sheet() else 0.0
	var scale_factor := workpiece.recipe.work_scale
	aim_limit = Vector2(footprint.x * 0.5 + 0.06 * scale_factor, maxf(footprint.y * 0.5, 0.05 * scale_factor) + 0.05 * scale_factor)
	return _frame(
		Vector3.UP * height * 0.4,
		Vector3(footprint.x, height, footprint.y),
		SHEET_PITCH if shape.is_sheet() else BAR_PITCH,
		Vector2(0.62, 0.6), 0.62 * scale_factor
	)


## Клещи держат изделие за левый край и следуют за его формой.
func _update_tongs() -> void:
	var bounds := workpiece.get_bounds()
	var grip := workpiece.get_zone_point(0)
	# У дуги левый край — это изгиб, а держать надо за конец.
	var shape := workpiece.get_shape()
	var is_curved := shape.bend_degrees != 0.0 and not shape.is_sheet()
	var edge := grip.x - 0.03 * workpiece.recipe.work_scale if is_curved else bounds.position.x + 0.015 * workpiece.recipe.work_scale
	_tongs.position = _slot.position + Vector3(edge, 0.012, grip.z)


func _describe(result: Workpiece.StrikeResult) -> String:
	if result.cracked:
		return "Металл треснул!"
	if result.zone < 0:
		return "Мимо"
	if workpiece.is_scrap():
		return "Это уже брак"
	if result.completed:
		return "Форма готова!"
	if result.heat < 0.5:
		return "Металл остыл — может треснуть!"
	if result.technique == CraftRecipe.Technique.WELD and workpiece.get_weld_heat() < 0.5:
		return "Шов не схватился: для сварки грейте до %d °C" % workpiece.recipe.get_weld_temp()
	if result.power_fit < 0.5:
		return "%s: %s" % [CraftRecipe.TECHNIQUE_NAMES[result.technique].capitalize(), TECHNIQUE_HINTS[result.technique]]
	if result.overworked:
		return "Перебор: бейте слабее по готовым местам"
	if result.accuracy > 0.75:
		return "Отлично!"
	return "Хорошо" if result.accuracy > 0.4 else "Неточно"


func _play_effects(result: Workpiece.StrikeResult, power: float, point: Vector3) -> void:
	var glow := HeatScale.get_glow(workpiece.temperature) if result.zone >= 0 else 0.0
	# Промах звенит по самой наковальне; холодная заготовка отвечает глухо.
	if result.cracked:
		_sound.stream = CRACK
	elif result.zone < 0:
		_sound.stream = EMPTY_HIT
	else:
		_sound.stream = HOT_HITS.pick_random() if glow > 0.3 else COLD_HIT
	_sound.pitch_scale = randf_range(0.94, 1.06)
	_sound.volume_db = lerpf(-12.0, 0.0, power)
	_sound.play()
	if glow > 0.0:
		_burst(_sparks, point, power * glow)
		_burst(_scale, point, power)
	_player.shake(0.002 + 0.007 * power)
	_hitstop()


func _burst(particles: GPUParticles3D, point: Vector3, strength: float) -> void:
	particles.global_position = point
	particles.amount_ratio = clampf(strength, 0.1, 1.0)
	particles.restart()


func _hitstop() -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(HITSTOP_TIME, true, false, true).timeout
	Engine.time_scale = 1.0


func _is_swinging() -> bool:
	return _swing != null and _swing.is_running()


## Точка под молотом: на поверхности заготовки или на самой наковальне.
func _aim_position() -> Vector3:
	var point := _slot.position + Vector3(aim.x, 0.0, aim.y)
	if workpiece:
		var zone := workpiece.find_zone(Vector3(aim.x, 0.0, aim.y))
		if zone >= 0:
			point.y += workpiece.get_zone_point(zone).y
	return point


func _on_workpiece_placed(item: Workpiece) -> void:
	# Для тонкой работы берут маленький молоток и щипцы.
	var tool_scale := lerpf(1.0, item.recipe.work_scale, 0.85)
	_hammer.scale = Vector3.ONE * tool_scale
	_tongs.scale = Vector3.ONE * tool_scale
	_hammer.visible = true
	_hammer.rotation.z = 0.0
	_tongs.visible = true
	_update_tongs()
	for i in item.zones.size():
		var marker := MeshInstance3D.new()
		marker.mesh = ($MarkerTemplate as MeshInstance3D).mesh
		marker.material_override = ($MarkerTemplate as MeshInstance3D).material_override.duplicate()
		_slot.add_child(marker)
		_markers.append(marker)
	_update_markers()


func _on_workpiece_taken(_item: Workpiece) -> void:
	for marker in _markers:
		marker.queue_free()
	_markers.clear()
	if _swing:
		_swing.kill()
	_charge = -1.0
	_hammer.visible = false
	_tongs.visible = false


func _update_markers() -> void:
	var aimed := workpiece.find_zone(Vector3(aim.x, 0.0, aim.y))
	for i in _markers.size():
		var marker := _markers[i]
		marker.visible = not workpiece.is_zone_done(i) and not workpiece.is_scrap()
		marker.position = workpiece.get_zone_point(i) + Vector3.UP * 0.004 * workpiece.recipe.work_scale
		var color := TECHNIQUE_COLORS[workpiece.recipe.get_technique(i)].lerp(Color(0.0, 0.5, 0.1), workpiece.zones[i])
		marker.scale = Vector3.ONE * workpiece.recipe.work_scale * (1.35 if i == aimed else 1.0)
		color.a = 1.0 if i == aimed else 0.8
		(marker.material_override as StandardMaterial3D).albedo_color = color
