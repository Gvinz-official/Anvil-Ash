extends Node
## Качество картинки. Дорогие эффекты есть только в Forward+; уровень хранится в настройках.

signal changed

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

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
		get_viewport().scaling_3d_scale = render_scale

var vsync := true:
	set(value):
		vsync = value
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED
		)


func _ready() -> void:
	_apply_viewport()


func setup_environment(environment: Environment) -> void:
	environment.ssao_enabled = quality >= Quality.MEDIUM
	environment.ssil_enabled = quality >= Quality.HIGH
	environment.volumetric_fog_enabled = quality >= Quality.HIGH
	RenderingServer.environment_set_volumetric_fog_volume_size(
		128 if quality == Quality.ULTRA else 80, 128 if quality == Quality.ULTRA else 72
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
	sun.directional_shadow_max_distance = [30.0, 35.0, 55.0, 80.0][quality]
	# Тень тем мягче, чем дальше предмет, который её бросает.
	sun.light_angular_distance = 0.9 if quality >= Quality.HIGH else 0.0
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
