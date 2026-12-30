class_name CrowdAgent
extends Node
## Место человека в толпе. Навигация по нему считает, как идущим разойтись.
## Работает с сервером напрямую: NavigationAgent3D молчит, пока ему не задали цель пути.

## Столько кадров годится ответ; без физики (в тестах) люди идут прямо по тропе.
const ADVICE_FRAMES := 12

@export var radius := 0.32

var _agent := RID()
var _advice := Vector3.ZERO
var _fresh := 0


func _ready() -> void:
	var body: Node3D = get_parent()
	_agent = NavigationServer3D.agent_create()
	NavigationServer3D.agent_set_map(_agent, body.get_world_3d().navigation_map)
	NavigationServer3D.agent_set_radius(_agent, radius)
	NavigationServer3D.agent_set_neighbor_distance(_agent, 3.5)
	NavigationServer3D.agent_set_max_neighbors(_agent, 6)
	NavigationServer3D.agent_set_time_horizon_agents(_agent, 1.6)
	NavigationServer3D.agent_set_avoidance_callback(_agent, _take_advice)
	set_present(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _agent.is_valid():
		NavigationServer3D.free_rid(_agent)


## Спрятанного в доме не обходят.
func set_present(present: bool) -> void:
	NavigationServer3D.agent_set_avoidance_enabled(_agent, present)


## Стоящий (yields = false) никому не уступает, его обходят.
func tell(at: Vector3, wish: Vector3, top_speed: float, yields: bool) -> void:
	NavigationServer3D.agent_set_position(_agent, at)
	NavigationServer3D.agent_set_max_speed(_agent, top_speed)
	NavigationServer3D.agent_set_avoidance_priority(_agent, 0.5 if yields else 1.0)
	NavigationServer3D.agent_set_velocity(_agent, wish)


## Скорость, при которой ни с кем не столкнуться; без свежего ответа — та, что хотели.
func get_advice(wish: Vector3) -> Vector3:
	_fresh -= 1
	return _advice if _fresh >= 0 else wish


func _take_advice(safe: Vector3) -> void:
	_advice = safe * Vector3(1, 0, 1)
	_fresh = ADVICE_FRAMES
