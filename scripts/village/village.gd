class_name Village
extends Node3D
## Деревня за воротами: расселяет жителей, открывает двери, посылает покупателей в лавку,
## собирает зрителей на учебный бой.

const DOOR_MODEL := preload("res://assets/models/house_door.glb")
## Пять разных домов, по порядку VillageMap.HOUSES.
const HOUSE_MODELS: Array[PackedScene] = [
	preload("res://assets/models/cottage_0.glb"),
	preload("res://assets/models/cottage_1.glb"),
	preload("res://assets/models/cottage_2.glb"),
	preload("res://assets/models/cottage_3.glb"),
	preload("res://assets/models/cottage_4.glb"),
]
const KNOCK := preload("res://assets/audio/wood_knock.wav")
const RING_CENTER := Vector3(-1.5, 0, 12)
const DOOR_TIME := 1.9
const DOORWAY := 1.7
const DOOR_ANGLE := -1.75
## У Гордея дверь висит набок, пока ему не выкуют петлю.
const SAGGING_HOUSE := 3
const SAG := 0.07
## Радим приходит после осады, в седьмой главе (счёт с нуля).
const CAMP_CHAPTER := 6
## Темнее этого солнца зажигают фонари.
const LAMP_SUN := 0.8

## Сцена и жители заданы в Village.tscn: preload здесь замкнул бы загрузку скриптов в кольцо.
@export var villager_scene: PackedScene
@export var residents: Array[VillagerData] = []

var villagers: Array[Villager] = []
var time := 0.0

var _life := AtmospherePreset.StreetLife.BUSY
var _claims := {}
var _doors: Array[Node3D] = []
var _door_left: Array[float] = []
var _absent := ""
var _has_bout := false
## Кто сейчас идёт за готовым заказом или null.
var _courier: Person

@onready var _people: Node3D = $People
@onready var _workshop: Workshop = $Workshop
@onready var _traveler: Traveler = $Traveler
@onready var _lamps: Node3D = $Lamps
@onready var _camp: Node3D = $RadimCamp
@onready var _camp_shape: CollisionShape3D = $RadimCamp/Body/Shape
@onready var _knock: AudioStreamPlayer3D = $Knock


func _ready() -> void:
	add_to_group("village")
	for i in VillageMap.HOUSES.size():
		var house: Node3D = HOUSE_MODELS[i].instantiate()
		house.transform = VillageMap.get_house_transform(i)
		add_child(house)
		# Что стоит за домом, видеокарта не рисует. Открытая дверь и комната остаются снаружи короба.
		var wall := OccluderInstance3D.new()
		wall.occluder = BoxOccluder3D.new()
		(wall.occluder as BoxOccluder3D).size = Vector3(3.3, 2.1, 0.1)
		wall.position = Vector3(0.0, 1.15, -1.3)
		house.add_child(wall)
		var door: Node3D = DOOR_MODEL.instantiate()
		door.transform = VillageMap.get_house_transform(i) * Transform3D(
			Basis.IDENTITY, VillageMap.DOOR + Vector3(-0.43, 0.02, 0.0)
		)
		add_child(door)
		_doors.append(door)
		_door_left.append(0.0)
	for resident in residents:
		var villager: Villager = villager_scene.instantiate()
		villager.setup(resident, self)
		_people.add_child(villager)
		villagers.append(villager)
	_traveler.village = self
	_absent = _get_absent()
	_settle()
	GameState.day_changed.connect(_settle.unbind(1))
	GameState.send_buyer = send_buyer
	GameState.stock_changed.connect(_update_apprentice)
	Story.changed.connect(_on_story_changed)
	Errands.changed.connect(_update_camp)
	_update_camp()
	_bake_ground.call_deferred()


