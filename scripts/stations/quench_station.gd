class_name QuenchStation
extends Station
## Закалочная бочка: E — опустить раскалённую поковку, E — вынуть остывшую.

const LIQUID_COLORS := {
	MetalData.QuenchMedium.WATER: Color(0.2, 0.42, 0.55, 0.6),
	MetalData.QuenchMedium.OIL: Color(0.2, 0.13, 0.04, 0.8),
}
const DIP_HEIGHT := 0.35
## Ниже этой температуры пар не идёт.
const BOILING_POINT := 100.0

@export var medium := MetalData.QuenchMedium.WATER

var _dip: Tween

@onready var _steam: GPUParticles3D = $Steam
@onready var _hiss: AudioStreamPlayer3D = $Hiss
@onready var _crack: AudioStreamPlayer3D = $Crack


func _ready() -> void:
	var liquid := StandardMaterial3D.new()
	liquid.albedo_color = LIQUID_COLORS[medium]
	liquid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid.roughness = 0.15
	($Liquid as MeshInstance3D).material_override = liquid
	_hiss.stream = SynthAudio.hiss(2.5)
	_crack.stream = SynthAudio.clang(240.0, 30.0, 0.25)


func _process(_delta: float) -> void:
	_steam.emitting = workpiece != null and workpiece.temperature > BOILING_POINT
	if _steam.emitting:
		_steam.amount_ratio = clampf(workpiece.temperature / 900.0, 0.1, 1.0)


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
