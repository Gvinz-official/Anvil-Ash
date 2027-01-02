class_name Workpiece
extends Node3D
## Заготовка, которую игрок носит между станциями.
## Хранит состояние изделия и правила нагрева и ковки; эффекты — дело станций.

const SHADER := preload("res://assets/shaders/hot_metal.gdshader")
const HOLE_MESH := preload("res://assets/models/nail_hole.tres")
const ENGRAVING_MAP := preload("res://assets/textures/engraving.png")
const MARK_MAP := preload("res://assets/textures/marks.png")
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
	"polishing": 0.2,
	"assembly": 0.3,
}
## Сколько процентов прибавляет полировка там, где она не обязательна.
const POLISH_BONUS := 6.0
## На столько участков вдоль длины делится полировка.
const POLISH_SPOTS := 8
## С этого качества вещь выглядит безупречно, ниже CROOKED_QUALITY — откровенно кривой.
const PERFECT_QUALITY := 90.0
const CROOKED_QUALITY := 50.0
const CROOKED_FLAW := 0.55
## Насколько криво сидит плохо поставленная деталь, градусы.
const PART_TILT := 16.0
## Для рукояти и древка: доля наклона и доля промаха, которую видно.
const SHAFT_TILT := 0.4
const SHAFT_SLIP := 0.25
## Что переживает сохранение (см. get_state).
const STATE_KEYS: Array[String] = [
	"temperature", "zones", "stress", "burn", "overwork", "is_melted", "is_cracked", "is_quenched",
	"is_tempered", "is_tested", "test_hits", "stage_scores", "style", "polish", "overgrind",
	"engraving_progress", "engraving_quality", "_temper_peak", "_hit_quality_sum", "_hit_count", "_seed",
]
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
	var technique := CraftRecipe.Technique.SHAPE
	## Насколько сила удара подошла приёму, 0..1.
	var power_fit := 1.0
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
## Выбор из эскиза: ключ Design -> номер варианта; &"engraving" -> номер узора, 0 — без него.
var style: Dictionary = {}
## Сколько отполировано на каждом участке, 0..1.
var polish: PackedFloat32Array = []
## Снятый с готовых мест лишний металл.
var overgrind: float = 0.0
var engraving_progress: float = 0.0
var engraving_quality: float = 1.0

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
## Куда деталь ставили; видимое место у древка отличается.
var _part_places := PackedVector3Array()
var _hit_quality_sum: float = 0.0
var _hit_count: int = 0
var _seed: float = randf()
## Качество вещи с витрины: её никто не ковал по этапам; -1 — обычная.
var _look_quality := -1.0
## Состояние из сохранения, которое применят при появлении в мире.
var _saved_parts: Array = []

@onready var _mesh: MeshInstance3D = $Mesh
@onready var _glow: OmniLight3D = $Glow


## Вызывать до add_child().
func setup(new_recipe: CraftRecipe) -> void:
	recipe = new_recipe
	zones.resize(recipe.hit_zones_count)
	zones.fill(0.0)
	polish.resize(POLISH_SPOTS)
	polish.fill(0.0)


func get_shape() -> ForgeShape:
	if style.has(Design.FORM) and style[Design.FORM] < recipe.forms.size():
		return recipe.forms[style[Design.FORM]]
	return recipe.shape


func _ready() -> void:
	_material.shader = SHADER
	_material.set_shader_parameter("engraving_map", ENGRAVING_MAP)
	_material.set_shader_parameter("mark_map", MARK_MAP)
	_material.set_shader_parameter("engraving_range", recipe.engrave_range)
	_material.set_shader_parameter("mark_at", recipe.mark_at)
	_material.set_shader_parameter("mark_size", recipe.mark_size)
	for saved: Array in _saved_parts:
		# Форму вещи могли поправить после сохранения: деталь встаёт туда, где её место теперь.
		var place: Vector3 = saved[0]
		var target := get_next_part().target
		if _flat_distance(place, target) > FIT_TOLERANCE * recipe.work_scale:
			place = target
		_attach_part(place, saved[1])
	is_assembled = get_next_part() == null and not _parts.is_empty()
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
	_clear_finish()
	_refresh_look()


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


