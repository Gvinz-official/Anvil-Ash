class_name SortieSoldier
extends CharacterBody3D
## Боец вылазки: свой или из Вольного Клина. Подходит, замахивается, бьёт.
## Перед самым ударом оружие вспыхивает: это окно для парирования.

signal fell(soldier: SortieSoldier)

enum Kind { ALLY, RAIDER, SHIELDBEARER, CAPTAIN }
enum State { IDLE, ADVANCE, WINDUP, RECOVER, STAGGER, DOWN }
enum HitResult { BLOCKED, HURT, KILLED }

const STATS := {
	Kind.ALLY: {"health": 60.0, "speed": 3.2, "damage": 5.0, "windup": 0.7, "pause": 1.6},
	Kind.RAIDER: {"health": 75.0, "speed": 2.7, "damage": 16.0, "windup": 0.8, "pause": 1.3},
	Kind.SHIELDBEARER: {"health": 95.0, "speed": 2.2, "damage": 19.0, "windup": 0.9, "pause": 1.6},
	Kind.CAPTAIN: {"health": 240.0, "speed": 2.5, "damage": 30.0, "windup": 1.0, "pause": 1.1},
}
const REACH := 1.9
## За сколько секунд до удара вспыхивает оружие.
const FLASH_TIME := 0.35
## Слабее этого замаха щитоносца не пробить спереди.
const SHIELD_BREAK_POWER := 0.9
## Столько прижатый боец держится в одиночку, с.
const PINNED_TIME := 28.0
## Свои на отдельном слое: герой проходит сквозь них и не застревает.
const ALLY_LAYER := 16
const ALLY_DISTANCE := 2.8
const ARM_REST := -0.7
const ARM_RAISED := -2.8
const ARM_HIT := -1.0

var kind := Kind.RAIDER
var state := State.IDLE
var health := 0.0
## Главный герой вылазки: враги бьют его, свои идут за ним.
var fighter: SortieFighter
## Пара в поединке. Пока он идёт, враг занят, а свой прижат и может погибнуть.
var duel: SortieSoldier

## Стражник на боевой проверке: в цветах заставы и не падает, а сдаётся.
var is_sparring := false

var _timer := 0.0
var _pinned_left := PINNED_TIME
var _knockback := Vector3.ZERO
var _walk := 0.0
var _strafe := 1.0
var _stats: Dictionary

@onready var _figure: Node3D = $Figure
@onready var _arm: Node3D = $Figure/Arm
@onready var _flash: Node3D = $Figure/Arm/Flash
@onready var _sound: AudioStreamPlayer3D = $Sound


## Вызывать до add_child().
func setup(new_kind: Kind, new_fighter: SortieFighter) -> void:
	kind = new_kind
	fighter = new_fighter
	_stats = STATS[kind]
	health = _stats["health"]


func _ready() -> void:
	add_to_group("sortie_allies" if kind == Kind.ALLY else "sortie_enemies")
	if kind == Kind.ALLY:
		collision_layer = ALLY_LAYER
	var is_ours := kind == Kind.ALLY or is_sparring
	# Лица чередуются, чтобы в строю не стояли близнецы.
	var face := get_index() % 3 + 1
	for i in range(1, 4):
		get_node("Figure/Face%d" % i).visible = i == face
	$Figure/AllyCoat.visible = is_ours
	$Figure/EnemyCoat.visible = not is_ours
	$Figure/Shield.visible = kind == Kind.SHIELDBEARER
	$Figure/Crest.visible = kind == Kind.CAPTAIN
	$Figure/Arm/Axe.visible = kind == Kind.CAPTAIN
	$Figure/Arm/Sword.visible = kind != Kind.CAPTAIN
	if kind == Kind.CAPTAIN:
		_figure.scale = Vector3.ONE * 1.15
	_flash.visible = false
	_strafe = 1.0 if randf() < 0.5 else -1.0


