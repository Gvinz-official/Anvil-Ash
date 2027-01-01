class_name Workpiece
extends Node3D
## Заготовка, которую игрок носит между станциями.
## Хранит состояние изделия и правила нагрева и ковки; эффекты — дело станций.

const SHADER := preload("res://assets/shaders/hot_metal.gdshader")
const HOLE_MESH := preload("res://assets/models/nail_hole.tres")
const HOLE_MATERIAL := preload("res://assets/materials/ash.tres")
const ROOM_TEMPERATURE := 20.0
## Доля разницы температур, теряемая за секунду на воздухе и набираемая в горне.
const AIR_RATE := 0.02
const FORGE_RATE := 0.25
## Дальше от центра зоны удар считается промахом, м.
const HIT_RADIUS := 0.06
const GAIN_PER_HIT := 0.45
## Насколько °C ниже окна ковки металл перестаёт поддаваться.
const COLD_MARGIN := 200.0
const STRESS_PER_COLD_HIT := 0.35
const BURN_PER_SECOND := 0.12
const QUENCH_RATES := {
	MetalData.QuenchMedium.WATER: 0.6,
	MetalData.QuenchMedium.OIL: 0.35,
}
## Ниже этой температуры закалка не происходит, выше — пропадает.
const HARDENING_TEMP := 600.0
## Что даёт каждый уровень улучшений: точность молота, °C к окну закалки, скорость остывания.
const HAMMER_BONUS := 0.1
const BARREL_MARGIN := 15.0
const BARREL_SPEED := 0.25
## До скольких °C держать в бочке и ниже скольких можно испытывать.
const COLD_TEMP := 200.0
const TEST_HITS := 3
const LEGEND_QUALITY := 90.0
const LEGEND_GLOW := Color(0.35, 0.6, 1.0)
## Прочность, которую съедает каждый следующий удар испытания.
const TEST_LOAD := 0.15
const STAGE_WEIGHTS := {
	"forging": 0.5,
	"quenching": 0.3,
	"tempering": 0.2,
	"assembly": 0.3,
}
## Ошибка посадки детали, при которой оценка падает до 0; дальше деталь не встаёт.
const FIT_TOLERANCE := 0.03
## Горячее этого рукоять обгорает, заклёпки отпускает.
const PARTS_BURN_TEMP := 400.0


class StrikeResult:
	var zone := -1
	var accuracy := 0.0
	var heat := 0.0
	var overworked := false
	var cracked := false
	## Этим ударом закончена вся поковка.
	var completed := false


var recipe: CraftRecipe
var temperature: float = ROOM_TEMPERATURE
## Прогресс каждой зоны ковки, 0..1.
var zones: PackedFloat32Array = []
## Напряжение от ударов по холодному металлу; 1 — трещина.
var stress: float = 0.0
## Выгоревший углерод от перегрева, 0..1; 1 — брак.
var burn: float = 0.0
## Лишняя деформация уже готовых зон.
var overwork: float = 0.0
var is_melted: bool = false
var is_cracked: bool = false:
	set(value):
		if value and not is_cracked and is_node_ready():
			_show_crack.call_deferred()
		is_cracked = value
var is_quenched: bool = false
var is_tempered: bool = false
var is_assembled: bool = false
var is_tested: bool = false
var test_hits: int = 0
## Оценка каждого пройденного этапа, 0..100. Ключ — имя этапа.
var stage_scores: Dictionary = {}

var _builder := ForgeMeshBuilder.new()
var _material := ShaderMaterial.new()
var _holes: Array[MeshInstance3D] = []
var _forge_temperature: float = 0.0
var _in_liquid := false
var _liquid_rate: float = 0.0
## Оценка идущей закалки; -1 — металл опустили слишком холодным.
var _pending_quench_score: float = -1.0
var _temper_peak: float = 0.0
var _parts: Array[MeshInstance3D] = []
var _part_scores: PackedFloat32Array = []
var _hit_quality_sum: float = 0.0
var _hit_count: int = 0

@onready var _mesh: MeshInstance3D = $Mesh
@onready var _glow: OmniLight3D = $Glow


## Вызывать до add_child().
func setup(new_recipe: CraftRecipe) -> void:
	recipe = new_recipe
	zones.resize(recipe.hit_zones_count)
	zones.fill(0.0)


func _ready() -> void:
	_material.shader = SHADER
	_rebuild_mesh()
	_update_glow()


func _process(delta: float) -> void:
	advance(delta)


## Пока задан жар горна, заготовка греется от него; 0 — остывает на воздухе.
func set_forge_temperature(value: float) -> void:
	var left_forge := _forge_temperature > 0.0 and value <= 0.0
	_forge_temperature = value
	if left_forge:
		_finish_tempering()


## Погрузить в бочку. Результат фиксируется в end_quench().
func begin_quench(medium: MetalData.QuenchMedium) -> void:
	_in_liquid = true
	_liquid_rate = QUENCH_RATES[medium] * (1.0 + BARREL_SPEED * GameState.get_upgrade(&"barrels"))
	_pending_quench_score = -1.0
	if not recipe.metal_type.is_hardenable or not is_forged() or is_scrap() or temperature < HARDENING_TEMP:
		return
	var metal := recipe.metal_type
	var window := get_quench_window()
	var score := 100.0
	if temperature < window.x:
		score *= inverse_lerp(HARDENING_TEMP, window.x, temperature)
	elif temperature > window.y:
		var excess := (temperature - window.y) / 300.0
		score *= maxf(1.0 - excess, 0.0)
		stress += 0.6 * excess
	if medium != metal.quench_medium:
		score *= 0.6
		# Вода охлаждает масляную сталь слишком резко.
		if medium == MetalData.QuenchMedium.WATER:
			stress += 0.5
	if stress >= 1.0:
		is_cracked = true
		return
	_pending_quench_score = score


func end_quench() -> void:
	_in_liquid = false
	if _pending_quench_score < 0.0 or temperature >= HARDENING_TEMP:
		return
	is_quenched = true
	is_tempered = false
	is_tested = false
	test_hits = 0
	_temper_peak = 0.0
	# Вынули раньше времени — закалилось не до конца.
	var completeness := 1.0
	if temperature > COLD_TEMP:
		completeness = 1.0 - inverse_lerp(COLD_TEMP, HARDENING_TEMP, temperature)
	stage_scores["quenching"] = _pending_quench_score * completeness
	stage_scores.erase("tempering")
	_pending_quench_score = -1.0


func advance(delta: float) -> void:
	var in_forge := _forge_temperature > 0.0
	var target := _forge_temperature if in_forge else ROOM_TEMPERATURE
	var rate := FORGE_RATE if in_forge else AIR_RATE
	if _in_liquid:
		rate = _liquid_rate
	temperature = lerpf(target, temperature, exp(-rate * delta))
	if temperature > PARTS_BURN_TEMP and not _parts.is_empty():
		clear_parts()
	if is_quenched:
		if in_forge:
			_temper_peak = maxf(_temper_peak, temperature)
		if temperature > HARDENING_TEMP:
			_lose_hardening()
	if is_burning():
		burn = minf(burn + BURN_PER_SECOND * delta * (temperature - recipe.get_max_temp()) / 100.0, 1.0)
	if temperature >= recipe.metal_type.melting_temp:
		is_melted = true
	_update_glow()


func is_burning() -> bool:
	return temperature > recipe.get_max_temp()


func is_scrap() -> bool:
	return is_cracked or is_melted or burn >= 1.0


## Заготовку ещё не били и не жгли: это по-прежнему слитки.
func is_untouched() -> bool:
	return get_forge_progress() <= 0.0 and stress <= 0.0 and burn <= 0.0 and not is_scrap()


func is_forged() -> bool:
	return get_forge_progress() >= 1.0


func get_forge_progress() -> float:
	var total := 0.0
	for value in zones:
		total += value
	return total / zones.size()


func is_zone_done(zone: int) -> bool:
	return zones[zone] >= 1.0


## Центр зоны в локальных координатах заготовки.
func get_zone_point(zone: int) -> Vector3:
	return _builder.zone_points[zone]


## Габариты изделия в его координатах.
func get_bounds() -> AABB:
	return _mesh.get_aabb()


## Габариты вместе с деталями сборки.
func get_full_bounds() -> AABB:
	var box := get_bounds()
	for part in _parts:
		box = box.merge(part.transform * part.get_aabb())
	return box


## Ближайшая зона под точкой удара или -1, если это промах.
func find_zone(local_point: Vector3) -> int:
	var best := -1
	var best_distance := HIT_RADIUS
	for i in zones.size():
		var distance := _flat_distance(local_point, get_zone_point(i))
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


## Податливость металла: 1 в окне ковки, 0 — холодный.
func get_forgeability() -> float:
	var low := recipe.get_optimal_temp_min()
	var high := recipe.get_optimal_temp_max()
	if temperature < low:
		return clampf(1.0 - (low - temperature) / COLD_MARGIN, 0.0, 1.0)
	if temperature > high:
		return lerpf(1.0, 0.5, clampf(inverse_lerp(high, recipe.get_max_temp(), temperature), 0.0, 1.0))
	return 1.0


## Удар молотом. power — 0..1, local_point — точка в координатах заготовки.
func strike(local_point: Vector3, power: float) -> StrikeResult:
	var result := StrikeResult.new()
	result.zone = find_zone(local_point)
	result.heat = get_forgeability()
	if result.zone < 0 or is_scrap():
		return result

	clear_parts()
	var was_forged := is_forged()
	var miss := _flat_distance(local_point, get_zone_point(result.zone)) / HIT_RADIUS
	result.accuracy = minf(1.0 - miss + HAMMER_BONUS * GameState.get_upgrade(&"hammer"), 1.0)
	if temperature < recipe.get_optimal_temp_min():
		stress += STRESS_PER_COLD_HIT * power * (1.0 - result.heat)
		if stress >= 1.0:
			is_cracked = true
			result.cracked = true
			return result

	var gain := GAIN_PER_HIT * power * result.heat * lerpf(0.4, 1.0, result.accuracy)
	var value := zones[result.zone] + gain
	# Небольшой перебор прощаем, иначе последний удар невозможно рассчитать.
	if value > 1.1:
		overwork += value - 1.0
		result.overworked = true
	zones[result.zone] = 1.0 if value >= 0.95 else value
	if not was_forged:
		_hit_quality_sum += 0.5 * result.accuracy + 0.5 * result.heat
		_hit_count += 1
	if is_forged():
		result.completed = not was_forged
		_update_scores()
	_rebuild_mesh()
	return result


func get_status() -> String:
	if is_cracked:
		return "Трещина — брак"
	if is_melted:
		return "Металл расплавился — брак"
	if burn >= 1.0:
		return "Металл сгорел — брак"
	var hint := "можно ковать"
	if is_burning():
		hint = "ПЕРЕГРЕВ, металл горит!"
	elif temperature > recipe.get_optimal_temp_max():
		hint = "слишком горячо"
	elif temperature < recipe.get_optimal_temp_min():
		hint = "холодно для ковки"
	var state := "%s, %d °C" % [HeatScale.get_heat_name(temperature), temperature]
	if _in_liquid:
		return "%s — %s" % [state, "остывает" if temperature > COLD_TEMP else "остыло, вынимайте"]
	if is_forged() and not is_burning():
		return "%s — %s" % [state, _get_next_step()]
	return "%s — %s" % [state, hint]


