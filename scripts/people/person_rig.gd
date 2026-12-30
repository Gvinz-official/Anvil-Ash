class_name PersonRig
extends Node3D
## Оживляет человека: ведёт скелет к заданной позе и добавляет шаги, дыхание, взгляд,
## моргание и речь. Владелец задаёт goal, velocity и остальное, затем зовёт advance().
## Все кости в покое без поворота; их имена заданы в tools/rig.py.

const SIDES: Array[String] = ["R", "L"]
const STEP_SHARE := 0.6
const MAX_HEAD_YAW := 1.15
const MAX_HEAD_PITCH := 0.6

## Меши этого узла задают скелет, остальные части надеваются на него.
@export var body: Node3D

var goal := PersonPose.new()
## Скорость смены позы, 1/с.
var pace := 6.0
## Скорость по земле в мировых координатах.
var velocity := Vector3.ZERO
## Куда смотреть, в мировых координатах; Vector3.INF — прямо перед собой.
var look_target := Vector3.INF
var is_talking := false
var eyes_closed := 0.0
## Насколько руки качаются при ходьбе; с оружием — слабее.
var arm_swing := 1.0
## Подъём бровей: 1 — удивление, -1 — нахмурен.
var brows := 0.0

var _pose := PersonPose.new()
var _skeleton: Skeleton3D
var _bones := {}
var _rest := {}
var _time := randf() * 20.0
var _phase := randf()
var _local_velocity := Vector3.ZERO
var _last_yaw := 0.0
var _turning := 0.0
var _look := Vector2.ZERO
var _gaze := Vector2.ZERO
var _gaze_goal := Vector2.ZERO
var _gaze_left := 0.0
var _blink_left := 2.0
var _jaw := 0.0
var _jaw_goal := 0.0
var _jaw_left := 0.0
var _brows := 0.0
var _kick := Vector3.ZERO
var _kick_speed := Vector3.ZERO
var _hands: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]


func _ready() -> void:
	_skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skeleton.get_bone_count():
		_bones[_skeleton.get_bone_name(i)] = i
		_rest[_skeleton.get_bone_name(i)] = _skeleton.get_bone_global_rest(i).origin
	_bind(self)
	_last_yaw = rotation.y


## Надевает часть, сделанную на том же скелете: лицо, одежду.
func wear(part: Node3D) -> void:
	add_child(part)
	_bind(part)


## Размер головы: у детей она крупнее относительно роста.
func set_head_scale(value: float) -> void:
	_skeleton.set_bone_pose_scale(_bones["Head"], Vector3.ONE * value)


## Сразу встаёт в позу, без перехода.
func snap(pose: PersonPose) -> void:
	goal = pose
	_pose.blend(pose, 1.0)


## Толчок в корпус; direction — мировое направление, сила 0..1.
func kick(direction: Vector3, force: float) -> void:
	var push := direction.rotated(Vector3.UP, -global_rotation.y).normalized() * force
	_kick_speed += Vector3(push.z, push.x * 0.4, -push.x) * 7.0


func _bind(part: Node3D) -> void:
	for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin:
			mesh.skeleton = mesh.get_path_to(_skeleton)


## Кисть с кулаком в координатах фигуры: сюда крепится оружие.
func get_hand(side: int) -> Transform3D:
	return _hands[side]


## Высота стопы над землёй: по ней проверяется, что опорная нога стоит.
func get_foot(side: int) -> Vector3:
	return _skeleton.get_bone_global_pose(_bones["Foot_" + SIDES[side]]).origin


