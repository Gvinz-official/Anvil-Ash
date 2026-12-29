class_name Bout
extends Node3D
## Боевая проверка во дворе: прототип проходит короткий учебный бой со стражей.
## Оружием надо одолеть троих, щитом принять удары, в шлеме выстоять против пар.

signal finished(passed: bool)

const SOLDIER := preload("res://scenes/sortie/SortieSoldier.tscn")
const LEATHER := preload("res://assets/materials/models/leather.tres")
const RING_RADIUS := 3.7
## Качество снаряжения, которое игроку одолжили на бой.
const LENT_QUALITY := 75.0
## Пауза перед боем, чтобы прочитать подсказку, с.
const READY_TIME := 2.5
const BLOCKS_NEEDED := 4
## Если бой пропустить, стража примет только работу не хуже этой.
const SKIP_QUALITY := 80.0
## Противники по очереди; в одной группе выходят вместе.
const WAVES := {
	CraftRecipe.Trial.WEAPON: [
		[SortieSoldier.Kind.RAIDER],
		[SortieSoldier.Kind.SHIELDBEARER, SortieSoldier.Kind.RAIDER],
	],
	CraftRecipe.Trial.SHIELD: [[SortieSoldier.Kind.RAIDER]],
	CraftRecipe.Trial.HELMET: [
		[SortieSoldier.Kind.RAIDER, SortieSoldier.Kind.RAIDER],
		[SortieSoldier.Kind.SHIELDBEARER, SortieSoldier.Kind.RAIDER],
	],
}
const HINTS := {
	CraftRecipe.Trial.WEAPON: "Держите ЛКМ — замах, отпустите — удар. Щитоносца пробьёт только полный замах",
	CraftRecipe.Trial.SHIELD: "ПКМ или пробел — щит. Поднимите его, когда оружие вспыхнет, и удар отскочит",
	CraftRecipe.Trial.HELMET: "Шлем гасит удары. ЛКМ — удар, ПКМ или пробел — щит",
}

var is_over := false
var blocks := 0

var _recipe: CraftRecipe
var _quality := 0.0
var _wave := -1
var _partners: Array[SortieSoldier] = []

@onready var fighter: SortieFighter = $Fighter
@onready var _hud: SortieHUD = $HUD


## Вызывать до add_child().
func setup(recipe: CraftRecipe, quality: float) -> void:
	_recipe = recipe
	_quality = quality
	var trial := recipe.trial
	var hero: SortieFighter = $Fighter
	hero.setup(
		quality if trial == CraftRecipe.Trial.WEAPON else LENT_QUALITY,
		quality if trial == CraftRecipe.Trial.SHIELD else LENT_QUALITY
	)
	if trial == CraftRecipe.Trial.WEAPON:
		hero.weapon = recipe
	elif trial == CraftRecipe.Trial.HELMET:
		hero.armor = lerpf(0.2, 0.7, quality / 100.0)


func _ready() -> void:
	# Группа общая с вылазкой: по ней меню паузы предлагает пропустить бой.
	add_to_group("sortie")
	(fighter.get_node("Camera/Sword/Sleeve/Mesh") as MeshInstance3D).material_override = LEATHER
	fighter.make_current()
	fighter.downed.connect(_on_downed)
	fighter.guarded.connect(_on_guarded)
	fighter.health_changed.connect(_hud.flash_hurt)
	_next_wave()
	_hud.fade(0.0, 0.8)
	_hud.show_message(HINTS[_recipe.trial], 5.0)


func _physics_process(_delta: float) -> void:
	_hud.update_vitals(fighter)
	_keep_in_ring(fighter)
	for partner in _partners:
		_keep_in_ring(partner)


## Не драться самому, а отдать вещь страже: решит её качество.
func skip() -> void:
	if not is_over:
		_end(_quality >= SKIP_QUALITY, 0.0)


func _next_wave() -> void:
	var waves: Array = WAVES[_recipe.trial]
	_wave += 1
	var kinds: Array = waves[mini(_wave, waves.size() - 1)]
	for i in kinds.size():
		var partner: SortieSoldier = SOLDIER.instantiate()
		partner.setup(kinds[i], fighter)
		partner.is_sparring = true
		partner.position = Vector3((i - (kinds.size() - 1) * 0.5) * 2.4, 0.0, RING_RADIUS - 0.6)
		partner.fell.connect(_on_partner_fell)
		add_child(partner)
		create_tween().tween_callback(partner.wake).set_delay(READY_TIME if _wave == 0 else 0.1)
		_partners.append(partner)
	_update_goal()


func _on_partner_fell(_partner: SortieSoldier) -> void:
	_update_goal()
	if is_over or not _partners.all(func(p: SortieSoldier) -> bool: return p.is_down()):
		return
	var is_last: bool = _wave >= (WAVES[_recipe.trial] as Array).size() - 1
	if is_last and _recipe.trial != CraftRecipe.Trial.SHIELD:
		_end(true, 1.6)
		return
	_hud.show_message("Сдаётся! Следующие!", 1.5)
	await get_tree().create_timer(1.2, false).timeout
	if not is_over:
		_next_wave()


func _on_guarded() -> void:
	if is_over or _recipe.trial != CraftRecipe.Trial.SHIELD:
		return
	blocks += 1
	_update_goal()
	if blocks >= BLOCKS_NEEDED:
		_end(true, 1.6)


func _on_downed() -> void:
	if not is_over:
		_end(false, 1.6)


func _update_goal() -> void:
	var goal := "Примите удары на щит: %d из %d" % [blocks, BLOCKS_NEEDED]
	if _recipe.trial != CraftRecipe.Trial.SHIELD:
		var total := 0
		for wave: Array in WAVES[_recipe.trial]:
			total += wave.size()
		var beaten := _partners.filter(func(p: SortieSoldier) -> bool: return p.is_down()).size()
		goal = "Одолейте стражников: %d из %d" % [beaten, total]
	_hud.set_goal(goal, "Боевая проверка: %s, %d%%" % [_recipe.item_name.to_lower(), _quality])


func _keep_in_ring(body: Node3D) -> void:
	var flat := Vector2(body.position.x, body.position.z).limit_length(RING_RADIUS)
	body.position = Vector3(flat.x, body.position.y, flat.y)


func _end(passed: bool, delay: float) -> void:
	is_over = true
	# Бой решён: после этого никто уже не бьёт.
	fighter.set_physics_process(false)
	for partner in _partners:
		partner.set_physics_process(false)
	if delay > 0.0:
		_hud.show_message("Стража довольна!" if passed else "Вас сбили с ног", delay)
		await get_tree().create_timer(delay, false).timeout
		await _hud.fade(1.0, 0.6).finished
	finished.emit(passed)
