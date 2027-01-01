class_name VillageMap
extends RefCounted
## Места и тропы деревни. Дома и прилавок стоят там же, где в tools/models_village.py
## и tools/layouts/Yard.tscn.

## Дом: место и поворот; дверь смотрит на +Z дома.
const HOUSES: Array[Vector3] = [
	Vector3(-7.0, 170.0, 27.0), Vector3(5.0, 185.0, 30.0), Vector3(14.0, 205.0, 27.0),
	Vector3(-16.5, 165.0, 26.5), Vector3(21.0, 212.0, 26.5),
]
const DOOR := Vector3(0.0, 0.0, 1.735)

## x, z и поворот в градусах, куда смотрит стоящий здесь.
const PLACES := {
	"counter": Vector3(3.35, 2.3, 90), "pickup": Vector3(3.35, 0.95, 90),
	"to_work": Vector3(2.3, 6.9, 90), "work": Vector3(3.4, 6.72, 0),
	"inside": Vector3(1.1, 2.9, 90), "door": Vector3(0.3, 4.7, 180),
	"yard1": Vector3(-0.1, 7.8, 180), "yard2": Vector3(-0.9, 11.6, 180), "gate": Vector3(0.0, 16.9, 180),
	"out": Vector3(-0.5, 20.2, 180), "cross": Vector3(-0.4, 23.5, 180),
	"sign": Vector3(1.3, 6.3, 190), "well": Vector3(5.35, 9.3, 90), "post": Vector3(1.8, 18.5, 0),
	"w1": Vector3(-6.6, 23.3, 180), "w2": Vector3(-11.5, 23.4, 180), "w3": Vector3(-16.0, 23.4, 180),
	"w4": Vector3(-19.4, 23.5, -90),
	"e1": Vector3(4.8, 23.7, 180), "e2": Vector3(8.4, 23.9, 180), "e3": Vector3(13.0, 23.4, 180),
	"e4": Vector3(19.4, 23.2, 180), "e5": Vector3(22.9, 23.4, 90),
	"chat_a": Vector3(-8.7, 21.9, 90), "chat_b": Vector3(-7.5, 21.7, -90),
	"chat_c": Vector3(10.5, 22.0, 90), "chat_d": Vector3(11.7, 22.1, -90),
	"to_bench_a": Vector3(-10.7, 25.2, 180), "bench_a": Vector3(-10.7, 26.06, 180),
	"to_bench_b": Vector3(9.7, 25.4, 180), "bench_b": Vector3(9.7, 26.26, 180),
	"stall_a": Vector3(-1.7, 25.4, 0), "stall_b": Vector3(-0.7, 25.35, 0),
	"stall_side": Vector3(1.35, 25.3, 0), "stall_corner": Vector3(1.25, 27.4, -90),
	"stall_back": Vector3(-1.2, 27.35, 180),
	"to_camp": Vector3(-16.2, 21.3, 0), "camp": Vector3(-16.2, 20.5, 0),
	"to_garden": Vector3(8.1, 22.4, 180), "garden": Vector3(7.4, 21.15, 180),
	"play_a": Vector3(-12.5, 22.2, 90), "play_b": Vector3(-3.6, 24.0, 90),
	"play_c": Vector3(2.2, 22.3, 0), "play_d": Vector3(10.2, 24.5, -90),
	"sky_0": Vector3(0.9, 22.2, 0), "sky_1": Vector3(-1.6, 22.0, 0), "sky_2": Vector3(2.3, 21.8, 0),
	"sky_3": Vector3(-4.0, 22.3, 0), "sky_4": Vector3(3.7, 22.4, 0), "sky_5": Vector3(-6.4, 22.1, 0),
	"sky_6": Vector3(8.3, 22.7, 0), "sky_7": Vector3(-7.7, 22.3, 0), "sky_8": Vector3(0.2, 21.3, 0),
	"sky_9": Vector3(5.2, 22.3, 0),
	"ring_0": Vector3(-3.0, 17.75, 180), "ring_1": Vector3(-4.1, 17.8, 170), "ring_2": Vector3(2.0, 17.75, 200),
	"ring_3": Vector3(-5.2, 17.75, 160), "ring_4": Vector3(3.1, 17.8, 215), "ring_5": Vector3(-2.0, 17.8, 180),
	"ring_6": Vector3(-0.6, 17.7, 180), "ring_7": Vector3(0.7, 17.7, 190), "ring_8": Vector3(-6.3, 17.8, 150),
	"ring_9": Vector3(4.2, 17.8, 222), "ring_10": Vector3(-7.3, 17.8, 144),
}
const EDGES: Array[String] = [
	"counter-inside", "pickup-inside", "yard1-to_work", "to_work-work", "inside-door", "door-yard1", "yard1-yard2", "yard2-gate", "gate-out", "out-cross",
	"yard1-sign", "sign-door", "yard1-well", "yard2-well", "out-post", "gate-post",
	"cross-w1", "w1-w2", "w2-w3", "w3-w4", "cross-e1", "e1-e2", "e2-e3", "e3-e4", "e4-e5",
	"w1-chat_a", "w2-chat_a", "w1-chat_b", "e2-chat_c", "e3-chat_c", "e3-chat_d",
	"w2-to_bench_a", "to_bench_a-bench_a", "e2-to_bench_b", "to_bench_b-bench_b",
	"cross-stall_a", "cross-stall_b", "cross-stall_side", "stall_side-stall_corner", "stall_corner-stall_back",
	"e2-to_garden", "to_garden-garden",
	"play_a-play_b", "play_b-play_c", "play_c-play_d", "play_a-w2", "play_b-cross", "play_b-w1",
	"play_c-cross", "play_c-e1", "play_d-e2",
	"sky_0-cross", "sky_1-cross", "sky_2-e1", "sky_2-cross", "sky_3-cross", "sky_3-w1", "sky_4-e1",
	"sky_5-w1", "sky_6-e2", "sky_7-w1", "sky_8-out", "sky_8-cross", "sky_9-e1",
	"ring_0-out", "ring_1-out", "ring_2-out", "ring_3-out", "ring_4-out", "ring_5-out", "ring_6-out",
	"ring_7-out", "ring_8-out", "ring_9-out", "ring_10-out",
	"w3-to_camp", "to_camp-camp",
	"porch_0-w1", "porch_1-e1", "porch_2-e3", "porch_3-w3", "porch_4-e4",
	"sweep_0-porch_0", "sweep_3-porch_3",
]
## На этих участках расходятся по правой стороне.
const LANES: Array[String] = [
	"yard1", "yard2", "gate", "out", "cross", "w1", "w2", "w3", "e1", "e2", "e3", "e4",
]
const LANE_OFFSET := 0.33