## Recast строит по стенам, заборам и станциям сетку, где можно ходить.
func _bake_ground() -> void:
	var ground := NavigationMesh.new()
	ground.cell_size = 0.1
	ground.cell_height = 0.1
	ground.agent_radius = 0.3
	ground.agent_height = 1.7
	ground.agent_max_climb = 0.2
	ground.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	ground.geometry_collision_mask = 1
	ground.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	ground.geometry_source_group_name = "walls"
	ground.filter_baking_aabb = AABB(Vector3(-32, -1, -12), Vector3(64, 3.5, 50))
	for body in get_parent().find_children("*", "StaticBody3D", true, false):
		if not body is Person and not body is Breakable:
			body.add_to_group("walls")
	var walls := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(ground, walls, self)
	var region := NavigationRegion3D.new()
	region.name = "Ground"
	add_child(region)
	NavigationServer3D.bake_from_source_geometry_data_async(
		ground, walls, func() -> void: region.navigation_mesh = ground
	)


func _exit_tree() -> void:
	GameState.send_buyer = Callable()


func _process(delta: float) -> void:
	time += delta
	_call_customer()
	_workshop.is_hot = villagers.any(func(v: Villager) -> bool: return v.is_hammering())
	for i in _doors.size():
		_door_left[i] -= delta
		var goal := DOOR_ANGLE if _door_left[i] > 0.0 else 0.0
		var rest := deg_to_rad(VillageMap.HOUSES[i].y)
		var angle := angle_difference(rest, _doors[i].rotation.y)
		_doors[i].rotation.z = SAG if i == SAGGING_HOUSE and not Errands.is_done(&"hinge") else 0.0
		_doors[i].rotation.y = rest + lerpf(angle, goal, 1.0 - exp(-7.0 * delta))


func apply_preset(preset: AtmospherePreset) -> void:
	var is_dark := preset.sun_energy < LAMP_SUN
	_lamps.visible = is_dark
	for villager in villagers:
		villager.set_dark(is_dark)
	if preset.street_life == _life:
		return
	_life = preset.street_life
	Errands.is_street_busy = _life != AtmospherePreset.StreetLife.INDOORS
	for villager in villagers:
		# Покупатель и заказчик сначала закончат своё.
		if villager.duty not in [Villager.Duty.SHOP, Villager.Duty.RING, Villager.Duty.PICKUP]:
			villager.assign(get_duty(villager))


## Чем житель занят, когда ничего особенного не происходит.
func get_duty(villager: Villager) -> Villager.Duty:
	if villager.data.name == _absent or Story.index < villager.data.first_chapter:
		return Villager.Duty.AWAY
	if villager.data.is_watchman:
		return Villager.Duty.ROUTINE
	match _life:
		AtmospherePreset.StreetLife.INDOORS:
			return Villager.Duty.INDOORS
		AtmospherePreset.StreetLife.GATHERED:
			return Villager.Duty.SKY
	if villager.data.is_apprentice and not GameState.jobs.is_empty():
		return Villager.Duty.WORK
	return Villager.Duty.ROUTINE


func open_door(house: int) -> void:
	if _door_left[house] <= 0.0:
		_knock.global_position = _doors[house].global_position + Vector3.UP
		_knock.pitch_scale = randf_range(0.75, 0.9)
		_knock.play()
	_door_left[house] = DOOR_TIME


## В дверях кто-то идёт: домочадцы выходят по одному.
func is_doorway_busy(house: int, villager: Villager) -> bool:
	var step := VillageMap.get_point("step_%d" % house)
	return villagers.any(func(other: Villager) -> bool:
		return (
			other != villager and other.visible and other.is_walking()
			and other.global_position.distance_to(step) < DOORWAY
		)
	)


func get_home(person: String, fallback: int) -> int:
	for villager in villagers:
		if villager.data.name == person:
			return villager.data.house
	return fallback


## Занимает место; false — там уже кто-то есть.
func claim(place: String, villager: Villager) -> bool:
	if _claims.get(place, villager) != villager:
		return false
	release(villager)
	_claims[place] = villager
	villager.claimed = place
	return true


## Первое свободное место вида group_N.
func claim_free(group: String, villager: Villager) -> String:
	var i := 0
	while VillageMap.has_place("%s_%d" % [group, i]):
		if claim("%s_%d" % [group, i], villager):
			return villager.claimed
		i += 1
	return villager.get_home()


func release(villager: Villager) -> void:
	_claims.erase(villager.claimed)
	villager.claimed = ""


