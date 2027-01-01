class_name AtmosphereManager
extends Node
## Ведёт свет, туман и звук по часам (Clock), а на время события главы
## плавно переходит к её AtmospherePreset.

signal preset_applied(preset: AtmospherePreset)

const SKY := preload("res://assets/shaders/sky.gdshader")
## В режиме совместимости не компилируется, поэтому загружается только при нужде.
const VOLUMETRIC_SKY := "res://assets/shaders/sky_volumetric.gdshader"
const RAIN_START := 11.4

const MORNING := preload("res://data/atmosphere/morning.tres")
const DAY := preload("res://data/atmosphere/day.tres")
const DUSK := preload("res://data/atmosphere/dusk.tres")
const STORM := preload("res://data/atmosphere/alarm_evening.tres")
const NIGHT := preload("res://data/atmosphere/night.tres")
## Как часто двигать солнце, с.
const CLOCK_STEP := 0.2
## У горизонта солнце и луна гаснут и меняются местами.
const SUNSET_PITCH := 5.0

@export var transition_time: float = 2.0

## Важнее всего остального, пока задана; нужна сценам вроде вылазки.
var override_preset: AtmospherePreset:
	set(value):
		override_preset = value
		_update_preset()
var current_preset: AtmospherePreset
var _follows_clock := false
var _clock_left := 0.0
var _shown_hour := -1.0
var _probed_hour := 0
## Погода главы, по которой сейчас идут сутки.
var _sky: Array[AtmospherePreset] = []
var _tween: Tween
## Параметры шейдеров мира, которые показаны сейчас: имя -> значение.
var _look := {}
var _cloud_offset := Vector2(randf() * 40.0, randf() * 40.0)
var _flash := 0.0
var _flash_left := 6.0

@onready var _environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
@onready var _rain: GPUParticles3D = $Rain
@onready var _siege: Node3D = $Siege
@onready var _sun: DirectionalLight3D = $Sun
@onready var _ambience: AudioStreamPlayer = $Ambience
## Отражения в металле внутри кузницы; снимаются заново при смене света.
@onready var _probe: ReflectionProbe = $ForgeProbe
@onready var _flash_light: DirectionalLight3D = $Flash
@onready var _thunder: AudioStreamPlayer = $Thunder


func _ready() -> void:
	Clock.jumped.connect(_on_clock_jumped)
	Story.changed.connect(_update_preset)
	# В Compatibility (в том числе в веб-сборке) glow Godot 4.3 не учитывает порог
	# и засвечивает небо добела. RenderingDevice есть только в Forward+ и Mobile.
	if RenderingServer.get_rendering_device() == null:
		_environment.glow_enabled = false
	Graphics.changed.connect(_apply_quality)
	_apply_quality()
	_sky = Story.get_sky()
	_follow_clock(0.0)


func _process(delta: float) -> void:
	_cloud_offset += Vector2(1.0, 0.35) * _look["cloud_speed"] * delta
	_set_global("cloud_offset", _cloud_offset)
	_set_global("sun_direction", _sun.global_basis.z)
	var player: Node3D = get_tree().get_first_node_in_group("player")
	if player:
		_set_global("player_position", player.global_position)
		# Дождь идёт вокруг игрока.
		if _rain.emitting:
			_rain.position.x = player.global_position.x
			# Крыши останавливают капли сами, но карта высот для частиц есть не везде.
			_rain.position.z = (
				player.global_position.z if RenderingServer.get_rendering_device()
				else maxf(player.global_position.z, RAIN_START)
			)
	_update_lightning(delta)
	_clock_left -= delta
	if _follows_clock and _clock_left <= 0.0 and not (_tween and _tween.is_running()):
		_clock_left = CLOCK_STEP
		_track_clock()


## Зарница мягко разгорается и гаснет с лёгкой дрожью, гром приходит позже.
func _update_lightning(delta: float) -> void:
	_flash = maxf(_flash - delta * 1.4, 0.0)
	if current_preset.lightning:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash_left = randf_range(9.0, 22.0)
			_flash = 1.0
			_thunder.pitch_scale = randf_range(0.85, 1.1)
			get_tree().create_timer(randf_range(1.2, 3.0), false).timeout.connect(_thunder.play)
	var power := _flash * _flash * smoothstep(1.0, 0.86, _flash) * (0.85 + 0.15 * sin(_flash * 22.0))
	_set_global("lightning", power)
	_flash_light.visible = power > 0.01
	_flash_light.light_energy = power * 0.6


