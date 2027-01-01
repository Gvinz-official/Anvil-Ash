class_name Bed
extends Station
## Лежанка: вечером на ней спят до утра, днём можно прилечь до вечера.

var _is_resting := false

## Где игрок встаёт, проснувшись.
@onready var _bedside: Marker3D = $Bedside


func get_prompt(player: Player) -> String:
	if get_blocker(player):
		return ""
	return "[E] Лечь спать до утра" if is_bedtime() else "[E] Прилечь до вечера"


func get_status() -> String:
	return get_blocker(get_tree().get_first_node_in_group("player"))


func is_bedtime() -> bool:
	return Clock.hour >= Clock.BEDTIME


## Почему сейчас не лечь; пустая строка — можно.
func get_blocker(player: Player) -> String:
	if Story.get_mood():
		return "Не время спать: %s ждёт заказ" % Story.get_chapter().visitor_name
	if player.carried:
		return "Сначала положите то, что в руках"
	return ""


func interact(player: Player) -> void:
	if _is_resting or get_blocker(player):
		return
	_is_resting = true
	GameState.shop_open = false
	await get_tree().get_first_node_in_group("forge_world").call(
		"sleep_till_morning" if is_bedtime() else "nap_till_evening", _bedside.global_transform
	)
	_is_resting = false
