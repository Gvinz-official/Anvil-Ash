extends SceneTree
## Лепит окрестности деревни с нуля и запекает их:
##   godot --headless --path . -s res://landscape/generate.gd
## Осторожно: перезаписывает landscape/source, правки кистью из редактора пропадут.

const SPACING := 2.0
const SIZE := 512
const FOLDER := "res://landscape/source"
## Ровное место: двор и деревня стоят на собственной земле.
const FLAT := Rect2(-33, -15, 66, 54)
## Ближние холмы: x, z, радиус, высота.
const HILLS: Array[Vector4] = [
	Vector4(-30, 48, 24, 6.5), Vector4(24, 60, 30, 8.5), Vector4(56, 20, 25, 6.5),
	Vector4(-58, 5, 28, 8), Vector4(-24, -52, 34, 9), Vector4(34, -48, 30, 7),
]
## Замок стоит на своём холме: x, z, радиус, высота, на сколько центр ниже земли.
const CASTLE := Vector4(2, 70, 24, 8)
const CASTLE_SUNK := 3.0


func _init() -> void:
	_build.call_deferred()


func _build() -> void:
	var rolling := FastNoiseLite.new()
	rolling.seed = 11
	rolling.frequency = 0.011
	rolling.fractal_octaves = 4
	var ridges := FastNoiseLite.new()
	ridges.seed = 5
	ridges.frequency = 0.0042
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 5
	var heights := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RF)
	for row in SIZE:
		for column in SIZE:
			var at := (Vector2(column, row) - Vector2.ONE * SIZE * 0.5) * SPACING
			heights.set_pixel(column, row, Color(_get_height(at, rolling, ridges), 0, 0))
	var terrain := Terrain3D.new()
	root.add_child(terrain)
	terrain.region_size = Terrain3D.SIZE_256
	terrain.vertex_spacing = SPACING
	var corner := -SIZE * 0.5 * SPACING
	terrain.data.import_images([heights, null, null], Vector3(corner, 0, corner), 0.0, 1.0)
	DirAccess.make_dir_recursive_absolute(FOLDER)
	terrain.data.save_directory(FOLDER)
	_save_look(terrain)
	print("рельеф: %d участков, высоты %s" % [terrain.data.get_region_count(), terrain.data.get_height_range()])
	LandscapeBaker.bake(terrain)
	quit()


## Трава на пологом, камень на крутом.
func _save_look(terrain: Terrain3D) -> void:
	var assets := Terrain3DAssets.new()
	for i in 2:
		var layer: String = ["grass", "rock"][i]
		var texture := Terrain3DTextureAsset.new()
		texture.name = layer
		texture.id = i
		texture.albedo_texture = load("res://landscape/textures/%s_alb.png" % layer)
		texture.normal_texture = load("res://landscape/textures/%s_nrm.png" % layer)
		texture.uv_scale = [0.09, 0.035][i]
		texture.detiling_rotation = 0.1
		assets.set_texture_asset(i, texture)
	ResourceSaver.save(assets, FOLDER + "/assets.tres")
	var material: Terrain3DMaterial = terrain.material
	material.world_background = Terrain3DMaterial.NONE
	material.auto_shader_enabled = true
	material.set_shader_param("auto_base_texture", 1)
	material.set_shader_param("auto_overlay_texture", 0)
	material.set_shader_param("auto_slope", 1.4)
	material.set_shader_param("auto_height_reduction", 0.02)
	material.set_shader_param("macro_variation1", Color(1.0, 0.95, 0.78))
	material.set_shader_param("macro_variation2", Color(0.72, 0.85, 0.72))
	material.set_shader_param("macro_variation_slope", 0.25)
	ResourceSaver.save(material, FOLDER + "/material.tres")


func _get_height(at: Vector2, rolling: FastNoiseLite, ridges: FastNoiseLite) -> float:
	var nearest := at.clamp(FLAT.position, FLAT.end)
	var away := at.distance_to(nearest)
	var height := -0.2 + smoothstep(1.0, 12.0, away) * 0.5
	var bend := Vector2(rolling.get_noise_2dv(at * 2.0), rolling.get_noise_2dv(at * 2.0 + Vector2(90, 40))) * 9.0
	for hill in HILLS:
		var share := (at + bend * minf(away / 12.0, 1.0)).distance_to(Vector2(hill.x, hill.y)) / hill.z
		height += hill.w * pow(1.0 - smoothstep(0.0, 1.0, share), 0.8) * smoothstep(0.0, 9.0, away)
	var wild := smoothstep(6.0, 90.0, away)
	height += (rolling.get_noise_2dv(at) * 0.5 + 0.5) * 16.0 * wild
	# Горы встают вдалеке, с юга на дорогу к замку остаётся перевал.
	var far := smoothstep(150.0, 430.0, at.length())
	var crest := ridges.get_noise_2dv(at) * 0.5 + 0.5
	height += far * (26.0 + 120.0 * crest * crest)
	# Холм замка должен совпасть с его фундаментом.
	var share := at.distance_to(Vector2(CASTLE.x, CASTLE.y)) / CASTLE.z
	if share < 1.7:
		var dome := (CASTLE.w + CASTLE_SUNK) * sqrt(maxf(1.0 - share * share, 0.0)) - CASTLE_SUNK
		height = lerpf(maxf(dome, 0.3), height, smoothstep(0.9, 1.7, share))
	return height
