class_name SmelterStation
extends Station
## Плавильня во дворе: руда, меха и терпение. Пока жар держится в окне плавки,
## металл стекает в тигель; перегрев выжигает его. Готовый разливают по изложницам.

enum State { EMPTY, MELTING, READY }

const BATCH := 3
const IDLE_TEMPERATURE := 700.0
const FULL_TEMPERATURE := 1650.0
const PUMP_SPEED := 240.0
const COOL_SPEED := 75.0
const KINDLE_SPEED := 260.0
const MELT_TIME := 9.0
## Сколько чистоты уносит секунда перегрева.
const BURN_RATE := 0.09
const POUR_TIME := 1.6
## С такой чистоты из трёх кусков выходит три слитка и два.
const PURE := 0.85
const FAIR := 0.5

var state := State.EMPTY
var temperature := Workpiece.ROOM_TEMPERATURE
var progress := 0.0
var purity := 1.0
var _ore: OreData = GameState.ORES[0]
var _pumping := false
var _time := 0.0
var _message := ""

@onready var _light: OmniLight3D = $FireLight
@onready var _flames: GPUParticles3D = $Flames
@onready var _smoke: GPUParticles3D = $Smoke
@onready var _heap: Node3D = $Heap
@onready var _melt: MeshInstance3D = $Melt
@onready var _stream: MeshInstance3D = $Stream
@onready var _ingots: Node3D = $Ingots
@onready var _fire_sound: AudioStreamPlayer3D = $FireSound
@onready var _bellows_sound: AudioStreamPlayer3D = $BellowsSound
@onready var _pour_sound: AudioStreamPlayer3D = $PourSound


func _ready() -> void:
	# У каждой плавильни свой металл в тигле: цвет меняется вместе с рудой.
	_melt.material_override = _melt.material_override.duplicate()
	_stream.material_override = _melt.material_override
	_stream.visible = false
	_ingots.visible = false
	_update_view()


func get_prompt(player: Player) -> String:
	match state:
		State.EMPTY:
			if player.carried:
				return ""
			var count := _get_count()
			if count < BATCH:
				return "%s: есть %d, нужно %d   [ЛКМ] Другая руда" % [_ore.display_name, count, BATCH]
			return "[E] Загрузить: %s ×%d   [ЛКМ] Другая руда" % [_ore.display_name.to_lower(), BATCH]
		State.READY:
			return "[E] Разлить по изложницам"
	return "[Пробел] Качать меха"


func get_status() -> String:
	match state:
		State.EMPTY:
			return _message if _message else "Плавильня. Руду ломают в жиле у забора или покупают у прилавка"
		State.READY:
			return "%s расплавлено, чистота %d%%" % [_ore.metal.display_name, purity * 100.0]
	var hint := "держите жар"
	if temperature < _ore.melt_min:
		hint = "мало жара, качайте меха"
	elif temperature > _ore.melt_max:
		hint = "ПЕРЕГРЕВ, металл выгорает!"
	return "%s: %d °C — %s\nРасплавлено %d%%, чистота %d%%" % [
		_ore.display_name, temperature, hint, progress * 100.0, purity * 100.0
	]


func get_gauge() -> Vector3:
	return Vector3(temperature, _ore.melt_min, _ore.melt_max) if state == State.MELTING else Vector3.ZERO


func interact(player: Player) -> void:
	if state == State.EMPTY and player.carried == null and _get_count() >= BATCH:
		load_ore(_ore)
	elif state == State.READY and not _stream.visible:
		_pour()


func while_targeted(player: Player, _delta: float) -> void:
	_pumping = state == State.MELTING and Input.is_action_pressed("bellows")
	if state == State.EMPTY and player.carried == null and Input.is_action_just_pressed("strike"):
		next_ore()


func on_target_lost() -> void:
	_pumping = false
	_message = ""


func set_pumping(value: bool) -> void:
	_pumping = value


func next_ore() -> void:
	_ore = GameState.ORES[(GameState.ORES.find(_ore) + 1) % GameState.ORES.size()]
	_message = ""
	_update_view()


