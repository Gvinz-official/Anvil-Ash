extends Node
## Качество картинки. Дорогие эффекты есть только в Forward+; уровень хранится в настройках.

signal changed

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

## Столько миллисекунд есть у видеокарты на кадр при 60 кадрах в секунду, с запасом на вывод.
const FRAME_BUDGET := 15.0
## Меньше стольких кадров в секунду — уже рывки.
const LOW_FPS := 55.0
## Ниже этой доли картинка заметно мылит.
const MIN_EASED := 0.8
const EASE_STEP := 0.05
const SAMPLE_TIME := 0.5
## Столько медленных замеров подряд — не случайная заминка.
const SLOW_SAMPLES := 3
## Столько спокойных замеров подряд нужно, чтобы вернуть шаг чёткости.
const CALM_SAMPLES := 6
const MAX_PATIENCE := 96

var quality: int = Quality.HIGH:
	set(value):
		quality = clampi(value, Quality.LOW, Quality.ULTRA)
		_apply_viewport()
		changed.emit()

var fullscreen := false:
	set(value):
		fullscreen = value
		if DisplayServer.get_name() != "headless":
			get_window().mode = Window.MODE_FULLSCREEN if value else Window.MODE_WINDOWED

## Доля разрешения, в которой рисуется мир; интерфейс остаётся чётким.
var render_scale := 1.0:
	set(value):
		render_scale = clampf(value, 0.5, 1.0)
		_eased = 1.0
		_apply_scale()

## Если видеокарта не успевает, чёткость сама снижается, а потом возвращается.
var auto_scale := true:
	set(value):
		auto_scale = value
		_eased = 1.0
		_apply_scale()

var show_fps := false:
	set(value):
		show_fps = value
		_counter.visible = value

var vsync := true:
	set(value):
		vsync = value
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED
		)


var _eased := 1.0
var _gpu_time := 0.0
var _frames := 0
var _left := SAMPLE_TIME
var _calm := 0
var _slow := 0
var _patience := CALM_SAMPLES
var _has_raised := false
var _has_warned := false
var _counter := Label.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	quality = get_suggested_quality()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	layer.add_child(_counter)
	_counter.visible = false
	_counter.add_theme_font_size_override("font_size", 16)
	_counter.add_theme_constant_override("outline_size", 6)
	_counter.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_counter.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_counter.position += Vector2(10, -8)
	_counter.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _process(delta: float) -> void:
	_gpu_time += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	_frames += 1
	_left -= delta
	if _left > 0.0:
		return
	var average := _gpu_time / _frames
	if show_fps:
		_counter.text = "%d к/с   видеокарта %.1f мс   чёткость %d%%   %s" % [
			Engine.get_frames_per_second(), average, roundi(get_sharpness() * 100.0),
			RenderingServer.get_video_adapter_name()
		]
	# Программный рендер и запись видео в реальном времени не идут.
	if auto_scale and not is_software() and not OS.has_feature("movie"):
		adapt(average, _frames / (SAMPLE_TIME - _left))
	_left = SAMPLE_TIME
	_gpu_time = 0.0
	_frames = 0


## Один шаг автоподстройки: gpu_time — миллисекунды видеокарты на кадр, fps — кадров в секунду.
## Одного времени мало: без нагрузки видеокарта сбрасывает частоту и рисует дольше, но всё успевает.
func adapt(gpu_time: float, fps: float) -> void:
	if fps < LOW_FPS and gpu_time > FRAME_BUDGET:
		_calm = 0
		_slow += 1
		if _slow < SLOW_SAMPLES:
			return
		_slow = 0
		if _eased > MIN_EASED + 0.01:
			# Прибавка не прижилась: следующую пробуем позже.
			if _has_raised:
				_patience = mini(_patience * 2, MAX_PATIENCE)
			_has_raised = false
			_eased = maxf(_eased - EASE_STEP, MIN_EASED)
			_apply_scale()
		elif not _has_warned and quality > Quality.LOW:
			_has_warned = true
			GameState.notified.emit("Видеокарта не успевает. Убавьте качество графики в настройках")
		return
	_slow = 0
	_calm = _calm + 1 if fps >= LOW_FPS else 0
	if _calm >= _patience and _eased < 1.0:
		_calm = 0
		_has_raised = true
		_eased = minf(_eased + EASE_STEP, 1.0)
		_apply_scale()


