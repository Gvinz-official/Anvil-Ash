class_name QuenchStation
extends Station
## Закалочная бочка: E — опустить раскалённую поковку, E — вынуть остывшую.

const LIQUID_COLORS := {
	MetalData.QuenchMedium.WATER: Color(0.12, 0.27, 0.34, 0.82),
	MetalData.QuenchMedium.OIL: Color(0.13, 0.08, 0.02, 0.92),
}
const LIQUID_SHADER := preload("res://assets/shaders/liquid.gdshader")
const DIP_HEIGHT := 0.35
## Ниже этой температуры пар не идёт.
const BOILING_POINT := 100.0

@export var medium := MetalData.QuenchMedium.WATER

var _dip: Tween
var _liquid := ShaderMaterial.new()
var _agitation := 0.0

@onready var _steam: GPUParticles3D = $Steam
@onready var _hiss: AudioStreamPlayer3D = $Hiss
@onready var _crack: AudioStreamPlayer3D = $Crack


func _ready() -> void:
	_liquid.shader = LIQUID_SHADER
	_liquid.set_shader_parameter("tint", LIQUID_COLORS[medium])
	($Liquid as MeshInstance3D).material_override = _liquid


func _process(delta: float) -> void:
	_steam.emitting = workpiece != null and workpiece.temperature > BOILING_POINT
	if _steam.emitting:
		_steam.amount_ratio = clampf(workpiece.temperature / 900.0, 0.1, 1.0)
	# Жидкость бурлит, пока металл горячий, и успокаивается не сразу.
	var boil := _steam.amount_ratio if _steam.emitting else 0.0
	_agitation = lerpf(_agitation, boil, 1.0 - exp(-3.0 * delta))
	_liquid.set_shader_parameter("agitation", _agitation)


func _on_workpiece_placed(item: Workpiece) -> void:
	item.position.y = DIP_HEIGHT
	_dip = create_tween()
	_dip.tween_property(item, "position:y", 0.0, 0.25)
	if item.temperature > BOILING_POINT:
		_hiss.volume_db = lerpf(-18.0, 0.0, clampf(item.temperature / 900.0, 0.0, 1.0))
		_hiss.play()
	var was_cracked := item.is_cracked
	item.begin_quench(medium)
	if item.is_cracked and not was_cracked:
		_crack.play()


func _on_workpiece_taken(item: Workpiece) -> void:
	_dip.kill()
	_hiss.stop()
	item.end_quench()