func _set_global(parameter: StringName, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(parameter, value)


func _get_look(preset: AtmospherePreset) -> Dictionary:
	return {
		"sky_top": _linear(preset.sky_color),
		"sky_horizon": _linear(preset.horizon_color),
		"sun_tint": _linear(preset.sun_color) * minf(preset.sun_energy, 1.0),
		"cloud_cover": preset.cloud_cover,
		"cloud_light": _linear(preset.cloud_light),
		"cloud_dark": _linear(preset.cloud_dark),
		"cloud_speed": preset.cloud_speed,
		"cloud_shadow": preset.cloud_shadow,
		"stars": preset.stars,
		"moon": preset.moon,
		"aurora": preset.aurora,
		"meteors": 1.0 if preset.falling_stars else 0.0,
		"fire_glow": 1.0 if preset.siege else 0.0,
		"wetness": 1.0 if preset.rain else 0.0,
		"wind_strength": preset.wind,
		"mist": preset.mist,
		"lamp_level": 1.0 - smoothstep(0.5, 1.1, preset.sun_energy),
	}


func _linear(color: Color) -> Vector3:
	var c := color.srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


func _blend_look(weight: float, from: Dictionary, to: Dictionary) -> void:
	for parameter: String in to:
		_look[parameter] = lerp(from[parameter], to[parameter], weight)
		# Скорость облаков шейдеру не нужна: он получает готовый сдвиг.
		if parameter != "cloud_speed":
			_set_global(parameter, _look[parameter])


## Проба с разовым обновлением снимает комнату заново, когда её сдвигают.
func _refresh_probe() -> void:
	_probe.position.y = 1.76 if _probe.position.y < 1.755 else 1.75


## Глаз привыкает к темноте: ночью картинка светлее.
func _get_exposure(preset: AtmospherePreset) -> float:
	if RenderingServer.get_rendering_device() == null:
		return 1.0
	var is_dark := 0.0 if preset == null else 1.0 - smoothstep(0.5, 1.1, preset.sun_energy)
	return lerpf(1.35, 2.1, is_dark)


func _apply_quality() -> void:
	# В режиме совместимости проб нет, а кинематографическая кривая слишком темнит комнату.
	var is_forward := RenderingServer.get_rendering_device() != null
	_probe.visible = is_forward and Graphics.quality > Graphics.Quality.LOW
	_environment.tonemap_mode = (
		Environment.TONE_MAPPER_ACES if is_forward else Environment.TONE_MAPPER_FILMIC
	)
	_environment.tonemap_exposure = _get_exposure(current_preset)
	Graphics.setup_environment(_environment)
	Graphics.setup_sun(_sun)
	_set_global("sky_srgb", 1.0 if RenderingServer.get_rendering_device() == null else 0.0)
	(_environment.sky.sky_material as ShaderMaterial).shader = (
		load(VOLUMETRIC_SKY) if is_forward and Graphics.quality >= Graphics.Quality.HIGH else SKY
	)
	_set_global("sky_detail", float(Graphics.quality if is_forward else mini(Graphics.quality, 1)))
	_set_global("relief_quality", float(maxi(Graphics.quality - 1, 0)) if is_forward else 0.0)


func apply_preset(preset: AtmospherePreset, duration: float = transition_time) -> void:
	if preset == null or (preset == current_preset and not _follows_clock):
		return
	_follows_clock = false
	_show(preset, duration)
	_enter(preset)


func _on_clock_jumped() -> void:
	if _follows_clock:
		_follow_clock(0.0)


func _follow_clock(duration: float) -> void:
	_follows_clock = true
	_shown_hour = Clock.hour
	var moment := _get_moment(Clock.hour)
	_show(moment[0], duration)
	_enter(moment[1])


func _track_clock() -> void:
	if is_equal_approx(_shown_hour, Clock.hour):
		return
	_follow_clock(0.0)
	if int(Clock.hour) != _probed_hour:
		_probed_hour = int(Clock.hour)
		_refresh_probe()


## Утро, день, вечер, ночь. Вечером каждого четвёртого дня гроза, у главы может быть своя погода.
func _get_timeline() -> Array[Array]:
	var sky: Array[AtmospherePreset] = [MORNING, DAY, STORM if GameState.day % 4 == 0 else DUSK, NIGHT]
	for i in _sky.size():
		if _sky[i]:
			sky[i] = _sky[i]
	return [
		[0.0, sky[3]], [4.8, sky[3]], [7.0, sky[0]], [10.5, sky[1]], [16.0, sky[1]],
		[18.5, sky[2]], [21.0, sky[3]],
	]


## Свет этого часа, смешанный из двух соседних пресетов, и тот из них, что ближе.
func _get_moment(hour: float) -> Array[AtmospherePreset]:
	var timeline := _get_timeline()
	for i in range(1, timeline.size()):
		if hour < timeline[i][0]:
			var weight := clampf(inverse_lerp(timeline[i - 1][0], timeline[i][0], hour), 0.0, 1.0)
			var from: AtmospherePreset = timeline[i - 1][1]
			var to: AtmospherePreset = timeline[i][1]
			return [_mix(from, to, weight), from if weight < 0.5 else to]
	return [timeline[-1][1], timeline[-1][1]]


func _mix(from: AtmospherePreset, to: AtmospherePreset, weight: float) -> AtmospherePreset:
	if from == to or weight <= 0.0:
		return from
	var result: AtmospherePreset = (from if weight < 0.5 else to).duplicate()
	for property in from.get_property_list():
		if (
			property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE
			and property.type in [TYPE_FLOAT, TYPE_COLOR, TYPE_VECTOR3]
		):
			result.set(property.name, lerp(from.get(property.name), to.get(property.name), weight))
	if from.moon != to.moon:
		# Солнце садится, и только потом встаёт луна.
		var source := from if weight < 0.5 else to
		var height := absf(weight - 0.5) * 2.0
		var angle := source.sun_rotation_degrees
		result.moon = source.moon
		result.sun_rotation_degrees = Vector3(lerpf(SUNSET_PITCH, angle.x, height), angle.y, angle.z)
		result.sun_dim = smoothstep(0.0, 0.6, height)
	return result


## Непрерывная часть: цвета, свет, туман.
func _show(preset: AtmospherePreset, duration: float) -> void:
	if _tween:
		_tween.kill()

	# Туман включаем сразу, а гасим через плотность, чтобы не было скачка.
	var fog_density := preset.fog_density if preset.fog_enabled else 0.0
	if preset.fog_enabled and not _environment.fog_enabled:
		_environment.fog_density = 0.0
		_environment.fog_enabled = true

	var targets: Array[Array] = [
		[_environment, "ambient_light_color", preset.ambient_color],
		[_environment, "ambient_light_energy", preset.ambient_energy],
		[_environment, "fog_light_color", preset.fog_color],
		[_environment, "fog_density", fog_density],
		[_sun, "light_color", preset.sun_color],
		[_sun, "light_energy", preset.sun_energy * preset.sun_dim],
		[_sun, "rotation_degrees", preset.sun_rotation_degrees],
		[_environment, "tonemap_exposure", _get_exposure(preset)],
		[_environment, "adjustment_contrast", preset.contrast],
		[_environment, "adjustment_saturation", preset.saturation],
	]
	var from := _look.duplicate()
	var to := _get_look(preset)
	if duration <= 0.0:
		_blend_look(1.0, to, to)
		for target in targets:
			target[0].set(target[1], target[2])
		_environment.fog_enabled = preset.fog_enabled
	else:
		_tween = create_tween().set_parallel()
		_tween.tween_method(_blend_look.bind(from, to), 0.0, 1.0, duration)
		for target in targets:
			_tween.tween_property(target[0], NodePath(target[1]), target[2], duration)
		_tween.chain().tween_callback(_environment.set.bind("fog_enabled", preset.fog_enabled))
		_tween.tween_callback(_refresh_probe)


## То, что не смешать: дождь, осада, звук, музыка, жизнь деревни.
func _enter(preset: AtmospherePreset) -> void:
	if preset == current_preset:
		return
	current_preset = preset
	_rain.emitting = preset.rain
	_siege.visible = preset.siege
	if _ambience.stream != preset.ambient_sound:
		_ambience.stream = preset.ambient_sound
		_ambience.play()
	Music.play(preset.music)
	preset_applied.emit(preset)


## Задаёт override_preset без плавного перехода: для смены под занавесом.
func set_override_now(preset: AtmospherePreset) -> void:
	var time := transition_time
	transition_time = 0.0
	# Начатый переход к этому же настроению тоже завершаем сразу.
	current_preset = null
	override_preset = preset
	transition_time = time


## Остановленные главой часы важнее идущих.
func _update_preset() -> void:
	var sky := Story.get_sky()
	var is_sky_new := sky != _sky
	_sky = sky
	var preset := override_preset if override_preset else Story.get_mood()
	if preset:
		apply_preset(preset)
	elif not _follows_clock or current_preset == null or is_sky_new:
		_follow_clock(transition_time)
