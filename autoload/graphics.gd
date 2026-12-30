extends Node
## Качество картинки. Дорогие эффекты есть только в Forward+; уровень хранится в настройках.

signal changed

enum Quality { LOW, MEDIUM, HIGH }

var quality: int = Quality.HIGH:
	set(value):
		quality = clampi(value, Quality.LOW, Quality.HIGH)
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
	environment.ssil_enabled = quality == Quality.HIGH
	environment.volumetric_fog_enabled = quality == Quality.HIGH


func setup_sun(sun: DirectionalLight3D) -> void:
	sun.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality == Quality.HIGH
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	)


func grass_density() -> float:
	return [0.0, 0.45, 1.0][quality]


func _apply_viewport() -> void:
	# Во сколько пикселей ошибки дальние модели заменяются упрощёнными.
	get_viewport().mesh_lod_threshold = [4.0, 2.0, 1.0][quality]
	get_viewport().msaa_3d = [
		Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X
	][quality]