## Вещь ещё предстоит закалить.
func needs_quench() -> bool:
	return recipe.metal_type.is_hardenable and not is_quenched


## Итоговое качество, 0..100. Пропущенный обязательный этап считается за 0.
func get_quality() -> float:
	var total := 0.0
	var weights := 0.0
	for stage: String in STAGE_WEIGHTS:
		if stage == "quenching" and not recipe.metal_type.is_hardenable:
			continue
		if stage == "tempering" and not recipe.needs_tempering:
			continue
		if stage == "assembly" and recipe.assembly_parts.is_empty():
			continue
		total += STAGE_WEIGHTS[stage] * stage_scores.get(stage, 0.0)
		weights += STAGE_WEIGHTS[stage]
	return total / weights


## Запас прочности, 0..1: его съедают скрытые трещины, перегар и хрупкость.
func get_integrity() -> float:
	var brittleness := 0.0
	if recipe.needs_tempering and is_quenched and not is_tempered:
		brittleness = 0.6
	return clampf(1.0 - stress - 0.3 * overwork - 0.5 * burn - brittleness, 0.0, 1.0)


## Температурное окно следующего этапа для шкалы HUD; ноль — шкала не нужна.
func get_target_window() -> Vector2:
	if is_scrap() or _in_liquid:
		return Vector2.ZERO
	if not is_forged():
		return Vector2(recipe.get_optimal_temp_min(), recipe.get_optimal_temp_max())
	if needs_quench():
		return get_quench_window()
	if recipe.needs_tempering and not is_tempered:
		return Vector2(recipe.metal_type.temper_temp_min, recipe.metal_type.temper_temp_max)
	return Vector2.ZERO


## Глубокие бочки прощают небольшую ошибку с жаром.
func get_quench_window() -> Vector2:
	var margin := BARREL_MARGIN * GameState.get_upgrade(&"barrels")
	return Vector2(recipe.metal_type.quench_temp_min - margin, recipe.metal_type.quench_temp_max + margin)


## Этапы изделия с оценками в BBCode: сделанные, текущий, будущие.
func get_stage_summary() -> String:
	var stages := [["forging", "Ковка"]]
	if recipe.metal_type.is_hardenable:
		stages.append(["quenching", "Закалка"])
	if recipe.needs_tempering:
		stages.append(["tempering", "Отпуск"])
	if not recipe.assembly_parts.is_empty():
		stages.append(["assembly", "Сборка"])
	var lines: PackedStringArray = []
	var current_found := is_scrap()
	for stage: Array in stages:
		if stage_scores.has(stage[0]):
			lines.append("[color=#99d973]%s %d%%[/color]" % [stage[1], stage_scores[stage[0]]])
		elif not current_found:
			current_found = true
			lines.append("[color=#ffad4d]%s — сейчас[/color]" % stage[1])
		else:
			lines.append("[color=#a89a86]%s[/color]" % stage[1])
	if is_tested:
		lines.append("[color=#99d973]Испытано, итог %d%%[/color]" % get_quality())
	else:
		var color := "a89a86" if current_found else "ffad4d"
		lines.append("[color=#%s]Испытание[/color]" % color)
	return "\n".join(lines)


## Почему изделие нельзя испытывать; пустая строка — можно.
func get_test_blocker() -> String:
	if is_scrap():
		return "Это брак"
	if not is_forged():
		return "Сначала докуйте изделие"
	if needs_quench():
		return "Сначала закалите: нагрейте и опустите в бочку"
	if temperature > COLD_TEMP:
		return "Слишком горячее для испытания"
	if not recipe.assembly_parts.is_empty() and not is_assembled:
		return "Сначала соберите на верстаке"
	return ""


## Почему изделие нельзя собирать; пустая строка — можно.
func get_assembly_blocker() -> String:
	if is_scrap():
		return "Это брак"
	if recipe.assembly_parts.is_empty():
		return "Сборка не нужна"
	if not is_forged():
		return "Сначала закончите ковку"
	if needs_quench():
		return "Сначала закалите в бочке"
	if recipe.needs_tempering and not is_tempered:
		return "Сначала отпустите в горне"
	if temperature > COLD_TEMP:
		return "Дайте остыть"
	return ""


