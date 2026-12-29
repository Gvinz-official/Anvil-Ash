class_name FocusStation
extends Station
## Станция, за которой камера закрепляется над рабочей зоной, пока на ней лежит
## заготовка, а мышь ведёт инструмент или деталь.

@export var aim_speed: float = 0.0008
@export var aim_limit: Vector2 = Vector2(0.42, 0.2)

## Точка под мышью относительно слота: x и z, м.
var aim := Vector2.ZERO
var _player: Player
var _feedback := ""

@onready var _focus_point: Marker3D = $FocusPoint


func interact(player: Player) -> void:
	super(player)
	if workpiece:
		_player = player
		_feedback = ""
		aim = Vector2.ZERO
		player.enter_focus(self, _get_view(), _get_view_fov())
	elif _player:
		_player.set_power(0.0)
		_player.exit_focus()
		_player = null


## Откуда смотреть на работу; наследники подстраивают вид под изделие.
func _get_view() -> Transform3D:
	return _focus_point.global_transform


func _get_view_fov() -> float:
	return Player.FOV


func get_status() -> String:
	return "%s\n%s" % [_feedback, workpiece.get_status()] if workpiece else ""


func focus_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		aim = (aim + event.relative * aim_speed).clamp(-aim_limit, aim_limit)
