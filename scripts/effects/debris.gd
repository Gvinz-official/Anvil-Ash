class_name Debris
extends RigidBody3D
## Осколок: летит, падает, лежит и через несколько секунд исчезает. Игроку и жителям не мешает.

const LIFETIME := 14.0
const LIMIT := 240
const WORLD_LAYER := 1


## Разлетается от точки blow (в координатах мира) со скоростью около force.
static func burst(
	parent: Node, pieces: Array[Fracture.Piece], place: Transform3D, material: Material, blow: Vector3, force: float
) -> void:
	if parent == null:
		return
	for piece in pieces:
		if parent.get_tree().get_nodes_in_group("debris").size() >= LIMIT:
			return
		var body := Debris.new()
		body.collision_layer = 0
		body.collision_mask = WORLD_LAYER
		body.mass = 0.2
		body.add_to_group("debris")
		var view := MeshInstance3D.new()
		view.mesh = piece.mesh
		view.material_override = material
		body.add_child(view)
		var shape := CollisionShape3D.new()
		shape.shape = piece.mesh.create_convex_shape(true, true)
		body.add_child(shape)
		parent.add_child(body)
		body.global_transform = place * Transform3D(Basis.IDENTITY, piece.center)
		var away := body.global_position - blow
		away = away.normalized() if away.length() > 0.001 else Vector3.UP
		body.linear_velocity = (away + Vector3.UP * randf_range(0.2, 0.9)) * force * randf_range(0.5, 1.2)
		body.angular_velocity = Vector3(randfn(0, 4), randfn(0, 4), randfn(0, 4))


func _ready() -> void:
	var tween := create_tween()
	tween.tween_interval(LIFETIME * randf_range(0.8, 1.2))
	tween.tween_property(get_child(0), "scale", Vector3.ONE * 0.01, 1.4).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(queue_free)
