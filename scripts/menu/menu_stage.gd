class_name MenuStage
extends Node3D
## Живой фон главного меню: камера медленно облетает кузницу и деревню,
## а на наковальне лежит раскалённый клинок. Существует, только пока меню открыто.

const WORKPIECE := preload("res://scenes/Workpiece.tscn")
const BLADE := preload("res://data/recipes/short_sword.tres")
const BLADE_HEAT := 960.0
const SHOT_TIME := 14.0
const FADE_TIME := 0.9
## Откуда, куда едет камера; на что смотрит в начале и в конце; угол.
## Слева кадр закрыт меню, поэтому главное держится справа.
const SHOTS: Array[Array] = [
	[Vector3(1.5, 1.55, 1.7), Vector3(0.75, 1.4, 0.95), Vector3(-1.5, 1.15, -2.0), Vector3(-1.2, 1.1, -2.0), 52.0],
	[Vector3(-3.4, 1.7, 10.6), Vector3(-1.6, 2.1, 10.0), Vector3(-0.8, 2.9, 24.0), Vector3(-0.2, 3.1, 24.0), 60.0],
	[Vector3(1.1, 1.18, -0.1), Vector3(0.75, 1.08, -0.25), Vector3(-0.45, 0.85, -1.0), Vector3(-0.35, 0.85, -0.95), 40.0],
	[Vector3(3.8, 1.8, 13.4), Vector3(2.4, 1.9, 12.2), Vector3(-2.8, 1.9, 2.0), Vector3(-2.4, 1.8, 2.0), 55.0],
	[Vector3(-7.0, 6.2, 11.0), Vector3(-3.0, 5.4, 12.5), Vector3(-1.5, 2.2, 27.0), Vector3(-1.0, 2.8, 27.0), 60.0],
]

var _shot := 0
var _time := 0.0
var _blade: Workpiece

@onready var _camera: Camera3D = $Camera
@onready var _fade: ColorRect = $Fade/Shade


func _ready() -> void:
	add_to_group("menu_stage")
	_blade = WORKPIECE.instantiate()
	_blade.setup(BLADE)
	_blade.finish()
	_blade.remove_from_group("workpieces")
	$AnvilTop.add_child(_blade)
	_camera.make_current()
	_process(0.0)


func _process(delta: float) -> void:
	_blade.temperature = BLADE_HEAT
	_time += delta
	if _time >= SHOT_TIME:
		show_shot((_shot + 1) % SHOTS.size())
	var shot := SHOTS[_shot]
	var t := smoothstep(-0.15, 1.15, _time / SHOT_TIME)
	_camera.fov = shot[4]
	_camera.look_at_from_position(
		(shot[0] as Vector3).lerp(shot[1], t), (shot[2] as Vector3).lerp(shot[3], t)
	)
	# Смена плана через затемнение.
	var edge := minf(_time, SHOT_TIME - _time)
	_fade.color.a = 1.0 - smoothstep(0.0, FADE_TIME, edge)


func show_shot(index: int) -> void:
	_shot = index
	_time = 0.0
