class_name Workpiece
extends Node3D
## Заготовка, которую игрок носит между станциями.
## Хранит состояние изделия; менять его должны станции.

const ROOM_TEMPERATURE := 20.0

var recipe: CraftRecipe
var temperature: float = ROOM_TEMPERATURE
## Прогресс ковки, 0..1.
var forge_progress: float = 0.0
var is_quenched: bool = false
var is_tempered: bool = false
var is_assembled: bool = false
var is_cracked: bool = false
## Оценка каждого пройденного этапа, 0..100. Ключ — имя этапа.
var stage_scores: Dictionary = {}

@onready var _mesh: MeshInstance3D = $Mesh


## Вызывать до add_child().
func setup(new_recipe: CraftRecipe) -> void:
	recipe = new_recipe


func _ready() -> void:
	if recipe == null:
		return
	var material := _mesh.mesh.surface_get_material(0) as StandardMaterial3D
	material.albedo_color = recipe.metal_type.base_color
	# TODO: цвет каления от temperature, смена меша по recipe.mesh_stages.
