class_name Villager
extends Person
## Житель деревни: ходит по распорядку, болтает с соседями, прячется от дождя и осады,
## заходит в лавку и смотрит учебные бои.

## WORK — куёт партию во дворе, PICKUP — идёт за готовым заказом.
enum Duty { ROUTINE, INDOORS, SKY, SHOP, RING, AWAY, WORK, PICKUP }
enum Prop { NONE, HOE, BROOM, BUCKET, BASKET, SPEAR, HAMMER }

const PROPS := {
	Prop.HOE: preload("res://assets/models/prop_hoe.glb"),
	Prop.BROOM: preload("res://assets/models/prop_broom.glb"),
	Prop.BUCKET: preload("res://assets/models/prop_bucket.glb"),
	Prop.BASKET: preload("res://assets/models/prop_basket.glb"),
	Prop.SPEAR: preload("res://assets/models/prop_spear.glb"),
	Prop.HAMMER: preload("res://assets/models/hammer.glb"),
}
const MARKER_FONT := preload("res://assets/ui/fonts/Philosopher-Bold.ttf")
const LANTERN := preload("res://assets/models/prop_lantern.glb")
const HAMMER_SOUND := preload("res://assets/audio/hammer_hot_1.wav")
const TOOLS := {
	VillagerStop.Activity.HOE: Prop.HOE,
	VillagerStop.Activity.SWEEP: Prop.BROOM,
	VillagerStop.Activity.DRAW_WATER: Prop.BUCKET,
}
## Женщины в платках стоят, сложив руки.
const FOLDED_HANDS: Array[PersonLook.Headwear] = [
	PersonLook.Headwear.SCARF, PersonLook.Headwear.KERCHIEF, PersonLook.Headwear.SHAWL,
]
const HURRY := 2.3
const BUY_TIME := 2.6
const CHAT_DISTANCE := 1.7
const CHAT_TURN := 3.4
## Точка на небе, куда падают звёзды.
const SKY := Vector3(0, 26, 62)

var data: VillagerData
var village: Village
var duty := Duty.ROUTINE
## Место, занятое жителем, чтобы другие туда не шли.
var claimed := ""

var _index := 0
var _left := 0.0
var _idle := VillagerPoses.Idle.RELAXED
var _idle_left := 0.0
var _line := 0
var _prop_kind := Prop.NONE
var _prop: Node3D
var _lantern: Node3D
var _light: OmniLight3D
var _hammer_sound: AudioStreamPlayer3D
var _beat := 0
var _is_dark := false
var _marker := Label3D.new()
var _marker_left := 0.0
var _has_new_headwear := false
## Деревня его ещё не приняла.
var _is_outcast := false


func setup(new_data: VillagerData, new_village: Village) -> void:
	data = new_data
	village = new_village


func _ready() -> void:
	super()
	station_name = data.name
	dress(data.look)
	_make_marker()
	Errands.changed.connect(_on_errands_changed)
	_on_errands_changed()
	if data.look.is_child:
		var shape: CylinderShape3D = _collision.shape.duplicate()
		shape.height = 1.2
		_collision.shape = shape
		_collision.position.y = 0.6
	if data.is_apprentice:
		_hammer_sound = AudioStreamPlayer3D.new()
		_hammer_sound.stream = HAMMER_SOUND
		_hammer_sound.volume_db = -17.0
		_hammer_sound.max_distance = 30.0
		_hammer_sound.position = Vector3(0, 0.75, 0.6)
		add_child(_hammer_sound)
	if data.is_watchman:
		_lantern = LANTERN.instantiate()
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.68, 0.36)
		_light.light_energy = 1.6
		_light.omni_range = 6.5
		_light.position.y = -0.2
		_lantern.add_child(_light)
		_figure.add_child(_lantern)


func get_prompt(player: Player) -> String:
	var errand := Errands.get_delivery(data.name, player.carried)
	if errand == null:
		return super(player)
	return "[E] Отдать: %s" % errand.get_item_label()


