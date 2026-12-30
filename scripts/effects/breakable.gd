class_name Breakable
extends Station
## Горшок или ящик, который можно разбить. Осколки каждый раз новые; наутро вещь снова стоит целой.

enum Kind { POT, CRATE }

const CLAY := preload("res://assets/materials/models/brick.tres")
const WOOD := preload("res://assets/materials/models/wood.tres")
const POT_SOUND := preload("res://assets/audio/crack.wav")
const CRATE_SOUND := preload("res://assets/audio/wood_knock.wav")
## Силуэт горшка: радиус и высота, снаружи внутрь.
const POT_PROFILE: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(0.075, 0.0), Vector2(0.115, 0.05), Vector2(0.138, 0.12), Vector2(0.13, 0.19),
	Vector2(0.092, 0.25), Vector2(0.078, 0.275), Vector2(0.1, 0.305), Vector2(0.098, 0.318), Vector2(0.082, 0.312),
	Vector2(0.064, 0.275), Vector2(0.078, 0.245), Vector2(0.112, 0.185), Vector2(0.12, 0.12), Vector2(0.098, 0.06),
	Vector2(0.0, 0.018),
]
const POT_SIDES := 20
const CRATE_SIZE := 0.46
const APPLES := 9

@export var kind := Kind.POT

var is_broken := false
## Яблоки, высыпавшиеся из ящика.
var _apples: Array[LooseProp] = []
## Из чего собрана вещь: меш и его место.
var _parts: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()

@onready var _shape: CollisionShape3D = $Collision
@onready var _sound: AudioStreamPlayer3D = $Sound


func _ready() -> void:
	add_to_group("breakables")
	_rng.seed = hash(global_position)
	var box := BoxShape3D.new()
	if kind == Kind.POT:
		_add_part(_build_pot(), Transform3D.IDENTITY, CLAY)
		box.size = Vector3(0.26, 0.32, 0.26)
	else:
		_build_crate()
		box.size = Vector3.ONE * CRATE_SIZE
	_shape.shape = box
	_shape.position.y = box.size.y * 0.5
	_sound.stream = POT_SOUND if kind == Kind.POT else CRATE_SOUND
	GameState.day_changed.connect(restore.unbind(1))


func interact(_player: Player) -> void:
	pass


func get_prompt(player: Player) -> String:
	return "" if is_broken or player.carried and not player.carried.is_forged() else "[ЛКМ] Разбить"


func while_targeted(player: Player, _delta: float) -> void:
	if not Input.is_action_just_pressed("strike") or get_prompt(player).is_empty():
		return
	var from := player.global_position + Vector3.UP
	if player.carried:
		player.thrust_carried(smash.bind(from))
	else:
		smash(from)
	player.shake(0.008)


## Удар оружием из боя: from — где стоит боец, forward — куда смотрит.
func hit_from(from: Vector3, forward: Vector3, reach: float) -> void:
	if not is_visible_in_tree():
		return
	var line := (global_position - from) * Vector3(1, 0, 1)
	if line.length() < reach and line.normalized().dot(forward) > 0.6:
		smash(from + Vector3.UP)


func smash(from: Vector3) -> void:
	if is_broken:
		return
	is_broken = true
	var middle := global_position + Vector3.UP * _shape.position.y
	# Точка удара — на той стороне, откуда били.
	var blow := middle + (from - middle).normalized() * 0.2
	for part in _parts:
		part.visible = false
		var pieces: Array[Fracture.Piece]
		if kind == Kind.POT:
			pieces = Fracture.shatter(part.mesh, 13, _rng)
		else:
			# Доски колются вдоль: по длине куски втрое больше.
			var size := part.mesh.get_aabb().size
			var grain := Vector3.ONE * 2.5
			grain[size.max_axis_index()] = 0.5
			pieces = Fracture.shatter(part.mesh, _rng.randi_range(2, 4), _rng, grain)
		Debris.burst(get_parent(), pieces, part.global_transform, part.material_override, blow, 2.4)
	_shape.set_deferred("disabled", true)
	if kind == Kind.CRATE:
		_spill_apples(middle, blow)
		_drop_what_stands_on_top()
	_sound.pitch_scale = _rng.randf_range(1.5, 1.8) if kind == Kind.POT else _rng.randf_range(0.6, 0.75)
	_sound.play()


