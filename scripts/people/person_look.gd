class_name PersonLook
extends Resource
## Как человек выглядит: лицо с убором, одежда, рост.

enum Headwear { STRAW_HAT, SCARF, HELMET, HOOD, CAP, GUARD, BEARDED, BRAID, SHORT_HAIR, GUARD_NEW, KERCHIEF, SHAWL, PIGTAILS, TOUSLED, SAVVA }
enum Outfit { ROBE, TUNIC }

const HEADS: Array[PackedScene] = [
	preload("res://assets/models/hat_straw.glb"), preload("res://assets/models/hat_scarf.glb"),
	preload("res://assets/models/hat_helmet.glb"), preload("res://assets/models/hat_hood.glb"),
	preload("res://assets/models/hat_cap.glb"), preload("res://assets/models/hat_guard.glb"),
	preload("res://assets/models/hair_bearded.glb"), preload("res://assets/models/hair_braid.glb"),
	preload("res://assets/models/hair_short.glb"), preload("res://assets/models/hat_guard_new.glb"),
	preload("res://assets/models/hat_kerchief.glb"), preload("res://assets/models/hat_shawl.glb"),
	preload("res://assets/models/hair_pigtails.glb"), preload("res://assets/models/hair_tousled.glb"),
	preload("res://assets/models/hair_savva.glb"),
]
const OUTFITS: Array[PackedScene] = [
	preload("res://assets/models/visitor_robe.glb"), preload("res://assets/models/villager_tunic.glb"),
]
const TROUSERS := preload("res://assets/models/villager_trousers.glb")
const APRON := preload("res://assets/models/villager_apron.glb")
const LEATHER_APRON := preload("res://assets/models/smith_apron.glb")
const CLOTH := preload("res://assets/materials/models/cloth_red.tres")
## Модели рисуют ткань с запасом яркости, как в tools/modelkit.py.
const CLOTH_GAIN := 1.875

@export var color := Color(0.4, 0.3, 0.2)
@export var headwear := Headwear.STRAW_HAT
@export var outfit := Outfit.ROBE
@export var apron := false
## Кузнечный, прожжённый искрами, вместо льняного.
@export var leather_apron := false
@export var is_child := false
## Цвет платка; прозрачный — как в модели.
@export var scarf_color := Color.TRANSPARENT


## Части для PersonRig.wear().
func build() -> Array[Node3D]:
	var parts: Array[Node3D] = [HEADS[headwear].instantiate(), OUTFITS[outfit].instantiate()]
	var cloth := _dye(color)
	for mesh: MeshInstance3D in parts[1].find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = cloth
	if scarf_color.a > 0.0:
		var scarf := _dye(scarf_color)
		for mesh: MeshInstance3D in parts[0].find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				if mesh.mesh.surface_get_material(i) == CLOTH:
					mesh.set_surface_override_material(i, scarf)
	if outfit == Outfit.TUNIC:
		parts.append(TROUSERS.instantiate())
	if apron:
		parts.append((LEATHER_APRON if leather_apron else APRON).instantiate())
	return parts


func _dye(tone: Color) -> ShaderMaterial:
	var material: ShaderMaterial = CLOTH.duplicate()
	material.set_shader_parameter("albedo", (tone.srgb_to_linear() * CLOTH_GAIN).linear_to_srgb())
	return material