## Осевая линия верхней поверхности: по ней режут узор и ведут вещь по кругу.
func get_surface_line() -> PackedVector3Array:
	return _builder.line


## Точка осевой линии, u — доля длины.
func get_line_point(u: float) -> Vector3:
	var x := clampf(u, 0.0, 1.0) * ForgeMeshBuilder.SEGMENTS
	var i := mini(int(x), ForgeMeshBuilder.SEGMENTS - 1)
	return _builder.line[i].lerp(_builder.line[i + 1], x - i)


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
	var best_distance := HIT_RADIUS * recipe.work_scale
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
	_clear_finish()
	var was_forged := is_forged()
	result.technique = recipe.get_technique(result.zone)
	result.power_fit = get_power_fit(result.technique, power)
	if result.technique == CraftRecipe.Technique.WELD:
		result.heat *= get_weld_heat()
	var miss := _flat_distance(local_point, get_zone_point(result.zone)) / (HIT_RADIUS * recipe.work_scale)
	result.accuracy = minf(1.0 - miss + HAMMER_BONUS * GameState.get_upgrade(&"hammer"), 1.0)
	if temperature < recipe.get_optimal_temp_min():
		stress += STRESS_PER_COLD_HIT * power * (1.0 - result.heat)
		if stress >= 1.0:
			is_cracked = true
			result.cracked = true
			return result

	var gain := GAIN_PER_HIT * power * result.heat * lerpf(0.4, 1.0, result.accuracy)
	var is_special := result.technique != CraftRecipe.Technique.SHAPE
	if is_special:
		gain = GAIN_PER_HIT * result.heat * lerpf(0.4, 1.0, result.accuracy) * lerpf(0.3, 1.0, result.power_fit)
	var value := zones[result.zone] + gain
	# Небольшой перебор прощаем, иначе последний удар невозможно рассчитать.
	if value > 1.1 and (not is_special or is_zone_done(result.zone)):
		overwork += value - 1.0
		result.overworked = true
	zones[result.zone] = 1.0 if value >= 0.95 else value
	if not was_forged:
		if is_special:
			_hit_quality_sum += 0.4 * result.accuracy + 0.3 * result.heat + 0.3 * result.power_fit
		else:
			_hit_quality_sum += 0.5 * result.accuracy + 0.5 * result.heat
		_hit_count += 1
	if is_forged():
		result.completed = not was_forged
		_update_scores()
	_rebuild_mesh()
	return result


## Подходит ли сила удара приёму: 1 внутри окна, дальше падает.
static func get_power_fit(technique: CraftRecipe.Technique, power: float) -> float:
	var window := CraftRecipe.POWER_WINDOWS[technique]
	var outside := maxf(window.x - power, power - window.y)
	return clampf(1.0 - outside / 0.3, 0.0, 1.0)


## Схватится ли шов при таком жаре: 1 — сваривается намертво.
func get_weld_heat() -> float:
	return clampf(inverse_lerp(recipe.get_weld_temp() - 120.0, recipe.get_weld_temp(), temperature), 0.0, 1.0)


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
	if _look_quality >= 0.0:
		return _look_quality
	for stage: String in STAGE_WEIGHTS:
		if stage == "quenching" and not recipe.metal_type.is_hardenable:
			continue
		if stage == "tempering" and not recipe.needs_tempering:
			continue
		if stage == "polishing" and not recipe.needs_polish:
			continue
		if stage == "assembly" and recipe.assembly_parts.is_empty():
			continue
		total += STAGE_WEIGHTS[stage] * stage_scores.get(stage, 0.0)
		weights += STAGE_WEIGHTS[stage]
	var quality := total / weights
	if not recipe.needs_polish:
		quality = minf(quality + POLISH_BONUS * stage_scores.get("polishing", 0.0) / 100.0, 100.0)
	return quality