func advance(delta: float) -> void:
	_time += delta
	_pose.blend(goal, 1.0 - exp(-pace * delta))
	_kick_speed += (-_kick * 90.0 - _kick_speed * 11.0) * delta
	_kick = (_kick + _kick_speed * delta).limit_length(0.7)
	_local_velocity = _local_velocity.lerp(
		velocity.rotated(Vector3.UP, -global_rotation.y) / global_basis.get_scale().x,
		1.0 - exp(-10.0 * delta)
	)
	var turn := absf(angle_difference(_last_yaw, rotation.y)) / maxf(delta, 0.001)
	_last_yaw = rotation.y
	_turning = lerpf(_turning, clampf(turn / 1.5, 0.0, 1.0), 1.0 - exp(-8.0 * delta))

	var speed := _local_velocity.length()
	var gait := smoothstep(0.1, 0.9, speed)
	var stride := lerpf(0.8, 1.55, clampf(speed / 3.0, 0.0, 1.0))
	_phase = fposmod(_phase + maxf(speed / stride, _turning * 1.3 * (1.0 - gait)) * delta, 1.0)
	_pose_body(delta, gait, stride)
	_pose_face(delta)


func _pose_body(delta: float, gait: float, stride: float) -> void:
	var breath := sin(_time * 1.9)
	var sway := sin(_time * 0.55) * (1.0 - gait)
	var swing := sin(_phase * TAU)
	var forward := clampf(_local_velocity.z, -1.5, 3.0)

	# Таз: ниже на бегу, качается между ногами.
	var hips := _pose.hips + Vector3(sway * 0.012, 0.0, 0.0)
	hips.y += gait * (-0.045 + 0.022 * cos(_phase * TAU * 2.0 + 0.6))
	hips.x += gait * 0.018 * swing
	var hips_basis := _euler(_pose.hips_turn + Vector3(0.0, swing * 0.13 * gait, sway * 0.02))
	var hips_at := Transform3D(hips_basis, _rest["Hips"] + hips)

	var chest := _pose.chest + _kick + Vector3(
		breath * 0.012 + forward * 0.045 * gait, -swing * 0.2 * gait, -sway * 0.03
	)
	var spine_at := hips_at * Transform3D(_euler(chest * 0.45), _rest["Spine"] - _rest["Hips"])
	var chest_at := spine_at * Transform3D(
		_euler(chest * 0.55), _rest["Chest"] - _rest["Spine"] + Vector3(0.0, breath * 0.003, 0.0)
	)
	_put("Hips", hips_at)
	_put_local("Spine", hips_at, spine_at)
	_put_local("Chest", spine_at, chest_at)

	_pose_head(delta, chest_at, gait)
	for side in 2:
		_pose_leg(side, hips_at, gait, stride)
		_pose_arm(side, chest_at, breath, swing * gait)

	# Плащ отстаёт от хода и чуть колышется.
	var flow := clampf(_local_velocity.z * 0.16, -0.1, 0.55) - chest.x * 0.6
	for i in 3:
		var ripple := sin(_time * (2.2 + gait * 4.0) - i * 1.1) * (0.03 + 0.05 * gait)
		_turn("Cape%d" % (i + 1), Basis(Vector3.RIGHT, maxf(flow * (0.6 - i * 0.15) + ripple, -0.04)))


func _pose_head(delta: float, chest_at: Transform3D, gait: float) -> void:
	var look := Vector2.ZERO
	if look_target != Vector3.INF:
		var eyes: Vector3 = global_transform * (chest_at * (Vector3(0, 1.64, 0) - _rest["Chest"]))
		var line: Vector3 = (look_target - eyes) * global_basis.orthonormalized()
		look = Vector2(
			clampf(atan2(line.x, line.z), -MAX_HEAD_YAW, MAX_HEAD_YAW),
			clampf(-atan2(line.y, Vector2(line.x, line.z).length()), -MAX_HEAD_PITCH, MAX_HEAD_PITCH)
		)
	_look = _look.lerp(look, 1.0 - exp(-5.0 * delta))
	var nod := 0.0
	if is_talking:
		nod = 0.05 * sin(_time * 4.3) * sin(_time * 1.1)
	var turn := _pose.head + Vector3(
		_look.y + nod + sin(_time * 0.8) * 0.015, _look.x * 0.85 + sin(_time * 0.43) * 0.03, 0.0
	)
	# Голова держит направление сама: наклон корпуса на неё почти не влияет.
	var level := chest_at.basis.slerp(Basis.IDENTITY, 0.8)
	var head_basis := level * _euler(turn)
	var local := (chest_at.basis.inverse() * head_basis).get_rotation_quaternion()
	var half := Basis(Quaternion.IDENTITY.slerp(local, 0.45))
	_turn("Neck", half)
	_turn("Head", half.inverse() * Basis(local))