## Следующая деталь по рецепту или null, если всё собрано.
func get_next_part() -> AssemblyPart:
	if _parts.size() >= recipe.assembly_parts.size():
		return null
	return recipe.assembly_parts[_parts.size()]


## Ставит следующую деталь в точку. Возвращает оценку 0..100 или -1, если не встала.
func place_part(local_point: Vector3) -> float:
	var part := get_next_part()
	var distance := _flat_distance(local_point, part.target)
	if distance > FIT_TOLERANCE:
		return -1.0
	var instance := part.create_instance()
	var spot := Vector2(local_point.x, local_point.z)
	if part.shape == AssemblyPart.Shape.RIVET and part.target.x != 0.0:
		# Заклёпка съезжает вдоль обода, но не висит в воздухе.
		spot = spot.normalized() * Vector2(part.target.x, part.target.z).length()
	instance.position = Vector3(spot.x, part.target.y, spot.y)
	add_child(instance)
	_parts.append(instance)
	var score := 100.0 * (1.0 - distance / FIT_TOLERANCE)
	_part_scores.append(score)
	if get_next_part() == null:
		is_assembled = true
		var total := 0.0
		for value in _part_scores:
			total += value
		stage_scores["assembly"] = total / _part_scores.size()
	return score


func clear_parts() -> void:
	for part in _parts:
		part.queue_free()
	_parts.clear()
	_part_scores.clear()
	is_assembled = false
	is_tested = false
	test_hits = 0
	stage_scores.erase("assembly")


func is_legendary() -> bool:
	return recipe.category == CraftRecipe.Category.LEGENDARY


## Сразу готовое изделие без изъянов; вызывать после setup() и до add_child().
func finish() -> void:
	zones.fill(1.0)
	is_quenched = recipe.metal_type.is_hardenable
	is_tempered = recipe.needs_tempering
	while get_next_part():
		place_part(get_next_part().target)
	is_tested = true


## Удар на тест-стенде. false — изделие не выдержало.
func test_hit() -> bool:
	test_hits += 1
	if not is_tested and get_integrity() < TEST_LOAD * mini(test_hits, TEST_HITS):
		is_cracked = true
		return false
	# Легендарный клинок признаёт только почти безупречную работу.
	if test_hits >= TEST_HITS and (not is_legendary() or get_quality() >= LEGEND_QUALITY):
		is_tested = true
	return true


func _get_next_step() -> String:
	var metal := recipe.metal_type
	if needs_quench():
		return "ковка %d%%. Закалить с %d–%d °C в %s" % [
			stage_scores["forging"], get_quench_window().x, get_quench_window().y,
			"воде" if metal.quench_medium == MetalData.QuenchMedium.WATER else "масле",
		]
	if temperature > COLD_TEMP and not metal.is_hardenable:
		return "ковка %d%%. Железо не калят, остудите в бочке или на воздухе" % stage_scores["forging"]
	if recipe.needs_tempering and not is_tempered:
		var tint := ""
		if _temper_peak >= recipe.metal_type.temper_temp_min:
			tint = ", цвет %s" % HeatScale.get_temper_name(_temper_peak)
		return "закалка %d%%. Отпустить в горне: %d–%d °C%s" % [
			stage_scores["quenching"], metal.temper_temp_min, metal.temper_temp_max, tint
		]
	if not recipe.assembly_parts.is_empty() and not is_assembled:
		return "соберите на верстаке: деталей %d из %d" % [_parts.size(), recipe.assembly_parts.size()]
	if not is_tested:
		return "готово, проверьте на тест-стенде"
	if is_legendary():
		return "руны горят, клинку место на крюках у стены"
	return "проверено, качество %d%%" % get_quality()


