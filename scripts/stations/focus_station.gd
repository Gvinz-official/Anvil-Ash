class_name FocusStation
extends Station
## Станция, за которой камера закрепляется над рабочей зоной, пока на ней лежит
## заготовка, а мышь ведёт инструмент или деталь.

@export var aim_speed: float = 0.0008
@export var aim_limit: Vector2 = Vector2(0.42, 0.2)

## Узкий угол зрения приближает работу без искажений.
const VIEW_FOV := 38.0
## Ход мыши на ширину кадра, пикс.
const MOUSE_TRAVEL := 1500.0

## Точка под мышью относительно слота: x и z, м.
var aim := Vector2.ZERO
## Вокруг этой точки действует aim_limit.
var aim_center := Vector2.ZERO
var _player: Player
var _feedback := ""

@onready var _slot_origin: Vector3 = ($WorkpieceSlot as Marker3D).position


func interact(player: Player) -> void:
	super(player)
	if workpiece:
		_player = player
		_feedback = ""
		aim = Vector2.ZERO
		player.enter_focus(self, _get_view(), VIEW_FOV)
	elif _player:
		_player.set_power(0.0)
		_player.exit_focus()
		_player = null


## Откуда смотреть на работу; наследники подстраивают вид под изделие.
func _get_view() -> Transform3D:
	return _frame(Vector3.ZERO, Vector3(0.5, 0.0, 0.2), 52.0)


## Кадр, в котором объём size с центром в center (координаты слота) занимает долю
## fill ширины и высоты экрана. Заодно подстраивает скорость мыши.
func _frame(
	center: Vector3, size: Vector3, pitch_degrees: float,
	fill := Vector2(0.62, 0.6), min_width := 0.62
) -> Transform3D:
	var pitch := deg_to_rad(pitch_degrees)
	var screen := get_viewport().get_visible_rect().size
	var width := maxf(size.x / fill.x, min_width)
	var visible_height := size.z * sin(pitch) + size.y * cos(pitch)
	width = maxf(width, visible_height / fill.y * screen.x / screen.y)
	var distance := width * screen.y / screen.x * 0.5 / tan(deg_to_rad(VIEW_FOV) * 0.5)
	aim_speed = width / MOUSE_TRAVEL

	var view := Basis(Vector3.RIGHT, -pitch)
	# Чуть ниже изделия: внизу кадра место занято подсказками.
	var target := _slot_origin + center - view.y * width * 0.03
	return global_transform * Transform3D(view, target + view.z * distance)


func get_status() -> String:
	return "%s\n%s" % [_feedback, workpiece.get_status()] if workpiece else ""


func focus_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		aim = (aim + event.relative * aim_speed).clamp(
			aim_center - aim_limit, aim_center + aim_limit
		)