func wake() -> void:
	if state == State.IDLE:
		state = State.ADVANCE
		_timer = randf_range(0.3, 1.2)


func is_down() -> bool:
	return state == State.DOWN


func is_pinned() -> bool:
	return kind == Kind.ALLY and duel != null


## Угрожает герою прямо сейчас: замах уже начат.
func is_attacking_fighter() -> bool:
	return state == State.WINDUP and _get_target() == fighter


func get_time_to_hit() -> float:
	return _timer if state == State.WINDUP else INF


func _physics_process(delta: float) -> void:
	if is_down():
		return
	_timer -= delta
	velocity = Vector3.ZERO
	match state:
		State.ADVANCE:
			_advance(delta)
		State.WINDUP:
			_face(_get_target(), delta * 4.0)
			if _timer <= 0.0:
				_strike()
		State.RECOVER, State.STAGGER:
			if _timer <= 0.0:
				_timer = 0.0 if state == State.STAGGER else _stats["pause"]
				state = State.ADVANCE
	if is_pinned() and state != State.IDLE:
		_pinned_left -= delta
		if _pinned_left <= 0.0:
			_go_down()
			return
	if kind == Kind.ALLY and not is_pinned():
		_keep_clear_of_fighter()
	velocity += _knockback
	_knockback = _knockback.lerp(Vector3.ZERO, minf(delta * 7.0, 1.0))
	move_and_slide()
	position.y = 0.0
	_animate(delta)


## Удар героя. power 0..1 — сила замаха.
func take_hit(damage: float, power: float, from: Vector3) -> HitResult:
	if is_down():
		return HitResult.BLOCKED
	wake()
	_end_duel()
	var push := (global_position - from) * Vector3(1, 0, 1)
	push = push.normalized()
	if _is_guarding(from):
		if power < SHIELD_BREAK_POWER:
			_knockback = push * 1.5
			return HitResult.BLOCKED
		# Полный замах отбивает щит в сторону, но сам удар теряет силу.
		damage *= 0.4
		stagger(1.3)
	health -= damage
	_knockback = push * lerpf(1.5, 5.0, power)
	if health <= 0.0:
		_go_down()
		return HitResult.KILLED
	if power >= (1.0 if kind == Kind.CAPTAIN else 0.6) and state != State.STAGGER:
		stagger(0.55)
	return HitResult.HURT


func stagger(time: float) -> void:
	if is_down():
		return
	state = State.STAGGER
	_timer = time
	_flash.visible = false


func push_back(from: Vector3, force: float) -> void:
	_knockback = ((global_position - from) * Vector3(1, 0, 1)).normalized() * force


## Удар другого бойца; герой бьёт через take_hit().
func receive_hit(damage: float, _attacker: SortieSoldier) -> void:
	if is_down() or is_pinned():
		return
	health -= damage
	if health <= 0.0:
		_go_down()


func _is_guarding(from: Vector3) -> bool:
	if kind != Kind.SHIELDBEARER or state in [State.WINDUP, State.RECOVER, State.STAGGER]:
		return false
	var to_attacker := (from - global_position).normalized()
	return to_attacker.dot(_figure.global_basis.z.normalized()) > 0.3


func _get_target() -> Node3D:
	if duel and not duel.is_down():
		return duel
	if kind != Kind.ALLY:
		return fighter
	var best: Node3D = null
	var best_distance := 10.0
	for enemy: SortieSoldier in get_tree().get_nodes_in_group("sortie_enemies"):
		var distance := global_position.distance_to(enemy.global_position)
		if not enemy.is_down() and enemy.state != State.IDLE and distance < best_distance:
			best = enemy
			best_distance = distance
	return best