func interact(player: Player) -> void:
	var ready := Errands.get_delivery(data.name, player.carried)
	if ready:
		_accept_item(ready, player)
		return
	var expected := Errands.get_expected(data.name, player.carried)
	if expected:
		_say(Errands.get_refusal(expected, player.carried))
		return
	var asked := Errands.get_active_from(data.name)
	if asked:
		_say(asked.waiting)
		return
	var offer := Errands.get_offer(data.name)
	if offer:
		get_tree().call_group(
			"story_panel", "ask", _make_pages(offer.offer), offer.question, offer.yes, offer.no,
			func(accepted: bool) -> void:
				if accepted:
					Errands.accept(offer)
		)
		return
	_chatter()


func _accept_item(errand: ErrandData, player: Player) -> void:
	if errand.kind == ErrandData.Kind.FORGE:
		player.release().queue_free()
	Errands.complete(errand)
	get_tree().call_group("story_panel", "show_pages", _make_pages(errand.thanks))


func _chatter() -> void:
	var lines := data.calm
	if Story.get_chapter() == null or Story.index >= 6:
		lines = data.peaceful
	elif Story.index >= 2:
		lines = data.alarmed
	if _is_outcast:
		lines = data.outcast
	if data.is_apprentice and not GameState.jobs.is_empty():
		lines = data.working
	lines = lines + Errands.get_later_lines(data.name)
	_say(lines[_line % lines.size()])
	_line += 1


func get_home() -> String:
	return "home_%d" % data.house


## Ставит жителя сразу на место: утром и при загрузке. step сдвигает распорядок.
func settle(new_duty: Duty, step: int) -> void:
	duty = new_duty
	village.release(self)
	_index = step % _get_routine().size()
	_left = 0.0
	put(get_home())
	_set_present(false)
	match duty:
		Duty.ROUTINE:
			var stop := _get_stop()
			if stop.place != "home" and village.claim(stop.place, self):
				put(stop.place)
				_set_present(true)
			_left = stop.duration * randf_range(0.3, 1.0)
		Duty.SKY:
			put(village.claim_free("sky", self))
			_set_present(true)
		Duty.WORK:
			put("work")
			_set_present(true)
			_left = INF
	_update_prop()


## Меняет занятие: дойти до нового места нужно самому.
func assign(new_duty: Duty) -> void:
	if duty == new_duty:
		return
	var was_away := duty == Duty.AWAY
	duty = new_duty
	village.release(self)
	match duty:
		Duty.ROUTINE:
			# Расходятся не все разом.
			_left = randf_range(0.0, 9.0) if not visible else 0.0
			if visible:
				_next_stop()
		Duty.INDOORS:
			travel(get_home(), HURRY)
		Duty.SKY:
			_set_present(true)
			travel(village.claim_free("sky", self), 1.6)
		Duty.SHOP:
			_set_present(true)
			travel("door", 1.6)
		Duty.PICKUP:
			_set_present(true)
			travel("pickup", HURRY if visible else 1.6)
		Duty.WORK:
			_set_present(true)
			travel("work", 1.5)
		Duty.RING:
			_set_present(true)
			put(village.claim_free("ring", self))
		Duty.AWAY:
			put(get_home())
			_set_present(false)
	if was_away and duty == Duty.INDOORS:
		put(get_home())
	_update_prop()


func set_dark(dark: bool) -> void:
	_is_dark = dark
	if _lantern:
		_lantern.visible = dark


## Внутри дома никого не видно, но время идёт.
func _process(delta: float) -> void:
	if not visible and not get_tree().paused and village.is_visible_in_tree():
		_tick_inside(delta)
	super(delta)


func _tick_inside(delta: float) -> void:
	if duty != Duty.ROUTINE:
		return
	_left -= delta
	if _left > 0.0:
		return
	if village.is_doorway_busy(data.house, self):
		_left = 0.8
		return
	_next_stop()


func _live(delta: float, in_scene: bool, is_my_line: bool) -> void:
	_update_solidity()
	if is_my_line:
		_figure.velocity = Vector3.ZERO
		_figure.look_target = _player.global_position + Vector3.UP * Player.EYE_HEIGHT
		_turn_to(_yaw_to(_player.global_position), delta)
		_gesticulate(delta, VillagerPoses.Idle.RELAXED)
		_idle_left = 0.0
		_dress_hands()
		return
	if in_scene:
		_figure.velocity = Vector3.ZERO
		return
	if is_walking():
		_figure.pace = 6.0
		_figure.is_talking = false
		_figure.goal = PersonPose.new()
		_look_around()
		_dress_hands()
		_walk(delta)
		return
	_left -= delta
	_stay(delta)
	if _left <= 0.0:
		_finish_stay()


