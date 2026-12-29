@tool
extends EditorScenePostImport
## Подставляет моделям общие материалы и делает узел Shadow невидимым силуэтом для теней.

const MATERIALS := "res://assets/materials/models/%s.tres"


func _post_import(scene: Node) -> Object:
	var shadow := scene.get_node_or_null("Shadow") as MeshInstance3D
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D"):
		for i in node.mesh.get_surface_count():
			var material_name := node.mesh.surface_get_material(i).resource_name
			node.mesh.surface_set_material(i, load(MATERIALS % material_name))
		if node == shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene
