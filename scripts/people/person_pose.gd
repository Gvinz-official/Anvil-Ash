class_name PersonPose
extends RefCounted
## Поза человека: таз, корпус, кисти, стопы. Локти и колени считает PersonRig.
## Кисти заданы в метрах относительно стоящей фигуры и движутся вместе с корпусом.
## Правая рука и нога — на стороне -X: фигура смотрит на +Z.

const RIGHT := 0
const LEFT := 1

## Сдвиг таза от стойки «смирно» и поворот таза, радианы.
var hips := Vector3.ZERO
var hips_turn := Vector3.ZERO
var chest := Vector3.ZERO
var head := Vector3.ZERO
var hands: Array[Vector3] = [Vector3(-0.31, 0.93, 0.06), Vector3(0.31, 0.93, 0.06)]
var grips: Array[Quaternion] = [Quaternion(Vector3.RIGHT, -0.25), Quaternion(Vector3.RIGHT, -0.25)]
## Куда смотрят локти.
var elbows: Array[Vector3] = [Vector3(-0.35, -0.2, -1), Vector3(0.35, -0.2, -1)]
## Сжатие пальцев: 0 — раскрыты, 1 — кулак.
var curls: Array[float] = [0.35, 0.35]
var feet: Array[Vector3] = [Vector3(-0.11, 0, 0), Vector3(0.11, 0, 0)]
## Подъём пятки, радианы.
var heels: Array[float] = [0.0, 0.0]


func set_hand(side: int, place: Vector3, grip: Quaternion, curl := 0.35, elbow := Vector3.ZERO) -> PersonPose:
	hands[side] = place
	grips[side] = grip
	curls[side] = curl
	if elbow != Vector3.ZERO:
		elbows[side] = elbow
	return self


func set_feet(right: Vector3, left: Vector3, right_heel := 0.0, left_heel := 0.0) -> PersonPose:
	feet = [right, left]
	heels = [right_heel, left_heel]
	return self


func set_body(new_hips: Vector3, new_chest: Vector3, new_head := Vector3.ZERO, new_turn := Vector3.ZERO) -> PersonPose:
	hips = new_hips
	chest = new_chest
	head = new_head
	hips_turn = new_turn
	return self


func blend(goal: PersonPose, weight: float) -> void:
	hips = hips.lerp(goal.hips, weight)
	hips_turn = hips_turn.lerp(goal.hips_turn, weight)
	chest = chest.lerp(goal.chest, weight)
	head = head.lerp(goal.head, weight)
	for side in 2:
		hands[side] = hands[side].lerp(goal.hands[side], weight)
		grips[side] = grips[side].slerp(goal.grips[side], weight)
		elbows[side] = elbows[side].lerp(goal.elbows[side], weight)
		curls[side] = lerpf(curls[side], goal.curls[side], weight)
		feet[side] = feet[side].lerp(goal.feet[side], weight)
		heels[side] = lerpf(heels[side], goal.heels[side], weight)


## Кулак с оружием: 0 — рука вниз, клинок вперёд; -PI/2 — предплечье вперёд, клинок вверх.
static func weapon(pitch: float, roll := 0.0, yaw := 0.0) -> Quaternion:
	return (
		Quaternion(Vector3.BACK, roll) * Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch)
	)


## Кисть, вытянутая вдоль along; thumb — сторона большого пальца.
static func point(along: Vector3, thumb: Vector3) -> Quaternion:
	var y := -along.normalized()
	var x := y.cross(thumb).normalized()
	return Basis(x, y, x.cross(y)).get_rotation_quaternion()