static var _graph: AStar3D
static var _ids := {}
static var _names: Array[String] = []
static var _yaws := {}


## Имена мест на пути, без начального.
static func find_path(from: String, to: String) -> Array[String]:
	_build()
	var path: Array[String] = []
	for id in _graph.get_id_path(_ids[from], _ids[to]):
		path.append(_names[id])
	path.pop_front()
	return path


static func get_point(place: String) -> Vector3:
	_build()
	return _graph.get_point_position(_ids[place])


static func get_yaw(place: String) -> float:
	_build()
	return _yaws[place]


static func has_place(place: String) -> bool:
	_build()
	return _ids.has(place)


## Точка пути со сдвигом к правой обочине.
static func get_lane_point(before: Vector3, place: String, after: Vector3) -> Vector3:
	var point := get_point(place)
	if place not in LANES:
		return point
	var along := (after - before) * Vector3(1, 0, 1)
	return point + along.normalized().cross(Vector3.UP) * LANE_OFFSET


## Номер дома, если место — его порог или нутро, иначе -1.
static func get_house(place: String) -> int:
	return int(place.get_slice("_", 1)) if place.begins_with("home_") or place.begins_with("step_") else -1


static func get_house_transform(house: int) -> Transform3D:
	var spot := HOUSES[house]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(spot.y)), Vector3(spot.x, 0.0, spot.z))


static func _build() -> void:
	if _graph:
		return
	_graph = AStar3D.new()
	for place: String in PLACES:
		var spot: Vector3 = PLACES[place]
		_add(place, Vector3(spot.x, 0.0, spot.y), deg_to_rad(spot.z))
	for i in HOUSES.size():
		var house := get_house_transform(i)
		var yaw := deg_to_rad(HOUSES[i].y)
		_add("porch_%d" % i, house * Vector3(0.0, 0.0, 2.65), yaw)
		_add("step_%d" % i, house * Vector3(0.0, 0.12, 2.0), yaw)
		_add("home_%d" % i, house * Vector3(0.0, 0.12, 0.7), yaw)
		_add("sweep_%d" % i, house * Vector3(1.0, 0.0, 2.75), yaw - 0.7)
		_link("porch_%d" % i, "step_%d" % i)
		_link("step_%d" % i, "home_%d" % i)
	for edge in EDGES:
		_link(edge.get_slice("-", 0), edge.get_slice("-", 1))


static func _add(place: String, point: Vector3, yaw: float) -> void:
	_ids[place] = _names.size()
	_graph.add_point(_names.size(), point)
	_names.append(place)
	_yaws[place] = yaw


static func _link(a: String, b: String) -> void:
	_graph.connect_points(_ids[a], _ids[b])
