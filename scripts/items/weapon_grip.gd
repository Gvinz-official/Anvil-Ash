class_name WeaponGrip
extends RefCounted
## Как рука держит готовую вещь за рукоять: общее для кузницы и боя.
## В кулаке рукоять идёт вдоль Y, клинок или наконечник смотрит в +Y.

## Плечо относительно камеры, за краем кадра: к нему всегда тянется рукав.
const SHOULDER := Vector3(0.42, -0.55, 0.12)
const WRIST_TO_SLEEVE := 0.21
## Рукоять длиннее — это древко: его держат остриём вперёд и колют.
const POLE_LENGTH := 0.8

## Положение кулака относительно камеры и наклон, градусы.
const SWORD_REST := [Vector3(0.34, -0.36, -0.62), Vector3(-28, 0, -14)]
const SWORD_DRAWN := [Vector3(0.36, -0.3, -0.45), Vector3(-70, 4, 0)]
const SWORD_THRUST := [Vector3(0.1, -0.26, -0.95), Vector3(-84, 2, 0)]
const POLE_REST := [Vector3(0.32, -0.34, -0.55), Vector3(-77, 9, 0)]
const POLE_DRAWN := [Vector3(0.38, -0.3, -0.34), Vector3(-82, 7, 0)]
const POLE_THRUST := [Vector3(0.2, -0.24, -0.95), Vector3(-87, 5, 0)]


static func get_grip(recipe: CraftRecipe) -> AssemblyPart:
	for part in recipe.assembly_parts:
		if part.id == &"grip":
			return part
	return null


static func is_pole(recipe: CraftRecipe) -> bool:
	var grip := get_grip(recipe)
	return grip != null and grip.size.x > POLE_LENGTH


## Место вещи в кулаке: рукоять ложится в него, какой бы длины ни был клинок.
static func get_item_transform(recipe: CraftRecipe) -> Transform3D:
	var upright := Basis(Vector3.BACK, PI * 0.5)
	if recipe.hold_turn != 0.0:
		# Топор держат поперёк: лезвие смотрит вперёд, от игрока.
		upright = Basis(Vector3.UP, PI) * upright
	var basis := upright * Basis(Vector3.UP, deg_to_rad(recipe.hold_turn))
	var target := get_grip(recipe).target
	return Transform3D(basis, basis * -Vector3(target.x, 0.0, target.z))


static func get_pose(pose: Array) -> Transform3D:
	return Transform3D(Basis.from_euler((pose[1] as Vector3) * PI / 180.0), pose[0])


## Тянет рукав от кулака к плечу; hand — в координатах камеры.
static func reach(hand: Node3D, parts: Array[Node3D]) -> void:
	var along := (SHOULDER - hand.position).normalized()
	var side := Vector3.UP.cross(along).normalized()
	var arm := Transform3D(Basis(side, along.cross(side), along), hand.position + along * WRIST_TO_SLEEVE)
	for part in parts:
		part.transform = hand.transform.affine_inverse() * arm
