class_name TestStand
extends Station
## Тест-стенд: оружием игрок бьёт по манекену сам, остальное кладёт на колоду
## и испытывает молотом. Три выдержанных удара — изделие проверено.
## Отсюда же с испытанным оружием или доспехом выходят на боевую проверку.

## Молот ждёт над вещью, перед ударом взлетает выше и откидывается.
const HAMMER_REST := 0.1
const HAMMER_RAISED := 0.3
const RAISE_TILT := 0.6
## Где у молота кончается рукав и откуда растёт плечо игрока, м.
const SLEEVE_END := Vector3(0.58, 0.17, 0.39)
const SHOULDER := Vector3(0.32, 1.25, 0.1)
const RING := preload("res://assets/audio/test_ring.wav")
const THUD := preload("res://assets/audio/hammer_cold.wav")

var _feedback := ""
var _swing: Tween
## Кто стоит у стенда и держит молот.
var _smith: Player

@onready var _hammer: Node3D = $Hammer
@onready var _sleeve: MeshInstance3D = $Sleeve
@onready var _dummy: Node3D = $Dummy
@onready var _sound: AudioStreamPlayer3D = $HitSound


func _process(_delta: float) -> void:
	_hammer.visible = workpiece != null and _smith != null
	_sleeve.visible = _hammer.visible
	if _hammer.visible:
		_hold_hammer()


func interact(player: Player) -> void:
	if _is_busy():
		return
	if _is_ready_for_bout(player):
		_feedback = _get_bout_blocker()
		if _feedback:
			return
		get_tree().call_group("forge_world", "start_bout", player.carried)
		return
	if _holds_weapon(player):
		return
	_feedback = ""
	super(player)
	_hammer.rotation.z = 0.0
	if workpiece:
		_hammer.position = _get_hit_point() + Vector3.UP * HAMMER_REST


func get_prompt(player: Player) -> String:
	if _is_ready_for_bout(player):
		return _get_bout_blocker() if _get_bout_blocker() else "[E] Боевая проверка: откроет партию"
	if _holds_weapon(player):
		return "[ЛКМ] Ударить по манекену"
	if workpiece:
		return "[ЛКМ] Испытать молотом   [E] Забрать"
	return super(player)


func get_status() -> String:
	var item_status := super()
	return "%s\n%s" % [_feedback, item_status] if item_status else _feedback


func while_targeted(player: Player, _delta: float) -> void:
	_smith = player
	if Input.is_action_just_pressed("strike"):
		test(player)


func on_target_lost() -> void:
	if not _is_busy():
		_feedback = ""
		_smith = null


func test(player: Player) -> void:
	var item := player.carried if _holds_weapon(player) else workpiece
	if item == null or _is_busy():
		return
	var blocker := item.get_test_blocker()
	if blocker:
		_feedback = blocker
		return
	if item == workpiece:
		var hit_position := _get_hit_point()
		_swing = create_tween()
		_swing.tween_property(_hammer, "position", hit_position + Vector3.UP * HAMMER_RAISED, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		_swing.parallel().tween_property(_hammer, "rotation:z", -RAISE_TILT, 0.16)
		_swing.tween_property(_hammer, "position", hit_position, 0.08).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		_swing.parallel().tween_property(_hammer, "rotation:z", 0.0, 0.08)
		_swing.tween_callback(_impact.bind(player))
		_swing.tween_property(_hammer, "position", hit_position + Vector3.UP * HAMMER_REST, 0.2)
	else:
		_swing = player.thrust_carried(_impact.bind(player))


## Бьют по самому металлу: посередине подковы пусто.
func _get_hit_point() -> Vector3:
	return to_local(workpiece.to_global(workpiece.get_zone_point(workpiece.zones.size() / 2)))


## Рука тянется к молоту от плеча игрока, где бы он ни стоял.
func _hold_hammer() -> void:
	var shoulder := to_local(_smith.to_global(SHOULDER))
	var away := shoulder - _hammer.position
	_hammer.rotation.y = atan2(SLEEVE_END.z, SLEEVE_END.x) - atan2(away.z, away.x)
	var cuff := _hammer.transform * SLEEVE_END
	var along := shoulder - cuff
	_sleeve.position = (cuff + shoulder) * 0.5
	_sleeve.basis = Basis(Quaternion(Vector3.UP, along.normalized())) * Basis.from_scale(Vector3(1.0, along.length(), 1.0))


func _impact(player: Player) -> void:
	var item := workpiece if workpiece else player.carried
	if item == null:
		return
	var was_tested := item.is_tested
	var held := item.test_hit()
	if not held:
		_feedback = "Изделие лопнуло!"
	elif item.is_tested and item.is_legendary():
		_feedback = "Руны вспыхнули!"
	elif item.test_hits >= Workpiece.TEST_HITS and not item.is_tested:
		_feedback = "Руны молчат: качество %d%%, нужно %d%%. Перекуйте клинок" % [
			item.get_quality(), Workpiece.LEGEND_QUALITY
		]
	elif item.is_tested:
		_feedback = "Испытание пройдено!"
		if not was_tested:
			GameState.certify(item.recipe, item.get_quality())
	else:
		_feedback = "Держит: удар %d из %d" % [item.test_hits, Workpiece.TEST_HITS]
	# Чистый звон — изделие цело, глухой звук выдаёт скрытые дефекты.
	_sound.stream = RING if held and item.get_integrity() > 0.7 else THUD
	_sound.play()
	player.shake(0.012)
	if item != workpiece:
		var wobble := create_tween()
		wobble.tween_property(_dummy, "rotation:x", 0.16, 0.06)
		wobble.tween_property(_dummy, "rotation:x", 0.0, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(
			Tween.EASE_OUT
		)


func _is_ready_for_bout(player: Player) -> bool:
	var item := player.carried
	return (
		item != null and workpiece == null and item.is_tested
		and GameState.needs_bout(item.recipe, item.get_quality())
	)


## Стража и зрители приходят, только когда деревня на улице.
func _get_bout_blocker() -> String:
	if Clock.is_night():
		return "Боевая проверка только днём: стража спит"
	if not Errands.is_street_busy:
		return "Сейчас страже не до учебных боёв"
	return ""


func _holds_weapon(player: Player) -> bool:
	if player.carried == null:
		return false
	var category := player.carried.recipe.category
	return category in [CraftRecipe.Category.WEAPON, CraftRecipe.Category.LEGENDARY]


func _is_busy() -> bool:
	return _swing != null and _swing.is_running()
