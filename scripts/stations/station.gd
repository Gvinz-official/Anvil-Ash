class_name Station
extends StaticBody3D
## Базовая станция: слот на одну заготовку и взаимодействие с игроком.
## Наследники добавляют свою мини-игру через _on_workpiece_placed / _on_workpiece_taken.

signal workpiece_placed(workpiece: Workpiece)
signal workpiece_taken(workpiece: Workpiece)

@export var station_name: String = "Станция"

var workpiece: Workpiece

@onready var _slot: Marker3D = $WorkpieceSlot


## Подсказка для HUD; пустая строка — взаимодействие недоступно.
func get_prompt(player: Player) -> String:
	if player.carried and workpiece == null:
		return "[E] Положить: %s" % station_name
	if player.carried == null and workpiece:
		return "[E] Взять: %s" % station_name
	return ""


func interact(player: Player) -> void:
	if player.carried and workpiece == null:
		place(player.release())
	elif player.carried == null and workpiece:
		player.carry(take())


## Состояние станции и заготовки для HUD.
func get_status() -> String:
	return workpiece.get_status() if workpiece else ""


## Шкала жара самой станции: температура, низ и верх окна; ноль — шкалы нет.
func get_gauge() -> Vector3:
	return Vector3.ZERO


## Каждый физический кадр, пока игрок смотрит на станцию.
func while_targeted(_player: Player, _delta: float) -> void:
	pass


func on_target_lost() -> void:
	pass


## Ввод игрока, пока камера закреплена за станцией (Player.enter_focus).
func focus_input(_event: InputEvent) -> void:
	pass


func place(item: Workpiece) -> void:
	workpiece = item
	_slot.add_child(item)
	item.transform = Transform3D.IDENTITY
	_on_workpiece_placed(item)
	workpiece_placed.emit(item)


func take() -> Workpiece:
	var item := workpiece
	workpiece = null
	_slot.remove_child(item)
	_on_workpiece_taken(item)
	workpiece_taken.emit(item)
	return item


func _on_workpiece_placed(_item: Workpiece) -> void:
	pass


func _on_workpiece_taken(_item: Workpiece) -> void:
	pass