func _pose_leg(side: int, hips_at: Transform3D, gait: float, stride: float) -> void:
	var name_: String = SIDES[side]
	var t := fposmod(_phase + side * 0.5, 1.0)
	var reach := 0.0
	var lift := 0.0
	var heel: float = _pose.heels[side]
	if t < STEP_SHARE:
		reach = lerpf(0.5, -0.5, t / STEP_SHARE)
		heel += gait * 0.45 * smoothstep(0.75, 1.0, t / STEP_SHARE)
	else:
		var k := (t - STEP_SHARE) / (1.0 - STEP_SHARE)
		reach = lerpf(-0.5, 0.5, smoothstep(0.0, 1.0, k))
		lift = sin(k * PI)
		heel += gait * lerpf(0.55, -0.25, k)
	var step := _local_velocity.normalized() * reach * stride * STEP_SHARE * gait
	var stand: Vector3 = _pose.feet[side]
	stand.z *= 1.0 - gait * 0.8
	var foot := stand + step
	foot.y += lift * maxf(gait * 0.11, _turning * 0.04) + maxf(heel, 0.0) * 0.1
	var ankle: Vector3 = Vector3(0.0, _rest["Foot_L"].y, -0.01) + foot
	var hip: Vector3 = hips_at * (_rest["Thigh_" + name_] - _rest["Hips"])
	var side_x := -1.0 if side == PersonPose.RIGHT else 1.0
	var bent := _solve(
		hip, ankle, Vector3(side_x * 0.18, 0.0, 1.0),
		_rest["Thigh_" + name_], _rest["Shin_" + name_], _rest["Foot_" + name_], Vector3.BACK
	)
	_turn("Thigh_" + name_, hips_at.basis.inverse() * bent[0])
	_turn("Shin_" + name_, bent[0].inverse() * bent[1])
	_turn("Foot_" + name_, bent[1].inverse() * Basis(Vector3.UP, side_x * 0.16) * Basis(Vector3.RIGHT, heel))


func _pose_arm(side: int, chest_at: Transform3D, breath: float, swing: float) -> void:
	var name_: String = SIDES[side]
	var chest_rest: Vector3 = _rest["Chest"]
	var place: Vector3 = _pose.hands[side]
	# Рука идёт навстречу своей ноге.
	var wave := swing * (1.0 if side == PersonPose.RIGHT else -1.0) * arm_swing
	place += Vector3(0.0, absf(wave) * 0.03 + breath * 0.004, wave * 0.2)
	var shoulder: Vector3 = chest_at * (_rest["UpperArm_" + name_] - chest_rest)
	var wrist := chest_at * (place - chest_rest)
	var bent := _solve(
		shoulder, wrist, chest_at.basis * _pose.elbows[side],
		_rest["UpperArm_" + name_], _rest["Forearm_" + name_], _rest["Hand_" + name_], Vector3.FORWARD
	)
	var hand_basis := chest_at.basis * Basis(_pose.grips[side])
	var upper := chest_at.basis.inverse() * bent[0]
	_turn("UpperArm_" + name_, upper)
	_turn("Pauldron_" + name_, Basis(Quaternion.IDENTITY.slerp(upper.get_rotation_quaternion(), 0.4)))
	_turn("Forearm_" + name_, bent[0].inverse() * bent[1])
	_turn("Hand_" + name_, bent[1].inverse() * hand_basis)
	var inward := 1.0 if side == PersonPose.RIGHT else -1.0
	_turn("Fingers_" + name_, Basis(Vector3.BACK, inward * _pose.curls[side] * 1.5))
	var elbow: Vector3 = shoulder + bent[0] * (_rest["Forearm_" + name_] - _rest["UpperArm_" + name_])
	_hands[side] = Transform3D(
		hand_basis, elbow + bent[1] * (_rest["Hand_" + name_] - _rest["Forearm_" + name_])
	)


