class_name AtmosphereManager
extends Node
## Плавно переключает свет, туман и эмбиент по AtmospherePreset активного заказа.

signal preset_applied(preset: AtmospherePreset)

const RAIN_START := 11.4

@export var default_preset: AtmospherePreset
@export var transition_time: float = 2.0

## Важнее всего остального, пока задана; нужна сценам вроде вылазки.
var override_preset: AtmospherePreset:
	set(value):
		override_preset = value
		_update_preset()
var current_preset: AtmospherePreset
var _tween: Tween

@onready var _environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
@onready var _sky: ProceduralSkyMaterial = _environment.sky.sky_material
@onready var _rain: GPUParticles3D = $Rain
@onready var _siege: Node3D = $Siege
@onready var _falling_stars: GPUParticles3D = $FallingStars
@onready var _sun: DirectionalLight3D = $Sun
@onready var _ambience: AudioStreamPlayer = $Ambience


func _ready() -> void:
	GameState.active_order_changed.connect(_update_preset.unbind(1))
	Story.changed.connect(_update_preset)
	# В Compatibility (в том числе в веб-сборке) glow Godot 4.3 не учитывает порог
	# и засвечивает небо добела. RenderingDevice есть только в Forward+ и Mobile.
	if RenderingServer.get_rendering_device() == null:
		_environment.glow_enabled = false
	Graphics.changed.connect(_apply_quality)
	_apply_quality()
	apply_preset(default_preset, 0.0)


## Дождь идёт вокруг игрока, но не ближе стены кузницы.
func _process(_delta: float) -> void:
	var player: Node3D = get_tree().get_first_node_in_group("player")
	if player and _rain.emitting:
		_rain.position.x = player.global_position.x
		_rain.position.z = maxf(player.global_position.z, RAIN_START)


func _apply_quality() -> void:
	Graphics.setup_environment(_environment)
	Graphics.setup_sun(_sun)


func apply_preset(preset: AtmospherePreset, duration: float = transition_time) -> void:
	if preset == null or preset == current_preset:
		return
	current_preset = preset
	if _tween:
		_tween.kill()

	# Туман включаем сразу, а гасим через плотность, чтобы не было скачка.
	var fog_density := preset.fog_density if preset.fog_enabled else 0.0
	if preset.fog_enabled and not _environment.fog_enabled:
		_environment.fog_density = 0.0
		_environment.fog_enabled = true

	var targets: Array[Array] = [
		[_sky, "sky_top_color", preset.sky_color],
		[_sky, "sky_horizon_color", preset.horizon_color],
		[_sky, "ground_horizon_color", preset.horizon_color],
		[_sky, "ground_bottom_color", preset.sky_color],
		[_sky, "sky_cover_modulate", Color(preset.stars, preset.stars, preset.stars)],
		[_environment, "ambient_light_color", preset.ambient_color],
		[_environment, "ambient_light_energy", preset.ambient_energy],
		[_environment, "fog_light_color", preset.fog_color],
		[_environment, "fog_density", fog_density],
		[_sun, "light_color", preset.sun_color],
		[_sun, "light_energy", preset.sun_energy],
		[_sun, "rotation_degrees", preset.sun_rotation_degrees],
	]
	if duration <= 0.0:
		for target in targets:
			target[0].set(target[1], target[2])
		_environment.fog_enabled = preset.fog_enabled
	else:
		_tween = create_tween().set_parallel()
		for target in targets:
			_tween.tween_property(target[0], NodePath(target[1]), target[2], duration)
		_tween.chain().tween_callback(_environment.set.bind("fog_enabled", preset.fog_enabled))

	_rain.emitting = preset.rain
	_falling_stars.emitting = preset.falling_stars
	_siege.visible = preset.siege
	_ambience.stream = preset.ambient_sound
	if preset.ambient_sound:
		_ambience.play()
	Music.play(preset.music)
	preset_applied.emit(preset)


## Событие главы важнее активного заказа, а без них обычный день.
func _update_preset() -> void:
	var order := GameState.active_order
	var preset := override_preset if override_preset else Story.get_mood()
	if preset == null and order:
		preset = order.atmosphere
	apply_preset(preset if preset else default_preset)
