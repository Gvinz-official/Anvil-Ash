class_name AnvilStation
extends Station
## Наковальня: мышь ведёт молот, удержание "strike" набирает силу, отпускание бьёт.

signal struck(result: Workpiece.StrikeResult, power: float)

const CHARGE_TIME := 0.7
const MIN_POWER := 0.15
const AIM_SPEED := 0.0008
const AIM_LIMIT := Vector2(0.42, 0.2)
const HOVER_HEIGHT := 0.14
const RAISE_HEIGHT := 0.3
const HITSTOP_TIME := 0.04

var aim := Vector2.ZERO
var _player: Player
var _charge := -1.0
var _swing: Tween
var _feedback := ""
var _markers: Array[MeshInstance3D] = []

@onready var _focus_point: Marker3D = $FocusPoint
@onready var _hammer: Node3D = $Hammer
@onready var _sparks: GPUParticles3D = $Sparks
@onready var _scale: GPUParticles3D = $Scale
@onready var _sound: AudioStreamPlayer3D = $HitSound
@onready var _ring := SynthAudio.clang(620.0, 5.0, 0.9)
@onready var _thud := SynthAudio.clang(170.0, 22.0, 0.3)


func _process(delta: float) -> void:
	if _player == null:
		return
	if _charge >= 0.0:
		_charge = minf(_charge + delta / CHARGE_TIME, 1.0)
	_player.set_power(maxf(_charge, 0.0))
	if not _is_swinging():
		var raise := HOVER_HEIGHT + RAISE_HEIGHT * maxf(_charge, 0.0)
		_hammer.position = _aim_position() + Vector3.UP * raise
	_update_markers()


func interact(player: Player) -> void:
	super(player)
	if workpiece:
		_player = player
		_feedback = ""
		aim = Vector2.ZERO
		_hammer.visible = true
		player.enter_focus(self, _focus_point.global_transform)
	elif _player:
		_player.set_power(0.0)
		_player.exit_focus()
		_player = null


func get_prompt(player: Player) -> String:
	if _player:
		return "[ЛКМ] Держать — замах, отпустить — удар   [E] Забрать"
	return super(player)


func get_status() -> String:
	if workpiece == null:
		return ""
	return "%s\n%s" % [_feedback, workpiece.get_status()]


func focus_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		aim = (aim + event.relative * AIM_SPEED).clamp(-AIM_LIMIT, AIM_LIMIT)
	elif event.is_action_pressed("strike") and not _is_swinging():
		_charge = 0.0
	elif event.is_action_released("strike") and _charge >= 0.0:
		swing(maxf(_charge, MIN_POWER))
		_charge = -1.0


func swing(power: float) -> void:
	_swing = create_tween()
	_swing.tween_property(_hammer, "position", _aim_position(), 0.07).set_ease(Tween.EASE_IN).set_trans(
		Tween.TRANS_QUAD
	)
	_swing.tween_callback(_impact.bind(power))
	_swing.tween_property(_hammer, "position", _aim_position() + Vector3.UP * HOVER_HEIGHT, 0.14)


func _impact(power: float) -> void:
	var point := to_global(_aim_position())
	var result := workpiece.strike(workpiece.to_local(point), power)
	_feedback = _describe(result)
	_play_effects(result, power, point)
	struck.emit(result, power)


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
	if result.overworked:
		return "Перебор: бейте слабее по готовым местам"
	if result.accuracy > 0.75:
		return "Отлично!"
	return "Хорошо" if result.accuracy > 0.4 else "Неточно"


func _play_effects(result: Workpiece.StrikeResult, power: float, point: Vector3) -> void:
	var glow := HeatScale.get_glow(workpiece.temperature) if result.zone >= 0 else 0.0
	# Промах звенит по самой наковальне; холодная заготовка отвечает глухо.
	var rings := result.zone < 0 or (glow > 0.3 and not result.cracked)
	_sound.stream = _ring if rings else _thud
	_sound.pitch_scale = randf_range(0.94, 1.06)
	_sound.volume_db = lerpf(-12.0, 0.0, power)
	_sound.play()
	if glow > 0.0:
		_burst(_sparks, point, power * glow)
		_burst(_scale, point, power)
	_player.shake(0.004 + 0.014 * power)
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


func _update_markers() -> void:
	var aimed := workpiece.find_zone(Vector3(aim.x, 0.0, aim.y))
	for i in _markers.size():
		var marker := _markers[i]
		marker.visible = not workpiece.is_zone_done(i) and not workpiece.is_scrap()
		marker.position = workpiece.get_zone_point(i) + Vector3.UP * 0.004
		var color := Color(0.0, 0.2, 0.9).lerp(Color(0.0, 0.5, 0.1), workpiece.zones[i])
		marker.scale = Vector3.ONE * (1.35 if i == aimed else 1.0)
		color.a = 1.0 if i == aimed else 0.8
		(marker.material_override as StandardMaterial3D).albedo_color = color
