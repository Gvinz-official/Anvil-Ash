class_name Traveler
extends Person
## Проезжий заказчик: приходит по улице за своей вещью, платит и уходит дальше.
## Один на всех, меняются имя и одежда.

const ROAD_ENDS: Array[String] = ["w4", "e5"]
const SPEED := 1.9
const PAY_TIME := 2.4
## Имя -> цвет одежды, убор, платье.
const LOOKS := {
	"Наёмник": [Color(0.2, 0.2, 0.24), PersonLook.Headwear.HOOD, PersonLook.Outfit.ROBE],
	"Охотник": [Color(0.2, 0.28, 0.16), PersonLook.Headwear.BEARDED, PersonLook.Outfit.TUNIC],
	"Купец": [Color(0.42, 0.14, 0.2), PersonLook.Headwear.CAP, PersonLook.Outfit.ROBE],
	"Караульный": [Color(0.24, 0.27, 0.36), PersonLook.Headwear.GUARD_NEW, PersonLook.Outfit.TUNIC],
	"Оруженосец": [Color(0.36, 0.3, 0.14), PersonLook.Headwear.SAVVA, PersonLook.Outfit.TUNIC],
	"Знатная дама": [Color(0.3, 0.1, 0.28), PersonLook.Headwear.SCARF, PersonLook.Outfit.ROBE],
	"Жених": [Color(0.16, 0.3, 0.42), PersonLook.Headwear.SAVVA, PersonLook.Outfit.TUNIC],
	"Ополченец": [Color(0.33, 0.26, 0.19), PersonLook.Headwear.GUARD, PersonLook.Outfit.TUNIC],
}
const LINES: Array[String] = [
	"Пришёл за своим. Говорят, вы не обманываете ни в весе, ни в сроках.",
	"Дорога длинная, дело короткое. Забираю и дальше.",
	"Хорошая у вас кузница. Слышно издалека, найти легко.",
]

var village: Village
var _left := 0.0
var _home := ""


func _ready() -> void:
	super()
	_set_present(false)


func interact(_player: Player) -> void:
	_say(LINES[hash(station_name) % LINES.size()])


func come(customer: String) -> void:
	station_name = customer
	var looks: Array = LOOKS.get(customer, LOOKS["Ополченец"])
	var look := PersonLook.new()
	look.color = looks[0]
	look.headwear = looks[1]
	look.outfit = looks[2]
	dress(look)
	_home = ROAD_ENDS[hash(customer) % ROAD_ENDS.size()]
	put(_home)
	_set_present(true)
	travel("pickup", SPEED)


## Начался учебный бой или наступила ночь: проезжего здесь нет.
func vanish() -> void:
	put(ROAD_ENDS[0])
	_set_present(false)


func _live(delta: float, in_scene: bool, is_my_line: bool) -> void:
	_update_solidity()
	if in_scene:
		_figure.velocity = Vector3.ZERO
		if is_my_line:
			_figure.look_target = _player.global_position + Vector3.UP * Player.EYE_HEIGHT
			_turn_to(_yaw_to(_player.global_position), delta)
			_gesticulate(delta, VillagerPoses.Idle.RELAXED)
		return
	_figure.look_target = Vector3.INF
	if is_walking():
		_figure.pace = 6.0
		_figure.goal = PersonPose.new()
		_walk(delta)
		return
	if spot != "pickup":
		return
	_figure.goal = VillagerPoses.rest(VillagerPoses.Idle.HIPS)
	_turn_to(VillageMap.get_yaw(spot), delta, 4.0)
	_left -= delta
	if _left <= 0.0:
		village.finish_pickup(self)
		travel(_home, SPEED)


func _on_arrived() -> void:
	if spot == "pickup":
		_left = PAY_TIME
	else:
		_set_present(false)
