class_name AssemblyPart
extends Resource
## Деталь, которую ставят на изделие на верстаке. Порядок задаёт рецепт.

enum Shape { BOX, ROD, RING, RIVET }

@export var id: StringName
@export var display_name: String
@export var shape := Shape.BOX
## BOX — габариты; ROD — длина вдоль X и диаметр (y); RING — диаметр (x) и высота (y);
## RIVET — диаметр (x).
@export var size: Vector3 = Vector3(0.05, 0.05, 0.05)
@export var color: Color = Color.GRAY
@export var metallic: float = 0.0
## Свечение; чёрный — не светится.
@export var emission: Color = Color.BLACK
## Верное место в координатах заготовки.
@export var target: Vector3


## Габариты детали на изделии, м.
func get_extents() -> Vector3:
	match shape:
		Shape.ROD:
			return Vector3(size.x, size.y, size.y)
		Shape.RING:
			return Vector3(size.x, size.y, size.x)
		Shape.RIVET:
			return Vector3.ONE * size.x
	return size


func create_instance() -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	match shape:
		Shape.BOX:
			var box := BoxMesh.new()
			box.size = size
			instance.mesh = box
		Shape.ROD:
			instance.mesh = _cylinder(size.y, size.x)
			instance.rotation.z = PI * 0.5
		Shape.RING:
			var ring := _cylinder(size.x, size.y)
			ring.cap_top = false
			ring.cap_bottom = false
			ring.radial_segments = 20
			instance.mesh = ring
		Shape.RIVET:
			var rivet := SphereMesh.new()
			rivet.radius = size.x * 0.5
			rivet.height = size.x
			rivet.radial_segments = 8
			rivet.rings = 4
			instance.mesh = rivet
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.6
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	return instance


func _cylinder(diameter: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = diameter * 0.5
	mesh.bottom_radius = diameter * 0.5
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return mesh
