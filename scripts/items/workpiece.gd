class_name Workpiece
extends Node3D
## Заготовка, которую игрок носит между станциями.
## Хранит состояние изделия и правила нагрева и ковки; эффекты — дело станций.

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
var is_cracked: bool = false
var is_quenched: bool = false
var is_tempered: bool = false
var is_assembled: bool = false
## Оценка каждого пройденного этапа, 0..100. Ключ — имя этапа.
var stage_scores: Dictionary = {}

var _builder := ForgeMeshBuilder.new()
var _material := StandardMaterial3D.new()
var _forge_temperature: float = 0.0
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
	_material.albedo_color = recipe.metal_type.base_color
	_material.metallic = 0.3
	_material.roughness = 0.65
	_material.emission_enabled = true
	_rebuild_mesh()
	_update_glow()


func _process(delta: float) -> void:
	advance(delta)


## Пока задан жар горна, заготовка греется от него; 0 — остывает на воздухе.
func set_forge_temperature(value: float) -> void:
	_forge_temperature = value


func advance(delta: float) -> void:
	var in_forge := _forge_temperature > 0.0
	var target := _forge_temperature if in_forge else ROOM_TEMPERATURE
	var rate := FORGE_RATE if in_forge else AIR_RATE
	temperature = lerpf(target, temperature, exp(-rate * delta))
	if is_burning():
		burn = minf(burn + BURN_PER_SECOND * delta * (temperature - recipe.get_max_temp()) / 100.0, 1.0)
	if temperature >= recipe.metal_type.melting_temp:
		is_melted = true
	_update_glow()


func is_burning() -> bool:
	return temperature > recipe.get_max_temp()


func is_scrap() -> bool:
	return is_cracked or is_melted or burn >= 1.0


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

	var was_forged := is_forged()
	result.accuracy = 1.0 - _flat_distance(local_point, get_zone_point(result.zone)) / HIT_RADIUS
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
	if is_forged():
		hint = "поковка готова, качество %d%%" % stage_scores["forging"]
	return "%s, %d °C — %s" % [HeatScale.get_heat_name(temperature), temperature, hint]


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


func _update_glow() -> void:
	var glow := HeatScale.get_glow(temperature)
	_material.emission = HeatScale.get_color(temperature)
	_material.emission_energy_multiplier = 0.8 + glow * 1.2
	_glow.visible = glow > 0.0
	_glow.light_color = _material.emission
	_glow.light_energy = glow * 1.2
