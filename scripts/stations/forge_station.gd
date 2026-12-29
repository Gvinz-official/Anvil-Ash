class_name ForgeStation
extends Station
## Горн: греет заготовку. Меха (действие "bellows") поднимают жар углей.

const IDLE_TEMPERATURE := 800.0
const FULL_TEMPERATURE := 1600.0
const PUMP_SPEED := 260.0
const COOL_SPEED := 70.0

var fire_temperature: float = IDLE_TEMPERATURE
var _pumping := false

@onready var _light: OmniLight3D = $FireLight
@onready var _coals: StandardMaterial3D = ($Coals as MeshInstance3D).mesh.surface_get_material(0)
@onready var _flames: GPUParticles3D = $Flames
@onready var _burn_sparks: GPUParticles3D = $BurnSparks
@onready var _bellows_sound: AudioStreamPlayer3D = $BellowsSound


func _ready() -> void:
	_bellows_sound.stream = SynthAudio.whoosh(0.7)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var goal := FULL_TEMPERATURE if _pumping else IDLE_TEMPERATURE
	fire_temperature = move_toward(
		fire_temperature, goal, (PUMP_SPEED if _pumping else COOL_SPEED) * delta
	)
	if workpiece:
		workpiece.set_forge_temperature(fire_temperature)
	_burn_sparks.emitting = workpiece != null and workpiece.is_burning()

	var heat := inverse_lerp(IDLE_TEMPERATURE, FULL_TEMPERATURE, fire_temperature)
	_light.light_energy = lerpf(1.8, 4.5, heat) * randf_range(0.95, 1.05)
	# Угли темнее реального жара, чтобы на них читался цвет заготовки.
	_coals.emission = HeatScale.get_color(fire_temperature * 0.62)
	_coals.emission_energy_multiplier = lerpf(0.5, 1.0, heat)
	_flames.amount_ratio = lerpf(0.25, 1.0, heat)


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
