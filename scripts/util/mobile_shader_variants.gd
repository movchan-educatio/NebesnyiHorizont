extends RefCounted

## Retain shader variants across mobile scene unloads. Never keep source materials,
## meshes, textures or next passes. Only copy scalar switches into blank materials.
const LIMIT := 64
var _variants := {}
var _switches: Array[StringName] = []
var _scanned := {}


func clear() -> void:
	_variants.clear()
	_scanned.clear()


func capture(scene: Node) -> void:
	if scene == null or _variants.size() >= LIMIT or _scanned.has(scene.scene_file_path):
		return
	if scene.scene_file_path.is_empty() or _scanned.size() >= 12:
		return
	_scanned[scene.scene_file_path] = true
	if _switches.is_empty():
		for prop in ClassDB.class_get_property_list("BaseMaterial3D", true):
			if prop.type in [TYPE_INT, TYPE_BOOL] and prop.usage & PROPERTY_USAGE_STORAGE:
				_switches.append(prop.name)
	var seen := {}
	for node in scene.find_children("*", "GeometryInstance3D", true, false):
		if _variants.size() >= LIMIT:
			break
		_collect(node.material_override, seen)
		_collect(node.material_overlay, seen)
		if node is MeshInstance3D and node.mesh:
			for i in node.mesh.get_surface_count():
				_collect(node.mesh.surface_get_material(i), seen)
				_collect(node.get_surface_override_material(i), seen)
		elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
			var mesh: Mesh = node.multimesh.mesh
			for i in mesh.get_surface_count():
				_collect(mesh.surface_get_material(i), seen)


func _collect(mat: Material, seen: Dictionary) -> void:
	if not mat is StandardMaterial3D or seen.has(mat) or _variants.size() >= LIMIT:
		return
	seen[mat] = true
	var key := PackedInt32Array()
	for field in _switches:
		key.append(int(mat.get(field)))
	if _variants.has(key):
		return
	var variant := StandardMaterial3D.new()
	for field in _switches:
		if variant.get(field) != mat.get(field):
			variant.set(field, mat.get(field))
	# Force lazy shader registration before the outgoing material is released.
	variant.get_rid()
	_variants[key] = variant