## Стоит на месте и делает своё дело.
func _stay(delta: float) -> void:
	var activity := _get_activity()
	_figure.pace = 6.0
	match activity:
		VillagerStop.Activity.SIT:
			_figure.goal = VillagerPoses.sit(_time)
		VillagerStop.Activity.HOE:
			_figure.pace = 14.0
			_figure.goal = VillagerPoses.hoe(_time)
		VillagerStop.Activity.SWEEP:
			_figure.pace = 12.0
			_figure.goal = VillagerPoses.sweep(_time)
		VillagerStop.Activity.DRAW_WATER:
			_figure.pace = 12.0
			_figure.goal = VillagerPoses.draw_water(_time)
	var is_busy := activity in [
		VillagerStop.Activity.HOE, VillagerStop.Activity.SWEEP, VillagerStop.Activity.DRAW_WATER
	]
	var yaw := VillageMap.get_yaw(spot)
	_figure.is_talking = false
	if duty == Duty.WORK:
		_hammer(delta)
	elif duty == Duty.SKY:
		_figure.look_target = SKY
		_idle_left -= delta
		if _idle_left <= 0.0:
			_idle_left = randf_range(5.0, 10.0)
			_figure.goal = (
				VillagerPoses.gaze_up(0.012) if randf() < 0.4 else VillagerPoses.rest(_pick_idle())
			)
	elif duty == Duty.RING:
		_figure.look_target = Village.RING_CENTER + Vector3.UP * 1.2
		_cheer(delta)
	elif is_busy:
		_look_around()
	else:
		var neighbor := village.find_neighbor(self, CHAT_DISTANCE)
		if neighbor and activity != VillagerStop.Activity.SIT:
			_chat(neighbor, delta)
			yaw = _yaw_to(neighbor.global_position)
		else:
			_look_around()
			if activity != VillagerStop.Activity.SIT:
				_stand_idle(delta)
	_turn_to(yaw, delta, 4.0)
	_dress_hands()


func is_hammering() -> bool:
	return duty == Duty.WORK and visible and spot == "work" and not is_walking()


func _hammer(_delta: float) -> void:
	_figure.pace = 16.0
	_figure.goal = VillagerPoses.forge(_time)
	_figure.look_target = global_position + _figure.global_basis.z * 0.65 + Vector3.UP * 0.7
	var beat := int(_time / VillagerPoses.FORGE_PERIOD - VillagerPoses.FORGE_HIT)
	if beat != _beat:
		_beat = beat
		# Дух переводит на каждом восьмом ударе.
		if beat % 8 != 0:
			_hammer_sound.pitch_scale = randf_range(1.08, 1.22)
			_hammer_sound.play()
			village.strike_sparks()


## Говорят по очереди: у соседей очередь противоположная.
func _chat(neighbor: Villager, delta: float) -> void:
	var turn := int(village.time / CHAT_TURN) % 2 == 0
	_figure.is_talking = turn == (get_index() < neighbor.get_index())
	_figure.look_target = neighbor.global_position + Vector3.UP * 1.6 * neighbor.data_scale()
	_gesticulate(delta, VillagerPoses.Idle.FRONT if data.look.headwear in FOLDED_HANDS else VillagerPoses.Idle.RELAXED)
	_idle_left = 0.0


func data_scale() -> float:
	return _figure.scale.x


func _stand_idle(delta: float) -> void:
	_figure.pace = 3.5
	_figure.brows = 0.0
	_idle_left -= delta
	if _idle_left > 0.0:
		return
	_idle_left = randf_range(5.0, 10.0)
	_idle = _pick_idle()
	_figure.goal = VillagerPoses.rest(_idle, 0.014 if randf() < 0.5 else -0.014)


func _pick_idle() -> VillagerPoses.Idle:
	return randi_range(0, 3) as VillagerPoses.Idle


