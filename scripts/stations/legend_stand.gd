class_name LegendStand
extends Station
## Крюки на стене для легендарного клинка. Принимает только его и навсегда.

const PANEL_DELAY := 3.0

@onready var _stars: GPUParticles3D = $Stars
@onready var _light: OmniLight3D = $Light
@onready var _chord: AudioStreamPlayer = $Chord


func _ready() -> void:
	_light.visible = false
	GameState.legend_changed.connect(_restore)
	_restore()


func get_prompt(player: Player) -> String:
	return "[E] Возложить клинок" if _is_worthy(player.carried) else ""


func get_status() -> String:
	if workpiece:
		return "%s, качество %d%%. Второго такого нет" % [
			workpiece.recipe.item_name, GameState.legend_quality
		]
	return "Пустые крюки. Сюда просится что-то особенное"


func interact(player: Player) -> void:
	if workpiece or not _is_worthy(player.carried):
		return
	var item := player.release()
	place(item)
	_display(item)
	_stars.restart()
	_chord.play()
	GameState.complete_legend(item.get_quality())
	await get_tree().create_timer(PANEL_DELAY, false).timeout
	get_tree().call_group("legend_panel", "open")


func _is_worthy(item: Workpiece) -> bool:
	return item != null and item.is_legendary() and item.is_tested and not item.is_scrap()


## После загрузки сохранения возвращает клинок на стену.
func _restore() -> void:
	if workpiece or GameState.legend_quality <= 0.0:
		return
	var item := (load("res://scenes/Workpiece.tscn") as PackedScene).instantiate() as Workpiece
	item.setup(GameState.LEGEND_ORDER.recipe)
	item.finish()
	place(item)
	_display(item)


func _display(item: Workpiece) -> void:
	# Экспонат больше не заготовка: подсказки и стеллаж его не считают.
	item.remove_from_group("workpieces")
	_light.visible = true
