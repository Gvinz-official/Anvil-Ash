extends Node3D
## Корень игры: загружает сохранение, показывает титульный экран и первую сцену.


const SORTIE := preload("res://scenes/sortie/Sortie.tscn")
const SORTIE_MOOD := preload("res://data/atmosphere/sortie.tres")
## Поле боя стоит далеко от кузницы и делит с ней небо и свет.
const SORTIE_ORIGIN := Vector3(1000, 0, 0)

const BOUT := preload("res://scenes/sortie/Bout.tscn")
## Круг для учебных боёв во дворе, перед воротами.
const BOUT_ORIGIN := Vector3(-1.5, 0, 12)

var _sortie: Sortie
var _bout: Bout

@onready var _village: Village = $Village


func _ready() -> void:
	add_to_group("forge_world")
	($StoryPanel as StoryPanel).finished.connect(_on_scene_finished)
	var atmosphere: AtmosphereManager = $AtmosphereManager
	atmosphere.preset_applied.connect(_village.apply_preset)
	_village.apply_preset(atmosphere.current_preset)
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
	($AtmosphereManager as AtmosphereManager).override_preset = null
	($StoryPanel as StoryPanel).show_pages(Story.finish_sortie(fallen))


## Боевая проверка изделия, которое игрок держит в руках.
func start_bout(item: Workpiece) -> void:
	if _bout:
		return
	_set_player_active(false)
	Music.play(SORTIE_MOOD.music)
	_bout = BOUT.instantiate()
	_bout.setup(item.recipe, item.get_quality())
	_bout.position = BOUT_ORIGIN
	_bout.finished.connect(_on_bout_finished.bind(item))
	add_child(_bout)
	_village.start_bout()


func _on_bout_finished(passed: bool, item: Workpiece) -> void:
	_bout.remove_from_group("sortie")
	_bout.queue_free()
	_bout = null
	_set_player_active(true)
	_village.finish_bout()
	Music.play(($AtmosphereManager as AtmosphereManager).current_preset.music)
	if passed:
		GameState.certify(item.recipe, item.get_quality(), true)
	else:
		GameState.notified.emit("Боевая проверка не пройдена. Вещь цела, можно попробовать ещё раз")


func _set_forge_active(active: bool) -> void:
	for node: Node3D in [$Building, $Yard, $Stations, _village]:
		node.visible = active
	_set_player_active(active)


func _set_player_active(active: bool) -> void:
	$Player.visible = active
	($Player/HUD as CanvasLayer).visible = active
	$Player.process_mode = PROCESS_MODE_INHERIT if active else PROCESS_MODE_DISABLED
	if active:
		($Player/Camera as Camera3D).make_current()
