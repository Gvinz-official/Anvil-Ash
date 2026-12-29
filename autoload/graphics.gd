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
	get_viewport().msaa_3d = [
		Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X
	][quality]
