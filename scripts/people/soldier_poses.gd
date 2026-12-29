class_name SoldierPoses
extends RefCounted
## Боевые позы. Оружие в правой руке (-X); у щитоносца левая держит щит, капитан берётся двумя.

const R := PersonPose.RIGHT
const L := PersonPose.LEFT


## Ещё не в бою: оружие опущено, вес на одной ноге.
static func waiting(kind: SortieSoldier.Kind) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0.02, -0.012, 0), Vector3(0.02, 0.05, -0.02))
	pose.set_feet(Vector3(-0.13, 0, -0.03), Vector3(0.12, 0, 0.06))
	pose.set_hand(R, Vector3(-0.34, 0.98, 0.12), PersonPose.weapon(0.5, 0.0, -0.25), 1.0)
	if kind == SortieSoldier.Kind.SHIELDBEARER:
		pose.set_hand(L, Vector3(0.3, 1.02, 0.2), PersonPose.weapon(-1.0), 0.9)
	else:
		pose.set_hand(
			L, Vector3(0.24, 1.03, 0.08), PersonPose.point(Vector3(-0.55, -0.5, 0.65), Vector3(0, 1, 0.3)),
			0.4, Vector3(1, 0, -0.45)
		)
	return pose


static func guard(kind: SortieSoldier.Kind) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.06, 0), Vector3(0.1, -0.2, 0))
	pose.set_feet(Vector3(-0.15, 0, -0.18), Vector3(0.13, 0, 0.18))
	pose.set_hand(R, Vector3(-0.24, 1.14, 0.28), PersonPose.weapon(-1.1, 0.12), 1.0, Vector3(-0.5, -0.9, -0.4))
	pose.set_hand(L, Vector3(0.17, 1.22, 0.3), PersonPose.weapon(-1.9, 0.35), 0.8, Vector3(0.6, -0.9, -0.2))
	if kind == SortieSoldier.Kind.SHIELDBEARER:
		pose.set_hand(L, Vector3(0.1, 1.17, 0.36), PersonPose.weapon(-1.4, 0.7), 0.9, Vector3(0.9, -0.6, 0))
		pose.set_body(Vector3(0, -0.09, 0), Vector3(0.12, -0.35, 0))
	elif kind == SortieSoldier.Kind.CAPTAIN:
		pose.set_hand(R, Vector3(-0.12, 1.12, 0.32), PersonPose.weapon(-1.0, 0.45), 1.0, Vector3(-0.8, -0.7, -0.3))
	return _hold_axe(pose, kind)


static func windup(kind: SortieSoldier.Kind) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.04, -0.07), Vector3(-0.12, -0.5, 0))
	pose.set_feet(Vector3(-0.16, 0, -0.24), Vector3(0.12, 0, 0.16), 0.0, 0.15)
	pose.set_hand(R, Vector3(-0.32, 1.62, 0.04), PersonPose.weapon(-2.45, 0.2), 1.0, Vector3(-1, 0.1, 0.35))
	pose.set_hand(L, Vector3(0.2, 1.25, 0.34), PersonPose.weapon(-1.7, 0.2), 0.3, Vector3(0.7, -0.8, -0.2))
	if kind == SortieSoldier.Kind.SHIELDBEARER:
		pose.set_hand(L, Vector3(0.36, 1.1, 0.24), PersonPose.weapon(-1.3), 0.9, Vector3(0.8, -0.7, -0.4))
	elif kind == SortieSoldier.Kind.CAPTAIN:
		pose.set_hand(R, Vector3(-0.17, 1.68, 0.1), PersonPose.weapon(-2.5, 0.15), 1.0, Vector3(-1, 0.1, 0.35))
	return _hold_axe(pose, kind)


## Выпад с ударом сверху вниз.
static func strike(kind: SortieSoldier.Kind) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.13, 0.15), Vector3(0.38, 0.45, 0))
	pose.set_feet(Vector3(-0.14, 0, -0.27), Vector3(0.12, 0, 0.36), 0.5, 0.0)
	pose.set_hand(R, Vector3(-0.1, 1.12, 0.42), PersonPose.weapon(-0.45, -0.2), 1.0, Vector3(-0.7, -0.6, -0.3))
	pose.set_hand(L, Vector3(0.38, 1.08, -0.06), PersonPose.weapon(-0.4), 0.7)
	if kind == SortieSoldier.Kind.SHIELDBEARER:
		pose.set_hand(L, Vector3(0.38, 1.08, 0.16), PersonPose.weapon(-1.1), 0.9, Vector3(0.8, -0.7, -0.4))
	elif kind == SortieSoldier.Kind.CAPTAIN:
		pose.set_hand(R, Vector3(-0.03, 1.08, 0.42), PersonPose.weapon(-0.35), 1.0, Vector3(-0.9, -0.5, -0.2))
	return _hold_axe(pose, kind)


