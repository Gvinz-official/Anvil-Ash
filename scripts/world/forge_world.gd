extends Node3D
## Корень игры: загружает сохранение и показывает титульный экран.


func _ready() -> void:
	# В тестах сцена вложена в другую, там меню и сохранения не нужны.
	if get_tree().current_scene != self:
		return
	GameState.load_game()
	GameState.saving_enabled = true
	($PauseMenu as PauseMenu).open(true)
