class_name ForgeShape
extends Resource
## Как заготовка меняет форму при ковке: размеры до и после, изгиб, профиль.
## Размеры в метрах: x — длина, y — толщина, z — ширина.

## Название варианта в эскизе.
@export var display_name: String

@export var start_size: Vector3 = Vector3(0.3, 0.03, 0.05)
@export var end_size: Vector3 = Vector3(0.4, 0.015, 0.05)
## Полный угол изгиба вдоль длины.
@export var bend_degrees: float = 0.0
## С какой доли длины начинается изгиб; до неё металл прямой (хвостовик серпа).
@export_range(0.0, 0.9) var bend_start: float = 0.0
## true — концы гнутся вниз (купол), false — в плоскости наковальни (подкова).
@export var bend_down: bool = false
## Изгиб поперёк ширины (для листа).
@export var cross_bend_degrees: float = 0.0
## Множители ширины через равные промежутки длины; пусто — ширина постоянна.
@export var width_profile: PackedFloat32Array = []
## Насколько утоньшаются края, 0..1 (спуски клинка).
@export_range(0.0, 1.0) var edge_bevel: float = 0.0
## Глубина жёлоба посередине в долях толщины (дол клинка) и участок длины, где он идёт.
@export_range(0.0, 0.9) var fuller: float = 0.0
@export var fuller_range: Vector2 = Vector2(0.32, 0.78)
## Множители толщины через равные промежутки длины: клин топора.
@export var thickness_profile: PackedFloat32Array = []
## Низ остаётся плоским, а толщина растёт только вверх: зубцы венца.
@export var flat_base := false
## Доля длины под хвостовик или проушину: там посадочные места деталей, и кривизны нет.
@export_range(0.0, 0.9) var tang: float = 0.0
## Кольчужное плетение вместо сплошного листа.
@export var is_mail := false
## Отверстия под гвозди на готовой подкове.
@export var nail_holes: int = 0


func get_width_factor(u: float) -> float:
	return _sample(width_profile, u)


func get_thickness_factor(u: float) -> float:
	return _sample(thickness_profile, u)


func _sample(profile: PackedFloat32Array, u: float) -> float:
	if profile.is_empty():
		return 1.0
	var x := clampf(u, 0.0, 1.0) * (profile.size() - 1)
	var i := mini(int(x), profile.size() - 1)
	return lerpf(profile[i], profile[mini(i + 1, profile.size() - 1)], x - i)


## Лист, который куётся в купол: шлем, щит.
func is_sheet() -> bool:
	return bend_down


## Место, которое изделие занимает за всю ковку: длина и глубина на наковальне, м.
func get_footprint() -> Vector2:
	var length := start_size.x
	if bend_degrees == 0.0 or bend_down:
		length = maxf(start_size.x, end_size.x)
	var depth := maxf(start_size.z, end_size.z)
	if bend_degrees != 0.0 and not bend_down:
		# Прут сворачивается в дугу и уходит вглубь наковальни.
		depth = end_size.x * 0.4
	return Vector2(length, depth)