func _cheer(delta: float) -> void:
	_idle_left -= delta
	if _idle_left <= 0.0:
		_idle_left = randf_range(1.2, 4.0)
		_gesture = randi_range(0, 3)
	_figure.brows = 0.8
	if _gesture < 2:
		_figure.pace = 12.0
		_figure.goal = VillagerPoses.cheer(_time, _gesture)
	else:
		_figure.pace = 5.0
		_figure.goal = VillagerPoses.rest(_gesture as VillagerPoses.Idle)


func _look_around() -> void:
	var is_near := _player.global_position.distance_to(global_position) < NOTICE_DISTANCE
	var ahead := absf(angle_difference(_figure.rotation.y, _yaw_to(_player.global_position))) < 1.3
	if is_near and ahead and _player.is_visible_in_tree():
		_figure.look_target = _player.global_position + Vector3.UP * Player.EYE_HEIGHT
	else:
		_figure.look_target = Vector3.INF


func _get_routine() -> Array[VillagerStop]:
	return data.outcast_routine if _is_outcast else data.routine


func _get_stop() -> VillagerStop:
	return _get_routine()[_index]


func _get_activity() -> VillagerStop.Activity:
	return _get_stop().activity if duty == Duty.ROUTINE else VillagerStop.Activity.REST


func _finish_stay() -> void:
	match duty:
		Duty.ROUTINE:
			_next_stop()
		Duty.SHOP:
			if spot == "counter":
				if GameState.sell_one():
					village.on_sold(self)
				assign(village.get_duty(self))
			elif village.claim("counter", self):
				travel("counter", 1.3)
			else:
				_left = 1.0
		Duty.PICKUP:
			village.finish_pickup(self)
			assign(village.get_duty(self))


func _next_stop() -> void:
	village.release(self)
	var count := _get_routine().size()
	for i in count:
		_index = (_index + 1) % count
		var stop := _get_stop()
		var target := get_home() if stop.place == "home" else stop.place
		if stop.place != "home" and not village.claim(target, self):
			continue
		_set_present(true)
		_update_prop()
		travel(target, data.speed)
		return
	_left = 3.0


func _on_arrived() -> void:
	_idle_left = 0.0
	if VillageMap.get_house(spot) >= 0:
		_set_present(false)
	match duty:
		Duty.ROUTINE:
			_left = _get_stop().duration * randf_range(0.8, 1.25)
		Duty.SHOP:
			_left = BUY_TIME if spot == "counter" else 0.0
		Duty.PICKUP:
			_left = BUY_TIME
		_:
			_left = INF


## Инструмент несут из дома и обратно домой, корзину — всегда.
func _update_prop() -> void:
	var kind := Prop.NONE
	if data.is_watchman:
		kind = Prop.SPEAR
	elif duty == Duty.WORK:
		kind = Prop.HAMMER
	elif duty == Duty.ROUTINE:
		var stop := _get_stop()
		var before: VillagerStop = _get_routine()[posmod(_index - 1, _get_routine().size())]
		if TOOLS.has(stop.activity):
			kind = TOOLS[stop.activity]
		elif stop.place == "home" and TOOLS.has(before.activity):
			kind = TOOLS[before.activity]
	if kind == Prop.NONE and (data.has_basket or duty in [Duty.SHOP, Duty.PICKUP]) and duty != Duty.RING:
		kind = Prop.BASKET
	if kind == _prop_kind:
		return
	_prop_kind = kind
	if _prop:
		_prop.queue_free()
		_prop = null
	if PROPS.has(kind):
		_prop = PROPS[kind].instantiate()
		_figure.add_child(_prop)


## Руки заняты вещью, поверх любой позы.
func _dress_hands() -> void:
	_figure.arm_swing = 1.0
	var is_working := not is_walking() and TOOLS.has(_get_activity())
	match _prop_kind:
		Prop.HOE, Prop.BROOM:
			if not is_working:
				VillagerPoses.shoulder_tool(_figure.goal)
				_figure.arm_swing = 0.4
		Prop.BUCKET, Prop.BASKET:
			if not is_working:
				VillagerPoses.carry(_figure.goal)
				_figure.arm_swing = 0.35
		Prop.HAMMER:
			_figure.arm_swing = 0.6
		Prop.SPEAR:
			VillagerPoses.hold_spear(_figure.goal)
			_figure.arm_swing = 0.2
	if _lantern and _is_dark:
		VillagerPoses.hold_lantern(_figure.goal)