## Ближайший сосед, с которым можно поговорить.
func find_neighbor(villager: Villager, distance: float) -> Villager:
	var best: Villager = null
	for other in villagers:
		if other == villager or not other.visible or other.is_walking():
			continue
		var gap := other.global_position.distance_to(villager.global_position)
		if gap < distance:
			distance = gap
			best = other
	return best


## Отправляет к прилавку ближайшего свободного покупателя.
## false — идти некому, и товар ждёт.
func send_buyer() -> bool:
	if _has_bout or not is_visible_in_tree():
		return false
	var buyers := villagers.filter(func(v: Villager) -> bool: return v.duty == Villager.Duty.SHOP).size()
	if buyers >= GameState.get_stock_size():
		return true
	var best: Villager = null
	var distance := INF
	for villager in villagers:
		if not villager.data.is_customer or villager.duty in [Villager.Duty.SHOP, Villager.Duty.AWAY, Villager.Duty.PICKUP]:
			continue
		var gap := villager.global_position.distance_to(VillageMap.get_point("counter"))
		if gap < distance:
			distance = gap
			best = villager
	if best == null:
		return buyers > 0
	best.assign(Villager.Duty.SHOP)
	return true


## Зовёт хозяина первой готовой вещи на прилавке: соседа или проезжего.
func _call_customer() -> void:
	if GameState.pickups.is_empty() or _courier or _has_bout or Clock.is_night() or not is_visible_in_tree():
		return
	var pickup := GameState.pickups[0]
	for villager in villagers:
		if villager.data.name != pickup.order.customer_name:
			continue
		if villager.duty == Villager.Duty.AWAY:
			# Он сейчас гость главы и стоит тут же.
			GameState.collect(pickup)
		elif villager.duty != Villager.Duty.SHOP:
			_courier = villager
			villager.assign(Villager.Duty.PICKUP)
		return
	# Прежний проезжий ещё не ушёл с улицы.
	if not _traveler.visible:
		_courier = _traveler
		_traveler.come(pickup.order.customer_name)


func finish_pickup(person: Person) -> void:
	if _courier != person:
		return
	_courier = null
	if not GameState.pickups.is_empty():
		GameState.collect(GameState.pickups[0])


func strike_sparks() -> void:
	_workshop.strike()


## Заказали партию — подмастерье идёт к наковальне, докуёт — к своим делам.
func _update_apprentice() -> void:
	for villager in villagers:
		if villager.data.is_apprentice and villager.duty in [Villager.Duty.ROUTINE, Villager.Duty.WORK]:
			villager.assign(get_duty(villager))


func on_sold(_villager: Villager) -> void:
	get_tree().call_group("shop_counter", "ring_coins")


## Жители встают у забора и смотрят бой; двор на это время пустеет.
func start_bout() -> void:
	_has_bout = true
	_dismiss_customer()
	get_tree().call_group("visitor", "finish_leaving")
	for villager in villagers:
		if villager.duty != Villager.Duty.AWAY:
			villager.assign(Villager.Duty.RING)


func finish_bout() -> void:
	_has_bout = false
	for villager in villagers:
		if villager.duty == Villager.Duty.RING:
			villager.assign(get_duty(villager))


## Заказчик придёт заново: бой или ночь застали его в пути.
func _dismiss_customer() -> void:
	_courier = null
	_traveler.vanish()


func _settle() -> void:
	_dismiss_customer()
	_claims.clear()
	for i in villagers.size():
		villagers[i].settle(get_duty(villagers[i]), i)


## Гость главы — тот же человек, поэтому на улице его нет.
func _get_absent() -> String:
	var chapter := Story.get_chapter()
	return chapter.visitor_name if chapter else ""


func _on_story_changed() -> void:
	_absent = _get_absent()
	_update_camp()
	for villager in villagers:
		if (villager.duty == Villager.Duty.AWAY) != (get_duty(villager) == Villager.Duty.AWAY):
			villager.assign(get_duty(villager))


## Стоянка Радима у дороги: пока деревня не пустила его жить к себе.
func _update_camp() -> void:
	_camp.visible = Story.index >= CAMP_CHAPTER and not Errands.is_done(&"pledge")
	_camp_shape.set_deferred("disabled", not _camp.visible)
