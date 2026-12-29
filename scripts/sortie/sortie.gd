class_name Sortie
extends Node3D
## Вылазка из шестой главы: три телеги обоза, у каждой охрана и прижатые свои.
## Проиграть нельзя, но от боя зависит, сколько бойцов вернётся.

## Сцена закончена; fallen — сколько бойцов не вернулось.
signal finished(fallen: int)

const SOLDIER := preload("res://scenes/sortie/SortieSoldier.tscn")
const HORN := preload("res://assets/audio/horn.wav")
const SQUAD_SIZE := 9
const WAKE_DISTANCE := 13.0
## Столько раз свои закроют Руту собой; дальше потери не растут.
const MAX_FALLEN := 5
const SKIP_FALLEN := 2

## Охрана телег: позиции относительно телеги. duels — враг, прижавший своего.
const GROUPS: Array[Dictionary] = [
	{
		"guards": [
			[SortieSoldier.Kind.RAIDER, Vector3(-2.6, 0, -2.5)],
			[SortieSoldier.Kind.RAIDER, Vector3(-0.8, 0, 2.5)],
		],
		"duels": [Vector3(-6.5, 0, -1.0)],
	},
	{
		"guards": [
			[SortieSoldier.Kind.SHIELDBEARER, Vector3(2.6, 0, -3.0)],
			[SortieSoldier.Kind.RAIDER, Vector3(4.6, 0, -0.5)],
			[SortieSoldier.Kind.RAIDER, Vector3(1.8, 0, 2.5)],
		],
		"duels": [Vector3(8.5, 0, -2.0)],
	},
	{
		"guards": [
			[SortieSoldier.Kind.CAPTAIN, Vector3(-2.6, 0, -2.6)],
			[SortieSoldier.Kind.RAIDER, Vector3(-5.0, 0, -0.5)],
			[SortieSoldier.Kind.SHIELDBEARER, Vector3(-1.0, 0, -5.5)],
			[SortieSoldier.Kind.RAIDER, Vector3(-3.5, 0, 2.0)],
		],
		"duels": [Vector3(-8.5, 0, -4.0), Vector3(4.0, 0, -4.5)],
	},
]
const START_HINTS: Array[String] = [
	"Держите ЛКМ — замах, отпустите — удар. Полный замах бьёт сильнее и задевает всех рядом",
	"ПКМ или пробел — щит. Поднимите его, когда вражеское оружие вспыхнет, и враг откроется",
	"Наших прижали! Отбейте их, пока они держатся",
]

var fallen := 0
var burned := 0
var is_over := false

var _guards: Array[Array] = []

@onready var fighter: SortieFighter = $Fighter
@onready var _hud: SortieHUD = $HUD
@onready var _horn: AudioStreamPlayer = $Horn
@onready var _wagons: Array[SortieWagon] = [$Wagon, $Wagon2, $Wagon3]


## Качество меча и щита 0..100; вызывать до add_child().
func setup(sword: float, shield: float) -> void:
	($Fighter as SortieFighter).setup(sword, shield)


func _ready() -> void:
	add_to_group("sortie")
	for i in GROUPS.size():
		_spawn_group(i)
	for spot: Marker3D in $Squad.get_children():
		_spawn(SortieSoldier.Kind.ALLY, spot.position).wake()
	fighter.make_current()
	fighter.downed.connect(_on_downed)
	fighter.health_changed.connect(_on_health_changed)
	_update_goal()
	_horn.play()
	_hud.fade(0.0, 1.2)
	_show_start_hints()


func _physics_process(delta: float) -> void:
	_hud.update_vitals(fighter)
	if is_over:
		return
	for i in _wagons.size():
		if _wagons[i].global_position.distance_to(fighter.global_position) < WAKE_DISTANCE:
			_wake_group(i)
	_update_wagon_use(delta)


## Телега, рядом с которой стоит герой, или null.
func get_near_wagon() -> SortieWagon:
	for wagon in _wagons:
		var distance := wagon.global_position.distance_to(fighter.global_position)
		if not wagon.is_burning and distance < SortieWagon.USE_DISTANCE:
			return wagon
	return null


func is_guarded(wagon: SortieWagon) -> bool:
	return _guards[_wagons.find(wagon)].any(
		func(soldier: SortieSoldier) -> bool: return not soldier.is_down()
	)


