class_name MetalData
extends Resource
## Свойства металла. Все температуры — в °C.

@export var id: StringName
@export var display_name: String
@export var base_color: Color = Color.GRAY
@export var texture: Texture2D
## Окно оптимальной ковки.
@export var optimal_temp_min: float = 900.0
@export var optimal_temp_max: float = 1200.0
## Выше этой температуры металл перегорает (искрит, теряет углерод).
@export var max_temp: float = 1300.0
@export var melting_temp: float = 1500.0
@export var strength: float = 1.0