func _advance(delta: float) -> void:
	var target := _get_target()
	if target == null:
		_follow_leader(delta)
		return
	_face(target, delta * 6.0)
	var offset := (target.global_position - global_position) * Vector3(1, 0, 1)
	var distance := offset.length()
	var forward := offset.normalized()
	if distance > REACH * 0.85:
		# Второй ряд не толпится, а ждёт очереди чуть поодаль.
		if target == fighter and distance < 3.6 and _timer > 0.0:
			velocity = forward.cross(Vector3.UP) * _strafe * 0.9
		else:
			velocity = forward * _stats["speed"]
	elif _timer <= 0.0:
		if target != fighter or _may_attack():
			state = State.WINDUP
			_timer = _stats["windup"]
	else:
		velocity = forward.cross(Vector3.UP) * _strafe * 0.5


## Героя атакуют не больше двух врагов сразу.
func _may_attack() -> bool:
	var attackers := 0
	for enemy: SortieSoldier in get_tree().get_nodes_in_group("sortie_enemies"):
		if enemy.is_attacking_fighter():
			attackers += 1
	return attackers < 2


func _follow_leader(delta: float) -> void:
	var offset := (fighter.global_position - global_position) * Vector3(1, 0, 1)
	_face(fighter, delta * 4.0)
	if offset.length() > 4.0:
		velocity = offset.normalized() * _stats["speed"]


## Свои обходят героя по кругу, чтобы не закрывать ему обзор.
func _keep_clear_of_fighter() -> void:
	var offset := (global_position - fighter.global_position) * Vector3(1, 0, 1)
	if offset.length() > ALLY_DISTANCE:
		return
	var away := offset.normalized()
	var right := fighter.global_basis.x
	velocity -= away * minf(velocity.dot(away), 0.0)
	velocity += away * 3.0 + right * (2.0 if offset.dot(right) >= 0.0 else -2.0)


func _strike() -> void:
	state = State.RECOVER
	_timer = 0.6
	_flash.visible = false
	var target := _get_target()
	if target == null:
		return
	_sound.pitch_scale = randf_range(0.85, 1.1)
	_sound.play()
	if global_position.distance_to(target.global_position) > REACH * 1.25:
		return
	if target == fighter:
		fighter.receive_hit(_stats["damage"], self)
	else:
		(target as SortieSoldier).receive_hit(_stats["damage"], self)


func _end_duel() -> void:
	if duel:
		var partner := duel
		duel = null
		partner.duel = null


func _go_down() -> void:
	state = State.DOWN
	_flash.visible = false
	_end_duel()
	($Collision as CollisionShape3D).set_deferred("disabled", true)
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if is_sparring:
		# Опускается, склонив голову и оружие.
		tween.tween_property(_figure, "position:y", -0.42, 0.45)
		tween.parallel().tween_property(_figure, "rotation:x", 0.3, 0.45)
	else:
		tween.tween_property(_figure, "rotation:x", -PI * 0.48, 0.45)
	tween.parallel().tween_property(_arm, "rotation:x", ARM_REST, 0.45)
	fell.emit(self)


func _face(target: Node3D, weight: float) -> void:
	# Цель могла упать, пока шёл замах.
	if target == null:
		return
	var offset := target.global_position - global_position
	_figure.rotation.y = lerp_angle(_figure.rotation.y, atan2(offset.x, offset.z), minf(weight, 1.0))


func _animate(delta: float) -> void:
	var goal := ARM_REST
	var pace := 8.0
	if state == State.WINDUP:
		goal = ARM_RAISED
		pace = 5.0
		_flash.visible = _timer < FLASH_TIME
	elif state == State.RECOVER and _timer > 0.25:
		goal = ARM_HIT
		pace = 28.0
	_arm.rotation.x = lerpf(_arm.rotation.x, goal, minf(delta * pace, 1.0))
	_walk += velocity.length() * delta
	_figure.position.y = absf(sin(_walk * 3.2)) * 0.06
	var lean := -0.3 if state == State.STAGGER else 0.0
	_figure.rotation.x = lerpf(_figure.rotation.x, lean, minf(delta * 10.0, 1.0))
