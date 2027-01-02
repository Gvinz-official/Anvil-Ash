class_name Tutorial
extends CanvasLayer
## Обучение ведёт первый заказ за руку: карточка с шагом и стрелка над нужным местом.
## Шаг каждый раз выводится из того, что происходит в кузнице, поэтому сбиться нельзя.

const CARD_WIDTH := 430.0
const ARROW_LIFT := 0.45

var _time := 0.0
var _arrow := MeshInstance3D.new()
var _card := PanelContainer.new()
var _text: Label

@onready var _player: Player = $"../Player"
@onready var _stations: Node3D = $"../Stations"


func _ready() -> void:
	layer = 1
	_card.theme = preload("res://assets/ui/theme.tres")
	_card.add_to_group("hud_hints")
	_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_card.position = Vector2(-CARD_WIDTH * 0.5, 56)
	_card.custom_minimum_size.x = CARD_WIDTH
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	var rows := VBoxContainer.new()
	rows.add_child(UIKit.label("Первый заказ", 22, UIKit.ACCENT))
	_text = UIKit.label("", 18)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_text)
	rows.add_child(UIKit.label("Обучение можно выключить в настройках", 14, UIKit.MUTED))
	margin.add_child(rows)
	_card.add_child(margin)
	add_child(_card)
	_build_arrow()
	_show(false)


func _build_arrow() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.09
	cone.bottom_radius = 0.0
	cone.height = 0.2
	cone.radial_segments = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = UIKit.ACCENT
	material.emission_enabled = true
	material.emission = UIKit.ACCENT
	material.emission_energy_multiplier = 0.8
	# Стрелку видно и за углом.
	material.no_depth_test = true
	cone.material = material
	_arrow.mesh = cone
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.top_level = true
	add_child(_arrow)


func _process(delta: float) -> void:
	_time += delta
	var is_playing := _player.visible and _player.process_mode != PROCESS_MODE_DISABLED and ($"../Player/HUD" as CanvasLayer).visible
	if GameState.tutorial_done or not is_playing:
		_show(false)
		return
	var step := get_step()
	_text.text = Controls.describe(step[0])
	_show(not get_tree().paused)
	var target := _stations.get_node(NodePath(step[1])) as Station
	# Над станцией, на которую уже смотрят, стрелка только мешает.
	_arrow.visible = _card.visible and _player.get_target_station() != target
	_arrow.global_position = target.global_position + Vector3.UP * (_get_height(target) + ARROW_LIFT + 0.06 * sin(_time * 3.0))
	_arrow.rotation.y = _time * 1.5


func _show(value: bool) -> void:
	_card.visible = value
	_arrow.visible = value and _arrow.visible


func _get_height(target: Station) -> float:
	var collision := target.get_node_or_null("Collision") as CollisionShape3D
	return collision.position.y + (collision.shape as BoxShape3D).size.y * 0.5 if collision and collision.shape is BoxShape3D else 1.2


## Что делать сейчас: [текст, имя станции].
func get_step() -> Array:
	if GameState.active_order == null:
		return ["Подойдите к прилавку, нажмите [E] и возьмитесь за любой заказ. Для начала лучше простой: подкова.", "ShopCounter"]
	var item := _get_item()
	if item == null:
		if GameState.get_missing_metal(GameState.active_order.recipe):
			return ["Для этой вещи не хватает металла. Докупите слитки прямо у стеллажа: [E].", "MaterialRack"]
		return ["Возьмите заготовку на стеллаже: [E].", "MaterialRack"]
	if item.is_scrap():
		return ["Эта заготовка испорчена, так бывает. Сдайте её в лом на стеллаже и возьмите новую.", "MaterialRack"]
	if not GameState.is_forge_lit() and (not item.is_forged() or item.needs_quench()):
		return ["За ночь горн остыл. Разожгите его: [E]. Если в руках заготовка, горн разожжётся тем же нажатием.", "ForgeStation"]
	if not item.is_forged():
		return _get_forging_step(item)
	var recipe := item.recipe
	if item.needs_quench():
		var barrel := "QuenchWater" if recipe.metal_type.quench_medium == MetalData.QuenchMedium.WATER else "QuenchOil"
		var window := item.get_quench_window()
		if item.temperature >= window.x:
			return ["Форма готова, теперь закалка. Опустите вещь в бочку ([E]) и дайте ей остыть до конца.", barrel]
		return ["Для закалки вещь нужно снова нагреть: %d–%d °C. Положите её в горн." % [window.x, window.y], "ForgeStation"]
	if recipe.needs_tempering and not item.is_tempered:
		return ["После закалки сталь хрупкая. Положите клинок в горн без мехов и заберите, когда шкала войдёт в светлое окно.", "ForgeStation"]
	if item.temperature > Workpiece.COLD_TEMP:
		return ["Вещь ещё горячая. Остудите её в бочке с водой.", "QuenchWater"]
	if recipe.needs_polish and not item.stage_scores.has("polishing"):
		return ["Украшение полируют на точильном круге: держите [ЛКМ] и ведите мышью вдоль.", "Grindstone"]
	if not recipe.assembly_parts.is_empty() and not item.is_assembled:
		return ["Осталось собрать вещь на верстаке: подведите деталь к контуру и нажмите [ЛКМ], когда он зелёный.", "WorkbenchStation"]
	if not item.is_tested:
		if item.get_polish_progress() <= 0.0 and item.get_polish_blocker().is_empty():
			return ["Вещь готова. Испытайте её на стенде во дворе: три удара [ЛКМ]. А до этого можно отполировать на точильном круге, качество вырастет.", "TestStand"]
		return ["Испытайте вещь на стенде во дворе: [E], затем три удара [ЛКМ].", "TestStand"]
	return ["Вещь выдержала. Отнесите её на прилавок и сдайте: [E].", "ShopCounter"]


func _get_forging_step(item: Workpiece) -> Array:
	var low := item.recipe.get_optimal_temp_min()
	var anvil: Station = _stations.get_node("AnvilStation")
	var forge: Station = _stations.get_node("ForgeStation")
	if forge.workpiece == item:
		if item.temperature < low:
			return ["Держите [Пробел]: меха раздувают угли. Ждите, пока шкала дойдёт до светлого окна, но не дальше.", "ForgeStation"]
		return ["Металл готов к ковке. Забирайте: [E], пока не перегрелся.", "ForgeStation"]
	if item.temperature < low:
		return ["Металл холодный, ковать нельзя. Положите заготовку в горн: [E].", "ForgeStation"]
	if anvil.workpiece == item:
		return ["Наведите молот на метку, держите [ЛКМ] и отпустите, когда сила войдёт в светлую зону. Почти готовые места бейте слабее.", "AnvilStation"]
	return ["Несите раскалённую заготовку на наковальню, пока не остыла.", "AnvilStation"]


func _get_item() -> Workpiece:
	if _player.carried:
		return _player.carried
	for item: Workpiece in get_tree().get_nodes_in_group("workpieces"):
		if not item.is_queued_for_deletion():
			return item
	return null
