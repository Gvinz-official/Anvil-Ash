extends Node3D
## Корень игры: загружает сохранение, показывает титульный экран и первую сцену.


const SORTIE := preload("res://scenes/sortie/Sortie.tscn")
const SORTIE_MOOD := preload("res://data/atmosphere/sortie.tres")
## Поле боя стоит далеко от кузницы и делит с ней небо и свет.
const SORTIE_ORIGIN := Vector3(1000, 0, 0)

var _sortie: Sortie


func _ready() -> void:
	($StoryPanel as StoryPanel).finished.connect(_on_scene_finished)
	# В тестах сцена вложена в другую, там меню и сохранения не нужны.
	if get_tree().current_scene != self:
		return
	GameState.load_game()
	GameState.saving_enabled = true
	var menu: PauseMenu = $PauseMenu
	menu.open(true)
	menu.closed.connect(_on_started, CONNECT_ONE_SHOT)


func _on_started() -> void:
	var story_panel: StoryPanel = $StoryPanel
	if Story.is_sortie_pending():
		story_panel.show_pages(Story.get_chapter().before_sortie)
	elif Story.get_chapter() and not Story.intro_seen:
		story_panel.show_morning()


## Реплики перед вылазкой закончились — пора в бой.
func _on_scene_finished() -> void:
	if Story.is_sortie_pending() and _sortie == null:
		_start_sortie()


func _start_sortie() -> void:
	_set_forge_active(false)
	($AtmosphereManager as AtmosphereManager).override_preset = SORTIE_MOOD
	_sortie = SORTIE.instantiate()
	_sortie.setup(Story.sortie_sword, Story.get_shield_quality())
	_sortie.position = SORTIE_ORIGIN
	_sortie.finished.connect(_on_sortie_finished)
	add_child(_sortie)


func _on_sortie_finished(fallen: int) -> void:
	_sortie.queue_free()
	_sortie = null
	_set_forge_active(true)
	($Player/Camera as Camera3D).make_current()
	($AtmosphereManager as AtmosphereManager).override_preset = null
	($StoryPanel as StoryPanel).show_pages(Story.finish_sortie(fallen))


func _set_forge_active(active: bool) -> void:
	for node: Node3D in [$Building, $Yard, $Stations]:
		node.visible = active
	($Player/HUD as CanvasLayer).visible = active
	$Player.process_mode = PROCESS_MODE_INHERIT if active else PROCESS_MODE_DISABLED
