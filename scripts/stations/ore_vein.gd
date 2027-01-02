class_name OreVein
extends Station
## Рудная жила у забора: несколько ударов кайлом — кусок руды.
## За день выбирают немного, за ночь глыба осыпается и открывает новое.

const HITS_PER_CHUNK := 3
const SWING_TIME := 0.16
const CHIP_COUNT := 5

var _hits := 0
var _swing: Tween
var _message := ""
var _rng := RandomNumberGenerator.new()

@onready var _pick: Node3D = $Pick
@onready var _dust: GPUParticles3D = $Dust
@onready var _sound: AudioStreamPlayer3D = $HitSound
@onready var _chunks: Node3D = $Chunks


func _ready() -> void:
	_rng.randomize()
	_pick.visible = false
	GameState.day_changed.connect(_refresh.unbind(1))
	GameState.ore_changed.connect(_refresh)
	_refresh()


func get_prompt(player: Player) -> String:
	if player.carried:
		return ""
	return "[ЛКМ] Бить кайлом" if GameState.get_vein_left() > 0 else "Жила выбрана, за ночь осыплется новое"


func get_status() -> String:
	if _message:
		return _message
	var parts: PackedStringArray = []
	for ore in GameState.ORES:
		parts.append("%s: %d" % [ore.display_name.to_lower(), GameState.ore.get(ore.id, 0)])
	return "Рудная жила. У вас %s" % ", ".join(parts)


func interact(_player: Player) -> void:
	pass


func while_targeted(player: Player, _delta: float) -> void:
	_pick.visible = player.carried == null and GameState.get_vein_left() > 0
	if Input.is_action_just_pressed("strike") and _pick.visible:
		swing(player)


func on_target_lost() -> void:
	_pick.visible = false
	_message = ""


func swing(player: Player) -> void:
	if _swing and _swing.is_running():
		return
	_swing = create_tween().set_trans(Tween.TRANS_QUAD)
	_swing.tween_property(_pick, "rotation:x", 0.9, SWING_TIME)
	_swing.tween_property(_pick, "rotation:x", -0.5, SWING_TIME * 0.6).set_ease(Tween.EASE_IN)
	_swing.tween_callback(_impact.bind(player))
	_swing.tween_property(_pick, "rotation:x", 0.0, SWING_TIME)


func _impact(player: Player) -> void:
	_dust.restart()
	_sound.pitch_scale = _rng.randf_range(0.9, 1.1)
	_sound.play()
	if player:
		player.shake(0.006)
	chip()


## Один удар; каждый третий отламывает кусок.
func chip() -> void:
	if GameState.get_vein_left() <= 0:
		return
	_hits += 1
	if _hits < HITS_PER_CHUNK:
		_message = "Порода поддаётся…"
		return
	_hits = 0
	var ore := _pick_ore()
	GameState.mine(ore)
	_message = "Есть! %s" % ore.display_name


func _pick_ore() -> OreData:
	var total := 0.0
	for ore in GameState.ORES:
		total += ore.vein_weight
	var roll := _rng.randf() * total
	for ore in GameState.ORES:
		roll -= ore.vein_weight
		if roll <= 0.0:
			return ore
	return GameState.ORES[0]


func _refresh() -> void:
	for i in _chunks.get_child_count():
		(_chunks.get_child(i) as Node3D).visible = i < GameState.get_vein_left()