## Качество уже сделанной части работы: по нему вещь выглядит ровной или кривой.
func get_look_quality() -> float:
	if _look_quality >= 0.0:
		return _look_quality
	if stage_scores.is_empty():
		return 100.0 * _hit_quality_sum / _hit_count if _hit_count else 100.0
	var total := 0.0
	var weights := 0.0
	for stage: String in stage_scores:
		if stage == "polishing" and not recipe.needs_polish:
			continue
		total += STAGE_WEIGHTS[stage] * stage_scores[stage]
		weights += STAGE_WEIGHTS[stage]
	var bonus: float = 0.0 if recipe.needs_polish else POLISH_BONUS * stage_scores.get("polishing", 0.0) / 100.0
	return total / weights + bonus if weights > 0.0 else 100.0


## Изъяны формы и поверхности, 0..1.
static func get_flaw(quality: float) -> float:
	if quality >= PERFECT_QUALITY:
		return 0.0
	if quality >= CROOKED_QUALITY:
		return CROOKED_FLAW * pow(inverse_lerp(PERFECT_QUALITY, CROOKED_QUALITY, quality), 1.3)
	return lerpf(1.0, CROOKED_FLAW, clampf(inverse_lerp(15.0, CROOKED_QUALITY, quality), 0.0, 1.0))


## Как вещь выглядит, словами.
func get_look_name() -> String:
	var quality := get_look_quality()
	if quality >= PERFECT_QUALITY:
		return "безупречная работа"
	if quality >= 75.0:
		return "добротная работа"
	return "простая работа" if quality >= CROOKED_QUALITY else "кривая работа"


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
	if recipe.needs_polish:
		stages.append(["polishing", "Полировка"])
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
	if not recipe.needs_polish and is_forged():
		if stage_scores.has("polishing"):
			lines.append("[color=#99d973]Полировка +%d%%[/color]" % (POLISH_BONUS * stage_scores["polishing"] / 100.0))
		else:
			lines.append("[color=#a89a86]Полировка по желанию[/color]")
	if get_engraving() > 0 and is_forged():
		if is_engraved():
			lines.append("[color=#99d973]Узор %d%%[/color]" % (engraving_quality * 100.0))
		else:
			lines.append("[color=#a89a86]Узор: %s[/color]" % Design.ENGRAVINGS[get_engraving()])
	if recipe.is_jewelry():
		if is_tested:
			lines.append("[color=#99d973]Готово, итог %d%%[/color]" % get_quality())
		return "\n".join(lines)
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
	if recipe.is_jewelry():
		return "Украшение не бьют, его оценивают на глаз"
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
	if recipe.needs_polish and not stage_scores.has("polishing"):
		return "Сначала отполируйте на круге"
	if temperature > COLD_TEMP:
		return "Дайте остыть"
	return ""


## Почему изделие нельзя полировать; пустая строка — можно.
func get_polish_blocker() -> String:
	if is_scrap():
		return "Это брак"
	if not is_forged():
		return "Сначала закончите ковку"
	if needs_quench():
		return "Сначала закалите в бочке"
	if recipe.needs_tempering and not is_tempered:
		return "Сначала отпустите в горне"
	if temperature > COLD_TEMP:
		return "Дайте остыть"
	if stage_scores.has("polishing"):
		return "Отполировано"
	return ""


## Круг снимает металл в точке u (0..1 вдоль длины). Возвращает true, если место уже блестит.
func grind(u: float, amount: float) -> bool:
	var spot := clampi(int(u * POLISH_SPOTS), 0, POLISH_SPOTS - 1)
	var was_done := polish[spot] >= 1.0
	if was_done:
		overgrind += amount
	polish[spot] = minf(polish[spot] + amount, 1.0)
	# Соседей круг тоже задевает, но не доводит до блеска.
	for near: int in [spot - 1, spot + 1]:
		if near >= 0 and near < POLISH_SPOTS and polish[near] < 0.5:
			polish[near] = minf(polish[near] + amount * 0.2, 0.5)
	_apply_polish()
	if get_polish_progress() >= 1.0:
		stage_scores["polishing"] = clampf(100.0 - 22.0 * overgrind, 20.0, 100.0)
		_refresh_look()
		_check_jewel()
	return was_done


