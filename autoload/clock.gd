extends Node
## Время суток. Идёт само, пока игрок в кузнице, и замирает поздним вечером:
## день заканчивает игрок, ложась спать, часы никого не торопят.

## Прошло ещё десять минут.
signal ticked
## Время сменилось скачком: новое утро или загрузка.
signal jumped

const MORNING := 7.0
const NIGHT := 20.0
## До этого часа ещё темно.
const DAWN := 6.0
## С этого часа можно лечь до утра, раньше — только прилечь.
const BEDTIME := 18.0
const LAST_HOUR := 23.0
## Час игры длится минуту.
const HOURS_PER_SECOND := 1.0 / 60.0
const TICKS_PER_HOUR := 6.0

## Выключено в меню, на вылазке и в учебном бою.
var is_running := false
var hour: float = MORNING


func _process(delta: float) -> void:
	advance(delta if is_running else 0.0)


func advance(seconds: float) -> void:
	var before := hour
	var mood := Story.get_mood()
	# Событие главы держит своё время, пока не кончится.
	if mood and mood.hour > 0.0:
		hour = mood.hour
	else:
		hour = minf(hour + seconds * HOURS_PER_SECOND, LAST_HOUR)
		if before < NIGHT and hour >= NIGHT and GameState.shop_open:
			GameState.notified.emit("Стемнело, покупатели разошлись по домам")
		elif before < LAST_HOUR and hour >= LAST_HOUR:
			GameState.notified.emit("Уже поздно. Пора спать: лежанка в углу у окна")
	if _get_tick(before) != _get_tick(hour):
		ticked.emit()


func set_hour(value: float) -> void:
	hour = value
	jumped.emit()
	ticked.emit()


func is_night() -> bool:
	return hour >= NIGHT or hour < DAWN


func get_text() -> String:
	var tick := _get_tick(hour)
	return "%d:%02d" % [tick / 6, tick % 6 * 10]


func _get_tick(value: float) -> int:
	return int(value * TICKS_PER_HOUR + 0.001)