func _make_marker() -> void:
	_marker.font = MARKER_FONT
	_marker.font_size = 120
	_marker.pixel_size = 0.0026
	_marker.outline_size = 26
	_marker.modulate = Color(1.0, 0.76, 0.32)
	_marker.outline_modulate = Color(0.16, 0.08, 0.03)
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.visibility_range_end = 26.0
	_marker.visible = false
	add_child(_marker)


## «!» — есть просьба, «?» — ждёт то, что у игрока уже с собой.
func _update_marker(delta: float) -> void:
	_marker.position.y = (2.12 + 0.04 * sin(_time * 2.4)) * data_scale() + 0.08
	_marker_left -= delta
	if _marker_left > 0.0:
		return
	_marker_left = 0.25
	var sign := ""
	if Errands.get_delivery(data.name, _player.carried):
		sign = "?"
	elif Errands.get_active_from(data.name) == null and Errands.get_offer(data.name):
		sign = "!"
	_marker.text = sign
	# За главным меню и в чужих сценах игрока нет, и знаки ни к чему.
	_marker.visible = not sign.is_empty() and _player.is_visible_in_tree() and duty != Duty.RING


func _on_errands_changed() -> void:
	_marker_left = 0.0
	var is_outcast := data.welcome_errand != &"" and not Errands.is_done(data.welcome_errand)
	if is_outcast != _is_outcast:
		_is_outcast = is_outcast
		_index = 0
		# Со старого места уходит сразу.
		if duty == Duty.ROUTINE and not spot.is_empty():
			_next_stop()
	var is_new := data.headwear_errand != &"" and Errands.is_done(data.headwear_errand)
	if is_new == _has_new_headwear:
		return
	_has_new_headwear = is_new
	var look: PersonLook = data.look.duplicate()
	if is_new:
		look.headwear = data.new_headwear
	dress(look)


func _after_advance() -> void:
	_update_marker(get_process_delta_time())
	if _lantern and _is_dark:
		_lantern.transform = Transform3D(Basis.IDENTITY, _get_grip(PersonPose.LEFT))
	if _prop == null:
		return
	var grip := _get_grip(PersonPose.RIGHT)
	match _prop_kind:
		Prop.HOE, Prop.BROOM:
			var along := Vector3(0.05, 0.8, -0.6)
			if not is_walking() and TOOLS.has(_get_activity()):
				along = _get_grip(PersonPose.LEFT) - grip
			_prop.transform = Transform3D(_stick_basis(along), grip)
		Prop.BUCKET:
			_prop.position = grip
			if not is_walking() and _get_activity() == VillagerStop.Activity.DRAW_WATER:
				# Пока тянут верёвку, ведро стоит у ног.
				_prop.position = Vector3(-0.42, 0.37, 0.12)
		Prop.BASKET:
			_prop.position = grip
			_prop.rotation.x = -_figure.velocity.length() * 0.05 * sin(_time * 6.0)
		Prop.HAMMER:
			# Рукоять модели вдоль +X, боёк у начала координат и бьёт вдоль +Z.
			var lift := VillagerPoses.get_forge_lift(_time) if is_hammering() else 0.0
			var ahead := Vector3(0.0, 1.1 * lift - 0.12, 1.0 - 0.95 * lift).normalized()
			var face := Vector3.RIGHT.cross(ahead)
			_prop.transform = Transform3D(Basis(-ahead, face.cross(-ahead), face), grip + ahead * 0.27)
		Prop.SPEAR:
			_prop.position = grip


## Середина сжатых пальцев.
func _get_grip(side: int) -> Vector3:
	return _figure.get_hand(side) * Vector3(0.0, -0.095, 0.0)


func _stick_basis(along: Vector3) -> Basis:
	var y := along.normalized()
	var x := y.cross(Vector3.BACK).normalized()
	if y.cross(Vector3.BACK).length() < 0.01:
		x = Vector3.RIGHT
	return Basis(x, y, x.cross(y))