func get_polish_progress() -> float:
	var total := 0.0
	for value in polish:
		total += value
	return total / POLISH_SPOTS


func get_engraving() -> int:
	return style.get(&"engraving", 0)


func is_engraved() -> bool:
	return engraving_progress >= 1.0


## Почему нельзя резать узор; пустая строка — можно.
func get_engraving_blocker() -> String:
	if get_engraving() == 0 or is_engraved():
		return "Узора нет"
	return get_assembly_blocker() if recipe.assembly_parts else get_polish_blocker().replace("Отполировано", "")


## Резец прошёл до доли progress; error — насколько он ушёл от линии, 0..1.
func engrave(progress: float, error: float) -> void:
	var step := progress - engraving_progress
	if step <= 0.0:
		return
	engraving_quality = (engraving_quality * engraving_progress + (1.0 - error) * step) / progress
	engraving_progress = 1.0 if progress >= 0.99 else progress
	_apply_look()


func _clear_finish() -> void:
	if engraving_progress <= 0.0 and get_polish_progress() <= 0.0:
		return
	polish.fill(0.0)
	overgrind = 0.0
	engraving_progress = 0.0
	engraving_quality = 1.0
	stage_scores.erase("polishing")
	_apply_polish()
	_apply_look()


## Украшение готово, как только пройдены все этапы: на стенде его не бьют.
func _check_jewel() -> void:
	if recipe.is_jewelry() and stage_scores.has("polishing") and (is_assembled or recipe.assembly_parts.is_empty()):
		is_tested = true
		_apply_look()


## Следующая деталь по рецепту или null, если всё собрано.
func get_next_part() -> AssemblyPart:
	if _parts.size() >= recipe.assembly_parts.size():
		return null
	return recipe.assembly_parts[_parts.size()]


## Ставит следующую деталь в точку. Возвращает оценку 0..100 или -1, если не встала.
func place_part(local_point: Vector3) -> float:
	var part := get_next_part()
	var distance := _flat_distance(local_point, part.target)
	var tolerance := FIT_TOLERANCE * recipe.work_scale
	if distance > tolerance:
		return -1.0
	var spot := Vector2(local_point.x, local_point.z)
	if part.shape == AssemblyPart.Shape.RIVET and part.target.x != 0.0:
		# Заклёпка съезжает вдоль обода, но не висит в воздухе.
		spot = spot.normalized() * Vector2(part.target.x, part.target.z).length()
	var score := 100.0 * (1.0 - distance / tolerance)
	_attach_part(Vector3(spot.x, part.target.y, spot.y), score)
	if get_next_part() == null:
		is_assembled = true
		var total := 0.0
		for value in _part_scores:
			total += value
		stage_scores["assembly"] = total / _part_scores.size()
		_refresh_look()
		_check_jewel()
	return score


## Плохо посаженная деталь ещё и сидит косо, но древко и рукоять всегда на хвостовике:
## они поворачиваются вокруг стыка и съезжают лишь чуть-чуть.
func _attach_part(place: Vector3, score: float) -> void:
	var part := get_next_part()
	var instance := part.create_instance(style)
	var tilt := deg_to_rad(PART_TILT) * (1.0 - score / 100.0) * (1.0 if _parts.size() % 2 == 0 else -1.0)
	if part.is_shaft():
		tilt *= SHAFT_TILT
	var lean := Basis.from_euler(Vector3(tilt * 0.4, tilt, 0.0))
	instance.basis = lean * instance.basis
	instance.position = place
	if part.is_shaft():
		var joint := part.get_joint()
		instance.position = joint + lean * (part.target - joint) + (place - part.target) * SHAFT_SLIP
	add_child(instance)
	_parts.append(instance)
	_part_places.append(place)
	_part_scores.append(score)


