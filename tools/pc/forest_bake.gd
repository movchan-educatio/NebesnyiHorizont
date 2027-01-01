extends Node

const Forest := preload("res://maps/lis_forest_freestyle/lis_freestyle_map.tscn")
const Outer := preload("res://maps/lis_forest_freestyle/scripts/lis_outer_ground.gd")
var vertices := 0
var welded := 0


func _ready() -> void:
	call_deferred("_bake")


func _bake() -> void:
	var folder := OS.get_environment("PARITY_OUTPUT")
	if folder.is_empty() or not OS.get_user_data_dir().simplify_path().begins_with(folder.simplify_path() + "/"):
		get_tree().quit(2)
		return
	OS.set_environment("QA_NO_TERRAIN_CACHE", "1")
	var forest := Forest.instantiate()
	var scatter := forest.get_node("ScatterMultiMesh")
	forest.defer_auto_build = true
	scatter.defer_auto_build = true
	add_child(forest)
	var outer := Outer.new()
	outer.build(forest.find_child("terrain_playable", true, false), forest.find_child("terrain_horizon", true, false))
	scatter.outer_height = outer.height
	scatter._build_terrain_height_grid()
	forest._hide_kit_prototypes()
	forest._ground_floating_freestyle_structures()
	var path := folder.path_join("forest.res")
	if "--verify" in OS.get_cmdline_user_args():
		get_tree().quit(0 if _verify(forest, path) else 1)
		return
	var data := Resource.new()
	for node: MeshInstance3D in forest.get_node("FreestyleGeometry").find_children("FS_*_geo", "MeshInstance3D", true, false):
		# The grounding pass creates new meshes only for adjusted supports.
		var mesh := node.mesh as ArrayMesh
		if mesh == null or not mesh.resource_path.is_empty():
			continue
		var shadow := ArrayMesh.new()
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, null)
			var arrays := mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				indices = PackedInt32Array(range(points.size()))
			var unique: Dictionary[Vector3, int] = {}
			var positions := PackedVector3Array()
			for i in indices.size():
				var point := points[indices[i]]
				if not unique.has(point):
					unique[point] = positions.size()
					positions.append(point)
				indices[i] = unique[point]
			vertices += points.size()
			welded += positions.size()
			var depth := []
			depth.resize(Mesh.ARRAY_MAX)
			depth[Mesh.ARRAY_VERTEX] = positions
			depth[Mesh.ARRAY_INDEX] = indices
			shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, depth)
		mesh.shadow_mesh = shadow
		data.set_meta(node.name, [node.transform, mesh])
	if welded <= 0 or welded >= vertices or ResourceSaver.save(data, path, ResourceSaver.FLAG_COMPRESS) != OK:
		get_tree().quit(1)
		return
	if not _verify(forest, path):
		get_tree().quit(1)
		return
	print("FOREST ", data.get_meta_list().size(), " meshes, depth vertices ", vertices, " -> ", welded)
	get_tree().quit()


func _verify(forest: Node, path: String) -> bool:
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if saved == null:
		return false
	var count := 0
	var triangles := 0
	for node: MeshInstance3D in forest.get_node("FreestyleGeometry").find_children("FS_*_geo", "MeshInstance3D", true, false):
		if node.mesh == null or not node.mesh.resource_path.is_empty():
			continue
		var entry: Array = saved.get_meta(node.name, [])
		if entry.size() != 2 or entry[0] != node.transform:
			printerr("Unexpected placement ", node.name)
			return false
		var mesh: ArrayMesh = entry[1]
		var faces := node.mesh.get_faces()
		if faces != mesh.get_faces() or faces != mesh.shadow_mesh.get_faces():
			printerr("Unexpected triangles ", node.name)
			return false
		for surface in node.mesh.get_surface_count():
			if node.mesh.surface_get_arrays(surface) != mesh.surface_get_arrays(surface):
				printerr("Unexpected surface attributes ", node.name)
				return false
		count += 1
		triangles += faces.size() / 3
	print("VERIFIED ", count, " meshes, ", triangles, " triangles")
	return count > 0 and count == saved.get_meta_list().size()
