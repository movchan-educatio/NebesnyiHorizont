extends RefCounted

## Retain shader variants across mobile scene unloads. Never keep source materials,
## meshes, textures or next passes. Only copy scalar switches into blank materials.
const LIMIT := 64
# External spatial shaders whose last users disappear with the rig. Keep only
# the shader programs, never the ShaderMaterials that own the atlas textures.
const RIG_PROGRAMS := [
	"res://maps/oil_rig/shaders/ocean_water.gdshader",
	"res://maps/oil_rig/shaders/flame.gdshader",
]
const NON_SHADER_SWITCHES := {
	&"render_priority": true,
	&"stencil_reference": true,
}

var _programs := {}
var _variants := {}
var _switches: Array[StringName] = []
var _scanned := {}


func clear() -> void:
	_programs.clear()
	_variants.clear()
	_scanned.clear()


func capture(scene: Node) -> void:
	if scene == null or _scanned.has(scene.scene_file_path):
		return
	if scene.scene_file_path.is_empty() or _scanned.size() >= 12:
		return
	_scanned[scene.scene_file_path] = true
	if scene.scene_file_path == "res://sceneries/OilRigLevel.tscn":
		for path in RIG_PROGRAMS:
			var shader := ResourceLoader.get_cached_ref(path) as Shader
			if shader != null:
				_programs[path] = shader
	if _variants.size() >= LIMIT:
		return
	if _switches.is_empty():
		for prop in ClassDB.class_get_property_list("BaseMaterial3D", true):
			if prop.type in [TYPE_INT, TYPE_BOOL] and prop.usage & PROPERTY_USAGE_STORAGE:
				var pname := StringName(prop.name)
				if not NON_SHADER_SWITCHES.has(pname):
					_switches.append(pname)
	var seen := {}
	var in_tree := scene.is_inside_tree()
	for node in scene.find_children("*", "GeometryInstance3D", true, false):
		if _variants.size() >= LIMIT:
			break
		var gi := node as GeometryInstance3D
		if gi == null or not gi.visible or (in_tree and not gi.is_visible_in_tree()):
			continue
		if gi.material_overlay != null:
			_collect(gi.material_overlay, seen)
		if gi.material_override != null:
			_collect(gi.material_override, seen)
			continue
		if gi is MeshInstance3D:
			var mi := gi as MeshInstance3D
			if mi.mesh != null:
				for i in mi.mesh.get_surface_count():
					var active: Material = mi.get_surface_override_material(i)
					if active == null:
						active = mi.mesh.surface_get_material(i)
					_collect(active, seen)
		elif gi is MultiMeshInstance3D:
			var mmi := gi as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				var mesh: Mesh = mmi.multimesh.mesh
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