func is_software() -> bool:
	return RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU


## Отдельная видеокарта тянет «Высокое», встроенная — «Низкое». Дальше решает игрок.
func get_suggested_quality() -> int:
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return Quality.LOW
	return Quality.HIGH


## Название для настроек; если игра попала не на ту видеокарту, подсказывает, что делать.
func get_card_name() -> String:
	var card := RenderingServer.get_video_adapter_name()
	if card.is_empty():
		return "не определена"
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return card + " (встроенная). Отдельную выберите в настройках графики системы"
		RenderingDevice.DEVICE_TYPE_CPU:
			return "не используется: рисует процессор. Обновите драйвер видеокарты"
	return card


func setup_environment(environment: Environment) -> void:
	environment.ssao_enabled = quality >= Quality.MEDIUM
	environment.ssil_enabled = quality >= Quality.ULTRA
	environment.volumetric_fog_enabled = quality >= Quality.HIGH
	RenderingServer.environment_set_volumetric_fog_volume_size(
		128 if quality == Quality.ULTRA else 64, 128 if quality == Quality.ULTRA else 64
	)
	# Мир освещает само небо: рассеянный свет и отражения берутся из его снимка.
	var has_sky_light := RenderingServer.get_rendering_device() != null and quality >= Quality.MEDIUM
	environment.ambient_light_source = (
		Environment.AMBIENT_SOURCE_SKY if has_sky_light else Environment.AMBIENT_SOURCE_COLOR
	)
	environment.ambient_light_sky_contribution = 0.6
	environment.reflected_light_source = (
		Environment.REFLECTION_SOURCE_SKY if has_sky_light else Environment.REFLECTION_SOURCE_DISABLED
	)


func setup_sun(sun: DirectionalLight3D) -> void:
	sun.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality >= Quality.HIGH
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	)
	sun.directional_shadow_max_distance = [25.0, 32.0, 45.0, 80.0][quality]
	# Тень тем мягче, чем дальше предмет, который её бросает.
	sun.light_angular_distance = 0.9 if quality >= Quality.ULTRA else 0.0
	sun.shadow_blur = 1.0 if quality >= Quality.ULTRA else 1.6
	sun.light_volumetric_fog_energy = 0.8
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096, 8192][quality], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA,
	][quality])
	RenderingServer.positional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
	][quality])


func grass_density() -> float:
	return [0.0, 0.45, 1.0, 1.0][quality]


## Если игрок сам убавил чёткость, автоподстройка не уводит её ещё ниже предела.
func get_sharpness() -> float:
	return maxf(render_scale * _eased, minf(render_scale, MIN_EASED))


func _apply_scale() -> void:
	var viewport := get_viewport()
	# FSR восстанавливает резкость после увеличения; в Compatibility его нет.
	var is_scaled := get_sharpness() < 0.99
	viewport.scaling_3d_mode = (
		Viewport.SCALING_3D_MODE_FSR if is_scaled and RenderingServer.get_rendering_device()
		else Viewport.SCALING_3D_MODE_BILINEAR
	)
	viewport.fsr_sharpness = 0.2
	viewport.scaling_3d_scale = get_sharpness()


func _apply_viewport() -> void:
	# Во сколько пикселей ошибки дальние модели заменяются упрощёнными.
	get_viewport().mesh_lod_threshold = [4.0, 2.0, 1.0, 0.5][quality]
	# Убирает мерцание бликов, с которым MSAA не справляется.
	get_viewport().screen_space_aa = (
		Viewport.SCREEN_SPACE_AA_FXAA if quality >= Quality.MEDIUM else Viewport.SCREEN_SPACE_AA_DISABLED
	)
	get_viewport().msaa_3d = [
		Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X
	][quality]
	# Тени от огня и фонарей: вблизи разницы нет, а памяти уходит вчетверо меньше.
	get_viewport().positional_shadow_atlas_size = [1024, 2048, 2048, 4096][quality]