## Пропустить бой: исход, как раньше, решает качество меча.
func skip() -> void:
	if not is_over:
		var great := Story.get_chapter().great_quality / 100.0
		_end(0 if fighter.sword_quality >= great else maxi(fallen, SKIP_FALLEN), 0.0)


func _spawn_group(index: int) -> void:
	var origin := _wagons[index].position
	var soldiers: Array = []
	for guard: Array in GROUPS[index]["guards"]:
		soldiers.append(_spawn(guard[0], origin + guard[1]))
	for spot: Vector3 in GROUPS[index]["duels"]:
		var enemy := _spawn(SortieSoldier.Kind.RAIDER, origin + spot)
		var ally := _spawn(SortieSoldier.Kind.ALLY, origin + spot + Vector3(0, 0, -1.5))
		enemy.duel = ally
		ally.duel = enemy
		soldiers.append(enemy)
	_guards.append(soldiers)


func _spawn(kind: SortieSoldier.Kind, spot: Vector3) -> SortieSoldier:
	var soldier: SortieSoldier = SOLDIER.instantiate()
	soldier.setup(kind, fighter)
	soldier.position = spot
	soldier.fell.connect(_on_soldier_fell)
	add_child(soldier)
	return soldier


func _wake_group(index: int) -> void:
	for soldier: SortieSoldier in _guards[index]:
		if soldier.state == SortieSoldier.State.IDLE:
			if soldier.duel:
				soldier.duel.wake()
			soldier.wake()


func _update_wagon_use(delta: float) -> void:
	var wagon := get_near_wagon()
	if wagon == null:
		_hud.set_prompt("")
	elif is_guarded(wagon):
		_hud.set_prompt("Сначала отбейте охрану")
	elif Input.is_action_pressed("interact"):
		_hud.set_prompt("Поджигаем… %d%%" % minf(wagon.progress * 100.0, 100.0))
		if wagon.advance_burn(delta):
			_on_wagon_burned()
	else:
		_hud.set_prompt("[E] Держите, чтобы поджечь")


func _on_wagon_burned() -> void:
	burned += 1
	fighter.heal(45.0)
	_update_goal()
	if burned < _wagons.size():
		_hud.show_message("Горит! Дальше по дороге")
		return
	_horn.play()
	_hud.show_message("Обоз горит. Отходим к воротам!")
	_end(fallen, 3.0)


func _on_soldier_fell(soldier: SortieSoldier) -> void:
	if soldier.kind == SortieSoldier.Kind.ALLY:
		_lose_fighter("Наш боец пал")
	elif soldier.kind == SortieSoldier.Kind.CAPTAIN:
		_hud.show_message("Их капитан повержен!")


## Руту закрывает собой один из своих, и бой продолжается.
func _on_downed() -> void:
	_lose_fighter("Руту закрыл собой её боец")
	fighter.heal(65.0)
	for enemy: SortieSoldier in get_tree().get_nodes_in_group("sortie_enemies"):
		if enemy.global_position.distance_to(fighter.global_position) < 5.0:
			enemy.push_back(fighter.global_position, 9.0)
			enemy.stagger(2.0)


func _on_health_changed() -> void:
	if fighter.health < SortieFighter.MAX_HEALTH:
		_hud.flash_hurt()


func _lose_fighter(message: String) -> void:
	if is_over:
		return
	fallen = mini(fallen + 1, MAX_FALLEN)
	_hud.show_message(message)
	_update_goal()


func _update_goal() -> void:
	_hud.set_goal(
		"Сожгите обоз: %d из %d" % [burned, _wagons.size()],
		"В строю: %d из %d" % [SQUAD_SIZE - fallen, SQUAD_SIZE]
	)


func _show_start_hints() -> void:
	var tween := create_tween()
	for hint in START_HINTS:
		tween.tween_callback(_hud.show_message.bind(hint, 4.0))
		tween.tween_interval(5.0)


func _end(result: int, delay: float) -> void:
	is_over = true
	fallen = result
	_hud.set_prompt("")
	if delay > 0.0:
		var tween := _hud.fade(0.0, delay)
		tween.tween_property(_hud.get_node("Fade"), "color:a", 1.0, 1.0)
		await tween.finished
	finished.emit(fallen)