func clear_parts() -> void:
	for part in _parts:
		part.queue_free()
	_parts.clear()
	_part_places.clear()
	_part_scores.clear()
	is_assembled = false
	is_tested = false
	test_hits = 0
	stage_scores.erase("assembly")
	_apply_look()


func is_legendary() -> bool:
	return recipe.category == CraftRecipe.Category.LEGENDARY


## Всё, что нужно, чтобы вернуться к начатой работе.
func get_state() -> Dictionary:
	var state := {}
	for key in STATE_KEYS:
		state[key] = get(key)
	var parts := []
	for i in _parts.size():
		parts.append([_part_places[i], _part_scores[i]])
	state["parts"] = parts
	return state.duplicate(true)


## Вызывать после setup() и до add_child().
func set_state(state: Dictionary) -> void:
	for key in STATE_KEYS:
		if state.has(key):
			set(key, state[key])
	_saved_parts = state.get("parts", [])


## Сразу готовое изделие; вызывать после setup() и до add_child().
func finish(quality := 100.0) -> void:
	_look_quality = quality
	_seed = randf()
	polish.fill(1.0 if quality >= PERFECT_QUALITY else 0.0)
	zones.fill(1.0)
	is_quenched = recipe.metal_type.is_hardenable
	is_tempered = recipe.needs_tempering
	while get_next_part():
		place_part(get_next_part().target)
	is_tested = true
	if is_node_ready():
		_rebuild_mesh()
		_refresh_look()


## Удар на тест-стенде. false — изделие не выдержало.
func test_hit() -> bool:
	test_hits += 1
	if not is_tested and get_integrity() < TEST_LOAD * mini(test_hits, TEST_HITS):
		is_cracked = true
		return false
	# Легендарный клинок признаёт только почти безупречную работу.
	if test_hits >= TEST_HITS and (not is_legendary() or get_quality() >= LEGEND_QUALITY):
		is_tested = true
		_apply_look()
	return true


func _get_next_step() -> String:
	var metal := recipe.metal_type
	if needs_quench():
		return "ковка %d%%. Закалить с %d–%d °C в %s" % [
			stage_scores["forging"], get_quench_window().x, get_quench_window().y,
			"воде" if metal.quench_medium == MetalData.QuenchMedium.WATER else "масле",
		]
	if temperature > COLD_TEMP and not metal.is_hardenable:
		return "ковка %d%%. Такой металл не калят, остудите в бочке или на воздухе" % stage_scores["forging"]
	if recipe.needs_tempering and not is_tempered:
		var tint := ""
		if _temper_peak >= recipe.metal_type.temper_temp_min:
			tint = ", цвет %s" % HeatScale.get_temper_name(_temper_peak)
		return "закалка %d%%. Отпустить в горне: %d–%d °C%s" % [
			stage_scores["quenching"], metal.temper_temp_min, metal.temper_temp_max, tint
		]
	if not recipe.assembly_parts.is_empty() and not is_assembled:
		if recipe.needs_polish and not stage_scores.has("polishing"):
			return "отполируйте на точильном круге"
		return "соберите на верстаке: деталей %d из %d" % [_parts.size(), recipe.assembly_parts.size()]
	if recipe.is_jewelry():
		return "%s, качество %d%%" % [get_look_name(), get_quality()] if is_tested else "отполируйте на точильном круге"
	if not is_tested:
		return "готово, проверьте на тест-стенде"
	if is_legendary():
		return "руны горят, клинку место на крюках у стены"
	return "проверено, %s, качество %d%%" % [get_look_name(), get_quality()]


func _finish_tempering() -> void:
	if not is_quenched or not recipe.needs_tempering or _temper_peak < recipe.metal_type.temper_temp_min:
		return
	is_tempered = true
	# Перегрев при отпуске съедает твёрдость.
	stage_scores["tempering"] = 100.0 * clampf(
		1.0 - inverse_lerp(recipe.metal_type.temper_temp_max, HARDENING_TEMP, _temper_peak), 0.0, 1.0
	)
	_refresh_look()