func _finish_tempering() -> void:
	if not is_quenched or not recipe.needs_tempering or _temper_peak < recipe.metal_type.temper_temp_min:
		return
	is_tempered = true
	# Перегрев при отпуске съедает твёрдость.
	stage_scores["tempering"] = 100.0 * clampf(
		1.0 - inverse_lerp(recipe.metal_type.temper_temp_max, HARDENING_TEMP, _temper_peak), 0.0, 1.0
	)


func _lose_hardening() -> void:
	is_quenched = false
	is_tempered = false
	is_tested = false
	test_hits = 0
	_temper_peak = 0.0
	stage_scores.erase("quenching")
	stage_scores.erase("tempering")


func _update_scores() -> void:
	var average := _hit_quality_sum / _hit_count
	stage_scores["forging"] = clampf(
		100.0 * average - 25.0 * overwork - 30.0 * stress - 50.0 * burn, 0.0, 100.0
	)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _rebuild_mesh() -> void:
	_mesh.mesh = _builder.build(recipe.shape, zones)
	_mesh.material_override = _material
	_show_nail_holes()


## Лопнувшее изделие лежит кусками, которые едва держатся вместе; мелкий осколок отлетает.
func _show_crack() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pieces := Fracture.shatter(_mesh.mesh, 6, rng)
	if pieces.size() < 2:
		return
	pieces.sort_custom(func(a: Fracture.Piece, b: Fracture.Piece) -> bool: return a.volume > b.volume)
	if pieces.size() > 3 and is_inside_tree():
		var chips: Array[Fracture.Piece] = [pieces.pop_back()]
		Debris.burst(_get_debris_parent(), chips, _mesh.global_transform, _material.duplicate(), global_position, 1.6)
	var tool := SurfaceTool.new()
	for piece in pieces:
		var turn := Basis.from_euler(Vector3(0.0, randfn(0.0, 0.05), 0.0))
		tool.append_from(piece.mesh, 0, Transform3D(turn, piece.center + piece.center * Vector3(0.05, 0, 0.05)))
	_mesh.mesh = tool.commit()


## Брак разлетается на куски, когда его выбрасывают.
func burst() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pieces := Fracture.shatter(_builder.build(recipe.shape, zones), 9, rng)
	Debris.burst(_get_debris_parent(), pieces, _mesh.global_transform, _material.duplicate(), global_position, 1.8)


func _get_debris_parent() -> Node:
	return get_tree().get_first_node_in_group("forge_world")


func _show_nail_holes() -> void:
	for hole in _holes:
		hole.queue_free()
	_holes.clear()
	if not is_forged():
		return
	for point in _builder.hole_points:
		var hole := MeshInstance3D.new()
		hole.mesh = HOLE_MESH
		hole.material_override = HOLE_MATERIAL
		hole.position = point
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh.add_child(hole)
		_holes.append(hole)


func _update_glow() -> void:
	var glow := HeatScale.get_glow(temperature)
	var heat_color := HeatScale.get_color(temperature)
	var color := recipe.metal_type.base_color
	var is_awake := is_legendary() and is_tested
	if is_quenched and recipe.needs_tempering and _temper_peak > 0.0 and not is_awake:
		color = HeatScale.get_temper_color(_temper_peak)
	# Раскалённый металл светит сам и почти не отражает чужой свет.
	_material.set_shader_parameter("albedo", color.darkened(minf(glow * 1.6, 0.9)))
	_material.set_shader_parameter("emission", heat_color)
	_material.set_shader_parameter("emission_energy", 0.8 + glow * 0.45)
	_glow.visible = glow > 0.0
	_glow.light_color = heat_color
	_glow.light_energy = glow * 0.4
	if glow <= 0.0 and is_awake:
		_glow.visible = true
		_glow.light_color = LEGEND_GLOW
		_glow.light_energy = 0.8
