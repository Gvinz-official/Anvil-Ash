class_name AmbientParticles
extends Node3D
## Живой воздух: пылинки в кузнице, летящие листья днём, светлячки ночью. Считает их видеокарта.

const LEAF_HEIGHT := 4.5

@onready var _leaves: GPUParticles3D = $Leaves
@onready var _fireflies: GPUParticles3D = $Fireflies


func _ready() -> void:
	var atmosphere: AtmosphereManager = get_parent()
	atmosphere.preset_applied.connect(_apply)
	if atmosphere.current_preset:
		_apply(atmosphere.current_preset)


func _process(_delta: float) -> void:
	var player: Node3D = get_tree().get_first_node_in_group("player")
	if player:
		# Над кузницей листьев нет: облако держится со стороны двора.
		_leaves.position = Vector3(
			player.global_position.x, LEAF_HEIGHT, maxf(player.global_position.z, 12.0)
		)


func _apply(preset: AtmospherePreset) -> void:
	var is_night := preset.moon > 0.5
	_leaves.emitting = not is_night and not preset.siege
	_leaves.amount_ratio = clampf(preset.wind * 0.5, 0.2, 1.0)
	_fireflies.emitting = is_night