func _pose_face(delta: float) -> void:
	_blink_left -= delta
	if _blink_left < -0.16:
		_blink_left = randf_range(1.6, 5.0)
	var lid := maxf(eyes_closed, sin(clampf(-_blink_left / 0.16, 0.0, 1.0) * PI))
	# Веко скользит по глазному яблоку: кость стоит в центре глаз.
	_turn("Lids", Basis(Vector3.RIGHT, lid * 0.92))

	_gaze_left -= delta
	if _gaze_left <= 0.0:
		_gaze_left = randf_range(0.6, 2.6)
		_gaze_goal = Vector2(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6)) * 0.003
	_gaze = _gaze.lerp(_gaze_goal, 1.0 - exp(-30.0 * delta))
	_shift("Gaze", Vector3(_gaze.x, _gaze.y, 0.0))

	# Слоги разной силы вместо ровного хлопанья.
	_jaw_left -= delta
	if _jaw_left <= 0.0:
		_jaw_left = randf_range(0.07, 0.16)
		_jaw_goal = randf_range(0.15, 1.0) if is_talking and _jaw_goal < 0.4 else randf_range(0.0, 0.25)
	_jaw = lerpf(_jaw, _jaw_goal if is_talking else 0.0, 1.0 - exp(-22.0 * delta))
	_turn("Jaw", Basis(Vector3.RIGHT, _jaw * 0.12))
	_shift("Mouth", Vector3(0.0, -_jaw * 0.0045, 0.0))
	_skeleton.set_bone_pose_scale(_bones["Mouth"], Vector3(1.0 - _jaw * 0.25, 1.0 + _jaw * 6.0, 1.0))

	var lively := brows + (0.5 * maxf(sin(_time * 1.7), 0.0) if is_talking else 0.0)
	_brows = lerpf(_brows, lively, 1.0 - exp(-8.0 * delta))
	_shift("Brows", Vector3(0.0, _brows * 0.005, 0.0))


## Два сустава от root до tip: мировые (для фигуры) повороты верхнего и нижнего звена.
## a, b, c — точки в покое; bend и rest_bend — куда смотрит локоть или колено.
func _solve(
	root: Vector3, tip: Vector3, bend: Vector3, a: Vector3, b: Vector3, c: Vector3, rest_bend: Vector3
) -> Array[Basis]:
	var upper := a.distance_to(b)
	var lower := b.distance_to(c)
	var line := tip - root
	var length := clampf(line.length(), absf(upper - lower) + 0.02, (upper + lower) * 0.998)
	line = line.normalized()
	var normal := line.cross(bend).normalized()
	var out := normal.cross(line)
	var along := (upper * upper - lower * lower + length * length) / (2.0 * length)
	var joint := line * along + out * sqrt(maxf(upper * upper - along * along, 0.0))
	return [
		_frame(joint, normal) * _frame(b - a, (b - a).cross(rest_bend)).transposed(),
		_frame(line * length - joint, normal) * _frame(c - b, (c - b).cross(rest_bend)).transposed(),
	]


func _frame(along: Vector3, normal: Vector3) -> Basis:
	var y := along.normalized()
	var x := normal.normalized()
	return Basis(x, y, x.cross(y))


func _euler(turn: Vector3) -> Basis:
	return Basis.from_euler(turn)


func _put(bone: String, place: Transform3D) -> void:
	_skeleton.set_bone_pose_position(_bones[bone], place.origin)
	_turn(bone, place.basis)


func _put_local(bone: String, parent: Transform3D, place: Transform3D) -> void:
	_put(bone, parent.affine_inverse() * place)


func _turn(bone: String, turn: Basis) -> void:
	_skeleton.set_bone_pose_rotation(_bones[bone], turn.get_rotation_quaternion())


func _shift(bone: String, offset: Vector3) -> void:
	var index: int = _bones[bone]
	_skeleton.set_bone_pose_position(index, _skeleton.get_bone_rest(index).origin + offset)
