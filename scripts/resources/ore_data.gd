class_name OreData
extends Resource
## Руда: из неё в плавильне получают слитки.

@export var id: StringName
@export var display_name: String
@export var metal: MetalData
@export var price: int = 3
@export var note: String
@export var color: Color = Color.GRAY
## Окно плавки, °C: холоднее металл не течёт, горячее — выгорает.
@export var melt_min: float = 1100.0
@export var melt_max: float = 1250.0
## Как часто попадается в жиле.
@export var vein_weight: float = 1.0
