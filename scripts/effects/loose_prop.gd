class_name LooseProp
extends RigidBody3D
## Лежит свободно: катится, если задеть ногой, и отзывается стуком. Наутро снова на месте.
## Игрока не останавливает: тот проходит, расталкивая вещи.

const LOOSE_LAYER := 6
const WORLD_LAYER := 1
const KNOCK_SPEED := 0.9
const SOUND := preload("res://assets/audio/wood_knock.wav")
const APPLE_MATERIAL := preload("res://assets/materials/apple.tres")
## Силуэт яблока: радиус и высота от низа к черенку.
const APPLE_PROFILE: Array[Vector2] = [
	Vector2(0.0, 0.004), Vector2(0.012, 0.0), Vector2(0.026, 0.008), Vector2(0.037, 0.026), Vector2(0.04, 0.043),
	Vector2(0.035, 0.06), Vector2(0.022, 0.068), Vector2(0.01, 0.064), Vector2(0.0, 0.056),
]
const APPLE_SIDES := 18

## Насколько громко стучит.
@export var loudness_db := -14.0
@export var pitch := 1.0

var _speed_before := 0.0
var _silence := 0.0
var _voice := AudioStreamPlayer3D.new()

@onready var _home := global_transform


func _ready() -> void:
	collision_layer = 1 << (LOOSE_LAYER - 1)
	collision_mask = 1 << (WORLD_LAYER - 1) | collision_layer
	_voice.stream = SOUND
	_voice.volume_db = loudness_db
	_voice.max_distance = 14.0
	add_child(_voice)
	GameState.day_changed.connect(_go_home.unbind(1))


func _physics_process(delta: float) -> void:
	_silence -= delta
	var speed := linear_velocity.length()
	if _speed_before - speed > KNOCK_SPEED and _silence <= 0.0:
		_silence = 0.12
		_voice.pitch_scale = pitch * randf_range(0.9, 1.15)
		_voice.play()
	_speed_before = speed


func _go_home() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _home
	sleeping = true


static func make_apple(rng: RandomNumberGenerator) -> LooseProp:
	var apple := LooseProp.new()
	apple.mass = 0.18
	apple.angular_damp = 1.2
	apple.linear_damp = 0.15
	apple.continuous_cd = true
	apple.loudness_db = -22.0
	apple.pitch = 1.7
	var view := MeshInstance3D.new()
	view.mesh = _build_apple(rng)
	view.material_override = APPLE_MATERIAL
	view.position.y = -0.034
	apple.add_child(view)
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.037
	shape.shape = ball
	apple.add_child(shape)
	return apple


static func _build_apple(rng: RandomNumberGenerator) -> ArrayMesh:
	var red := Color(0.62, 0.09, 0.06).lerp(Color(0.72, 0.3, 0.08), rng.randf())
	var green := Color(0.55, 0.56, 0.16)
	var blush := rng.randf() * TAU
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for row in APPLE_PROFILE.size() - 1:
		for i in APPLE_SIDES:
			var ring: Array[Vector3] = []
			var colors: Array[Color] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle := float((i + corner.x) % APPLE_SIDES) / APPLE_SIDES * TAU
				var spot := APPLE_PROFILE[row + corner.y]
				ring.append(Vector3(cos(angle) * spot.x, spot.y, sin(angle) * spot.x))
				var shade := 0.5 + 0.5 * cos(angle - blush) + (0.35 if row + corner.y >= 6 else 0.0)
				colors.append(red.lerp(green, clampf(shade * 0.7, 0.0, 1.0)))
			for k: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(colors[k])
				tool.add_vertex(ring[k])
	tool.set_smooth_group(-1)
	for i in 4:
		var a := Vector3(cos(i * PI / 2), 0, sin(i * PI / 2)) * 0.0022
		var b := Vector3(cos((i + 1) * PI / 2), 0, sin((i + 1) * PI / 2)) * 0.0022
		var foot := Vector3(0, 0.055, 0)
		var tip := Vector3(0.006, 0.084, 0)
		for point: Vector3 in [foot + a, foot + b, tip + b, foot + a, tip + b, tip + a]:
			tool.set_color(Color(0.24, 0.15, 0.08))
			tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()