func load_ore(ore: OreData) -> void:
	_ore = ore
	GameState.take_ore(ore, BATCH)
	state = State.MELTING
	progress = 0.0
	purity = 1.0
	_ingots.visible = false
	($LoadSound as AudioStreamPlayer3D).play()
	_update_view()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_time += delta
	if state == State.EMPTY:
		temperature = move_toward(temperature, Workpiece.ROOM_TEMPERATURE, COOL_SPEED * 2.0 * delta)
	elif temperature < IDLE_TEMPERATURE:
		temperature = minf(temperature + KINDLE_SPEED * delta, IDLE_TEMPERATURE)
	else:
		var bonus := 1.0 + ForgeStation.PUMP_BONUS * GameState.get_upgrade(&"bellows")
		temperature = move_toward(
			temperature, FULL_TEMPERATURE if _pumping else IDLE_TEMPERATURE,
			(PUMP_SPEED * bonus if _pumping else COOL_SPEED) * delta
		)
	if state == State.MELTING:
		if temperature >= _ore.melt_min:
			progress = minf(progress + delta / MELT_TIME, 1.0)
		if temperature > _ore.melt_max:
			purity = maxf(purity - BURN_RATE * delta * (1.0 + (temperature - _ore.melt_max) / 80.0), 0.1)
		if progress >= 1.0:
			state = State.READY
			_pumping = false
	if _pumping and not _bellows_sound.playing:
		_bellows_sound.play()
	_update_view()


func _update_view() -> void:
	var fire := smoothstep(100.0, IDLE_TEMPERATURE, temperature)
	var heat := clampf(inverse_lerp(IDLE_TEMPERATURE, FULL_TEMPERATURE, temperature), 0.0, 1.0)
	_light.light_energy = (1.0 + 2.5 * heat) * fire * (1.0 + 0.06 * sin(_time * 11.0))
	_light.visible = fire > 0.02
	_flames.emitting = fire > 0.3
	_flames.amount_ratio = lerpf(0.4, 1.0, heat)
	_smoke.emitting = fire > 0.3
	_fire_sound.volume_db = lerpf(-12.0, -2.0, heat) + linear_to_db(maxf(fire, 0.0001))
	_heap.visible = state == State.MELTING and progress < 0.95
	_heap.scale = Vector3.ONE * lerpf(1.0, 0.45, progress)
	_melt.visible = state != State.EMPTY and progress > 0.05
	_melt.scale = Vector3(1.0, 1.0, 1.0) * lerpf(0.4, 1.0, progress)
	var glow := HeatScale.get_color(maxf(temperature, 1000.0))
	var material := _melt.material_override as StandardMaterial3D
	material.albedo_color = _ore.metal.base_color
	material.emission = glow.lerp(_ore.metal.base_color, 0.25)


## Сколько слитков выйдет при такой чистоте.
static func get_yield(value: float) -> int:
	if value >= PURE:
		return 3
	return 2 if value >= FAIR else 1


func _pour() -> void:
	_stream.visible = true
	_pour_sound.play()
	var count := get_yield(purity)
	for i in _ingots.get_child_count():
		(_ingots.get_child(i) as Node3D).visible = i < count
	await get_tree().create_timer(POUR_TIME, false).timeout
	_stream.visible = false
	collect()


## Слитки остыли и легли на стеллаж.
func collect() -> void:
	var count := get_yield(purity)
	state = State.EMPTY
	progress = 0.0
	GameState.add_ingots(_ore.metal, count)
	_message = "Отлито слитков: %d (%s). Они на стеллаже" % [count, _ore.metal.display_name.to_lower()]
	for mesh: MeshInstance3D in _ingots.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _melt.material_override.duplicate()
		var material := mesh.material_override as StandardMaterial3D
		create_tween().tween_property(material, "emission_energy_multiplier", 0.0, 4.0)
	_ingots.visible = true
	_update_view()


func _get_count() -> int:
	return GameState.ore.get(_ore.id, 0)