static func stagger(kind: SortieSoldier.Kind) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.1, -0.1), Vector3(-0.32, -0.25, 0.1), Vector3(-0.15, 0.1, 0.12))
	pose.set_feet(Vector3(-0.17, 0, -0.32), Vector3(0.15, 0, 0.1), 0.0, 0.0)
	pose.set_hand(R, Vector3(-0.56, 1.2, 0.12), PersonPose.weapon(-0.7, -0.5), 1.0, Vector3(-0.3, -1, -0.5))
	pose.set_hand(L, Vector3(0.52, 1.3, 0.14), PersonPose.weapon(-1.2, 0.9), 0.15, Vector3(0.3, -1, -0.5))
	if kind == SortieSoldier.Kind.SHIELDBEARER:
		pose.set_hand(L, Vector3(0.5, 1.1, 0.12), PersonPose.weapon(-1.0, 0.5), 0.9, Vector3(0.4, -1, -0.4))
	return pose


## Прижатый боец: присел и держит клинок над головой поперёк.
static func pinned() -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.2, -0.03), Vector3(0.05, 0.1, 0))
	pose.set_feet(Vector3(-0.17, 0, -0.26), Vector3(0.15, 0, 0.2), 0.4, 0.0)
	pose.set_hand(R, Vector3(-0.27, 1.53, 0.3), PersonPose.weapon(-1.75, -1.25), 1.0, Vector3(-1, -0.5, 0.1))
	pose.set_hand(L, Vector3(0.24, 1.36, 0.32), PersonPose.weapon(-2.3, 0.4), 0.2, Vector3(1, -0.7, 0))
	return pose


## Сдался на боевой проверке: одно колено на земле, клинок опущен.
static func yielding(kind: SortieSoldier.Kind) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.43, -0.03), Vector3(0.22, 0, 0), Vector3(0.4, 0, 0))
	pose.set_feet(Vector3(-0.13, 0, -0.4), Vector3(0.14, 0, 0.27), 1.05, 0.0)
	pose.set_hand(R, Vector3(-0.36, 1.12, 0.24), PersonPose.weapon(0.15, 0.0, -0.3), 1.0)
	pose.set_hand(L, Vector3(0.17, 1.06, 0.36), PersonPose.weapon(-1.1), 0.5)
	if kind == SortieSoldier.Kind.SHIELDBEARER:
		pose.set_hand(L, Vector3(0.36, 1.12, 0.2), PersonPose.weapon(-0.9), 0.9)
	return pose


static func falling(face_down: bool) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.24, 0.04), Vector3(0.3 if face_down else -0.15, 0.2, 0), Vector3(0.3, 0, 0.1))
	pose.set_feet(Vector3(-0.14, 0, -0.08), Vector3(0.13, 0, 0.12), 0.3, 0.1)
	pose.set_hand(R, Vector3(-0.48, 1.25, 0.18), PersonPose.weapon(-0.8, -0.5), 1.0)
	pose.set_hand(L, Vector3(0.46, 1.3, 0.16), PersonPose.weapon(-1.0, 0.7), 0.3)
	return pose


static func lying(face_down: bool) -> PersonPose:
	var pose := PersonPose.new()
	var z := 0.12 if face_down else -0.1
	pose.set_body(Vector3(0, -0.02, 0), Vector3(0.03, 0.05, 0.06), Vector3(0, 0.5, 0.12))
	pose.set_feet(Vector3(-0.18, 0, 0), Vector3(0.12, 0.07, 0.02), 0.7, 0.8)
	pose.set_hand(R, Vector3(-0.6, 1.35, z), PersonPose.weapon(-PI * 0.5, 0.7), 0.9, Vector3(-0.2, -1, -0.1))
	pose.set_hand(L, Vector3(0.52, 1.12, z), PersonPose.weapon(0.0, 0.7), 0.25, Vector3(0.6, 1, -0.1))
	return pose


## Левая рука капитана лежит на древке у правой.
static func _hold_axe(pose: PersonPose, kind: SortieSoldier.Kind) -> PersonPose:
	if kind == SortieSoldier.Kind.CAPTAIN:
		pose.set_hand(
			L, pose.hands[R] + pose.grips[R] * Vector3(0, 0, -0.12), pose.grips[R], 1.0, Vector3(0.9, -0.5, -0.2)
		)
	return pose
