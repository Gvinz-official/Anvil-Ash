extends Node3D
## Корень игры: загружает сохранение, показывает титульный экран и первую сцену.


func _ready() -> void:
	# В тестах сцена вложена в другую, там меню и сохранения не нужны.
	if get_tree().current_scene != self:
		return
	GameState.load_game()
	GameState.saving_enabled = true
	var menu: PauseMenu = $PauseMenu
	menu.open(true)
	menu.closed.connect(_on_started, CONNECT_ONE_SHOT)


func _on_started() -> void:
	if Story.get_chapter() and not Story.intro_seen:
		($StoryPanel as StoryPanel).show_morning()
