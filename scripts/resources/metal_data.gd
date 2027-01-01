class_name MetalData
extends Resource
## Свойства металла. Все температуры — в °C.

enum QuenchMedium { WATER, OIL }

@export var id: StringName
@export var display_name: String
## Цена слитка; 0 — не продаётся.
@export var price: int = 0
## Для чего металл, коротко: строка в окне прилавка.
@export var note: String
## Мягкое железо не калят: готовую вещь просто остужают.
@export var is_hardenable := true
@export var base_color: Color = Color.GRAY
@export var texture: Texture2D
## Окно оптимальной ковки.
@export var optimal_temp_min: float = 900.0
@export var optimal_temp_max: float = 1200.0
## Выше этой температуры металл перегорает (искрит, теряет углерод).
@export var max_temp: float = 1300.0
@export var melting_temp: float = 1500.0
## Окно закалки: температура, при которой изделие опускают в бочку.
@export var quench_temp_min: float = 800.0
@export var quench_temp_max: float = 900.0
@export var quench_medium := QuenchMedium.WATER
## Окно отпуска.
@export var temper_temp_min: float = 200.0
@export var temper_temp_max: float = 400.0
@export var strength: float = 1.0
