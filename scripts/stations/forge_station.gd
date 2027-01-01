class_name ForgeStation
extends Station
## Горн: греет заготовку. Меха (действие "bellows") поднимают жар углей.

const IDLE_TEMPERATURE := 800.0
const FULL_TEMPERATURE := 1600.0
const PUMP_SPEED := 260.0
const PUMP_BONUS := 0.35
const COOL_SPEED := 70.0

var fire_temperature: float = IDLE_TEMPERATURE
var _pumping := false
var _time := 0.0
## 0 — меха раскрыты, 1 — сжаты.
var _squeeze := 0.0

@onready var _light: OmniLight3D = $FireLight
## Общий материал всех углей.
@export var _coals: ShaderMaterial
@onready var _haze: ShaderMaterial = ($Haze as MeshInstance3D).mesh.surface_get_material(0)
@onready var _flames: GPUParticles3D = $Flames
@onready var _burn_sparks: GPUParticles3D = $BurnSparks
@onready var _bellows_top: Node3D = $Model/Bellows/Top
@onready var _bellows_leather: Node3D = $Model/Bellows/Leather
@onready var _fire_sound: AudioStreamPlayer3D = $FireSound
@onready var _bellows_sound: AudioStreamPlayer3D = $BellowsSound


func _ready() -> void:
	for mesh: MeshInstance3D in $Coals.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _coals
	Graphics.changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	$Haze.visible = Graphics.quality > Graphics.Quality.LOW


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var goal := FULL_TEMPERATURE if _pumping else IDLE_TEMPERATURE
	var pump_speed := PUMP_SPEED * (1.0 + PUMP_BONUS * GameState.get_upgrade(&"bellows"))
	fire_temperature = move_toward(
		fire_temperature, goal, (pump_speed if _pumping else COOL_SPEED) * delta
	)
	if workpiece:
		workpiece.set_forge_temperature(fire_temperature)
	_burn_sparks.emitting = workpiece != null and workpiece.is_burning()

	var heat := inverse_lerp(IDLE_TEMPERATURE, FULL_TEMPERATURE, fire_temperature)
	_time += delta
	var flicker := 1.0 + 0.05 * sin(_time * 9.0) + 0.04 * sin(_time * 23.0 + 1.3)
	_light.light_energy = lerpf(1.3, 3.0, heat) * flicker
	_fire_sound.volume_db = lerpf(-10.0, 0.0, heat)
	# Угли чуть темнее реального жара, чтобы на них читался цвет заготовки.
	_coals.set_shader_parameter("heat_color", HeatScale.get_color(lerpf(690.0, 1060.0, heat)))
	_coals.set_shader_parameter("energy", lerpf(0.6, 0.42, heat))
	_coals.set_shader_parameter("heat", heat)
	_haze.set_shader_parameter("strength", lerpf(0.35, 1.0, heat))
	_flames.amount_ratio = lerpf(0.35, 1.0, heat)
	_animate_bellows(delta)


func _animate_bellows(delta: float) -> void:
	var goal := 0.5 - 0.5 * cos(_time * TAU / 0.9) if _pumping else 0.0
	_squeeze = move_toward(_squeeze, goal, delta * 5.0)
	_bellows_top.rotation.z = lerpf(-0.42, -0.08, _squeeze)
	_bellows_leather.scale.y = lerpf(1.15, 0.5, _squeeze)
	_bellows_leather.position.y = 0.02 + 0.12 * _bellows_leather.scale.y


func set_pumping(value: bool) -> void:
	_pumping = value
	if value and not _bellows_sound.playing:
		_bellows_sound.play()


func while_targeted(_player: Player, _delta: float) -> void:
	set_pumping(Input.is_action_pressed("bellows"))


func on_target_lost() -> void:
	set_pumping(false)


func get_prompt(player: Player) -> String:
	return "%s   [Пробел] Качать меха" % super(player)


func get_status() -> String:
	var fire := "Жар горна: %d °C" % fire_temperature
	return "%s\n%s" % [fire, workpiece.get_status()] if workpiece else fire


func _on_workpiece_taken(item: Workpiece) -> void:
	item.set_forge_temperature(0.0)
	_burn_sparks.emitting = false