func _lose_hardening() -> void:
	is_quenched = false
	is_tempered = false
	is_tested = false
	test_hits = 0
	_temper_peak = 0.0
	_clear_finish()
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
	_builder.flaw = get_flaw(get_look_quality())
	_builder.flaw_seed = _seed
	_builder.techniques = recipe.techniques
	_mesh.mesh = _builder.build(get_shape(), zones)
	_mesh.material_override = _material
	_show_holes()
	_apply_polish()
	_apply_look()


## Качество изменилось — вещь стала ровнее или кривее.
func _refresh_look() -> void:
	if is_node_ready() and not is_cracked and absf(get_flaw(get_look_quality()) - _builder.flaw) > 0.01:
		_rebuild_mesh()
	_apply_look()


func _apply_polish() -> void:
	_material.set_shader_parameter("polish", polish)


func _apply_look() -> void:
	var shape := get_shape()
	_material.set_shader_parameter("flaw", _builder.flaw)
	_material.set_shader_parameter("is_mail", shape.is_mail)
	_material.set_shader_parameter("surface_size", Vector2(shape.end_size.x, shape.end_size.z))
	_material.set_shader_parameter("engraving", get_engraving() - 1)
	_material.set_shader_parameter("engraving_progress", engraving_progress)
	_material.set_shader_parameter("engraving_quality", engraving_quality)
	# Клеймо ставят только на проверенную работу.
	_material.set_shader_parameter("mark", GameState.emblem if is_tested and not shape.is_mail else -1)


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
	var pieces := Fracture.shatter(_builder.build(get_shape(), zones), 9, rng)
	Debris.burst(_get_debris_parent(), pieces, _mesh.global_transform, _material.duplicate(), global_position, 1.8)


func _get_debris_parent() -> Node:
	return get_tree().get_first_node_in_group("forge_world")


func _show_holes() -> void:
	for hole in _holes:
		hole.queue_free()
	_holes.clear()
	for i in zones.size():
		if recipe.get_technique(i) == CraftRecipe.Technique.PUNCH and is_zone_done(i):
			_add_hole(get_zone_point(i), recipe.punch_size)
	if is_forged():
		for point in _builder.hole_points:
			_add_hole(point, 0.0)


## size 0 — отверстие под гвоздь как есть.
func _add_hole(point: Vector3, size: float) -> void:
	var hole := MeshInstance3D.new()
	hole.mesh = HOLE_MESH
	hole.material_override = HOLE_MATERIAL
	hole.position = point
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if size > 0.0:
		var width := HOLE_MESH.get_aabb().size.x
		hole.scale = Vector3(size / width, 1.0, size / width)
	_mesh.add_child(hole)
	_holes.append(hole)


func _update_glow() -> void:
	var glow := HeatScale.get_glow(temperature)
	var heat_color := HeatScale.get_color(temperature)
	var color := recipe.metal_type.base_color
	var is_awake := is_legendary() and is_tested
	if is_quenched and recipe.needs_tempering and _temper_peak > 0.0 and not is_awake:
		# Полировка снимает цвета побежалости.
		color = HeatScale.get_temper_color(_temper_peak).lerp(color, get_polish_progress())
	# Раскалённый металл светит сам и почти не отражает чужой свет.
	_material.set_shader_parameter("albedo", color.darkened(minf(glow * 1.6, 0.9)))
	_material.set_shader_parameter("emission", heat_color)
	_material.set_shader_parameter("emission_energy", 0.8 + glow * 0.45)
	_glow.visible = glow > 0.0
	_glow.light_color = heat_color
	# Мелочь рассматривают вплотную, там тот же свет заливал бы всё красным.
	_glow.light_energy = glow * 0.4 * lerpf(0.1, 1.0, recipe.work_scale)
	if glow <= 0.0 and is_awake:
		_glow.visible = true
		_glow.light_color = LEGEND_GLOW
		_glow.light_energy = 0.8
