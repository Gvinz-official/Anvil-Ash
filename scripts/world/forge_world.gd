extends Node3D
## Корень игры: загружает сохранение, показывает главное меню и первую сцену.

const WORKPIECE := preload("res://scenes/Workpiece.tscn")
const SORTIE := preload("res://scenes/sortie/Sortie.tscn")
const SORTIE_MOOD := preload("res://data/atmosphere/sortie.tres")
## Поле боя стоит далеко от кузницы и делит с ней небо и свет.
const SORTIE_ORIGIN := Vector3(1000, 0, 0)

const MENU_STAGE := preload("res://scenes/menu/MenuStage.tscn")
const MENU_MOOD := preload("res://data/atmosphere/dusk.tres")

## Обоз горел до полудня, потом Рута вернулась.
const SORTIE_RETURN := 13.0

const BOUT := preload("res://scenes/sortie/Bout.tscn")
## Круг для учебных боёв во дворе, перед воротами.
const BOUT_ORIGIN := Vector3(-1.5, 0, 12)

var _sortie: Sortie
var _bout: Bout
var _menu_stage: MenuStage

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
	Curtain.drop()
	($PauseMenu as PauseMenu).title_requested.connect(_return_to_menu)
	($MainMenu as MainMenu).continue_requested.connect(_leave_menu)
	($MainMenu as MainMenu).new_game_requested.connect(_start_new_game)
	if GameState.skip_menu:
		GameState.skip_menu = false
		_start_game()
	else:
		_open_menu()
	# Первые кадры собирают шейдеры: занавес прячет рывок.
	for i in 3:
		await get_tree().process_frame
	Curtain.reveal()


## Мир за меню живёт на закате, а в осаду и звездопад показывает их.
func _open_menu() -> void:
	_set_player_active(false)
	_menu_stage = MENU_STAGE.instantiate()
	add_child(_menu_stage)
	($AtmosphereManager as AtmosphereManager).set_override_now(Story.get_portrait() if Story.get_portrait() else MENU_MOOD)
	Music.play(MENU_MOOD.music)
	($MainMenu as MainMenu).open()


func _leave_menu() -> void:
	await Curtain.cover()
	_menu_stage.queue_free()
	_menu_stage = null
	var atmosphere: AtmosphereManager = $AtmosphereManager
	atmosphere.set_override_now(null)
	Music.play(atmosphere.current_preset.music)
	_set_player_active(true)
	($MainMenu as MainMenu).hide_modal()
	_start_game()
	Curtain.reveal()


## Мир собирается заново, чтобы от прошлой игры ничего не осталось.
func _start_new_game() -> void:
	await Curtain.cover()
	GameState.reset_progress()
	GameState.skip_menu = true
	get_tree().reload_current_scene()


func _return_to_menu() -> void:
	await Curtain.cover()
	GameState.save_game()
	GameState.active_order = null
	GameState.shop_open = false
	get_tree().paused = false
	get_tree().reload_current_scene()


func _start_game() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Clock.is_running = true
	restore_items()
	var story_panel: StoryPanel = $StoryPanel
	if Story.is_sortie_pending():
		story_panel.show_pages(Story.get_chapter().before_sortie)
	elif Story.get_chapter() and not Story.intro_seen:
		story_panel.show_morning()


## Возвращает начатые вещи туда, где их оставили: на станции или в руки.
func restore_items() -> void:
	var player: Player = $Player
	for saved: Dictionary in GameState.pending_items:
		var recipe := GameState.find_recipe(saved["recipe"])
		if recipe == null:
			continue
		var item: Workpiece = WORKPIECE.instantiate()
		item.setup(recipe)
		item.set_state(saved["state"])
		var station := $Stations.get_node_or_null(NodePath(saved["station"])) as Station if saved["station"] else null
		# За станцией с крупным планом игрок бы сразу «прилип», поэтому вещь отдают в руки.
		if station and not station is FocusStation and station.workpiece == null:
			station.place(item)
		elif player.carried == null:
			player.carry(item)
		else:
			GameState.return_workpiece(item)
			item.free()
	GameState.pending_items = []


## Сон на лежанке: ночь под занавесом и утренняя заставка.
func sleep_till_morning(bedside: Transform3D) -> void:
	var summary := "День %d окончен: заказов %d, продаж %d, заработано %d" % [
		GameState.day, GameState.day_orders, GameState.day_sales, GameState.day_income
	]
	await _rest(bedside, GameState.start_next_day)
	($StoryPanel as StoryPanel).show_morning(summary)
	Curtain.reveal()


func nap_till_evening(bedside: Transform3D) -> void:
	await _rest(bedside, Clock.set_hour.bind(Clock.BEDTIME))
	Curtain.reveal()


func _rest(bedside: Transform3D, pass_time: Callable) -> void:
	_set_player_active(false)
	await Curtain.cover()
	pass_time.call()
	var player: Player = $Player
	player.global_transform = bedside
	player.velocity = Vector3.ZERO
	_set_player_active(true)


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
	GameState.skip_night(SORTIE_RETURN)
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
	Clock.is_running = active
	$Player.process_mode = PROCESS_MODE_INHERIT if active else PROCESS_MODE_DISABLED
	if active:
		($Player/Camera as Camera3D).make_current()