func _spill_apples(middle: Vector3, blow: Vector3) -> void:
	for i in APPLES:
		var apple := LooseProp.make_apple(_rng)
		get_parent().add_child(apple)
		var place := Vector3(i % 3 - 1, floorf(i / 3.0) - 1.0, (i * 2) % 3 - 1) * 0.1
		apple.global_position = middle + place
		var away := (apple.global_position - blow).normalized()
		apple.linear_velocity = (away + Vector3.UP * 0.4) * _rng.randf_range(0.6, 1.8)
		_apples.append(apple)


## Горшок с разбитого ящика падает и тоже бьётся.
func _drop_what_stands_on_top() -> void:
	for other: Breakable in get_tree().get_nodes_in_group("breakables"):
		var gap := other.global_position - global_position
		if other == self or other.is_broken or gap.y < 0.3 or gap.length() > 0.7:
			continue
		get_tree().create_timer(0.16, false).timeout.connect(other.smash.bind(other.global_position + Vector3.UP))


func restore() -> void:
	is_broken = false
	for apple in _apples:
		apple.queue_free()
	_apples.clear()
	for part in _parts:
		part.visible = true
	_shape.set_deferred("disabled", false)


func _add_part(mesh: Mesh, place: Transform3D, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.transform = place
	add_child(part)
	_parts.append(part)


func _build_pot() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	for row in POT_PROFILE.size() - 1:
		var a := POT_PROFILE[row]
		var b := POT_PROFILE[row + 1]
		var next := along + a.distance_to(b)
		var tone := 0.62 if row < 8 else 0.4
		tone *= 1.15 if row == 4 or row == 7 else 1.0
		for i in POT_SIDES:
			var corners: Array[Array] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle := float(i + corner.x) / POT_SIDES * TAU
				var spot := b if corner.y else a
				corners.append([
					Vector3(cos(angle) * spot.x, spot.y, sin(angle) * spot.x),
					Vector2(angle * 0.12, next if corner.y else along),
				])
			for k: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(Color(tone, tone, tone))
				tool.set_uv(corners[k][1])
				tool.set_smooth_group(0)
				tool.add_vertex(corners[k][0])
		along = next
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


## Ящик из досок: дно, четыре стенки и планки по углам.
func _build_crate() -> void:
	var half := CRATE_SIZE * 0.5
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		for i in 3:
			var y := (i + 0.5) * CRATE_SIZE / 3.0
			_add_plank(Vector3(CRATE_SIZE - 0.03, CRATE_SIZE / 3.0 - 0.008, 0.018), turn, turn * Vector3(0, y, half - 0.025))
		_add_plank(Vector3(0.05, CRATE_SIZE, 0.016), turn, turn * Vector3(half - 0.028, half, half - 0.008))
		_add_plank(Vector3(0.05, CRATE_SIZE, 0.016), turn, turn * Vector3(-half + 0.028, half, half - 0.008))
	for i in 3:
		var x := (i - 1) * CRATE_SIZE / 3.0
		_add_plank(Vector3(CRATE_SIZE / 3.0 - 0.008, 0.018, CRATE_SIZE - 0.04), Basis.IDENTITY, Vector3(x, 0.03, 0))
		_add_plank(Vector3(CRATE_SIZE / 3.0 - 0.008, 0.02, CRATE_SIZE - 0.01), Basis.IDENTITY, Vector3(x, CRATE_SIZE, 0))


func _add_plank(size: Vector3, turn: Basis, spot: Vector3) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tone := _rng.randf_range(0.5, 0.72)
	var long := size.max_axis_index()
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := normal.cross(u)
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var point := (normal + u * corner.x + v * corner.y) * size * 0.5
				# Волокна идут вдоль доски.
				var across := point[(long + 1) % 3] + point[(long + 2) % 3]
				var grain := point[long] if axis != long else point[(long + 1) % 3]
				if axis == long:
					across = point[(long + 2) % 3]
				tool.set_normal(normal)
				tool.set_color(Color(tone, tone, tone))
				tool.set_uv(Vector2(grain, across) + Vector2.ONE * tone * 9.0)
				tool.add_vertex(point)
	tool.generate_tangents()
	_add_part(tool.commit(), Transform3D(turn, spot), WOOD)
