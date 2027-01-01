@tool
extends EditorScenePostImport

## Give the sun cascades independent culling bounds for the two large meshes.
## Leave the visible mesh, its imported LOD buffers and the collider intact.
const CELL_SIZE := {"z02_sawmill_concrete": 16.0, "terrain_playable": 100.0}


class Section:
	var vertices := PackedVector3Array()
	var faces := PackedInt32Array()
	var remap: Dictionary[int, int] = {}

	func add_triangle(points: PackedVector3Array, indices: PackedInt32Array, start: int) -> void:
		for i in range(start, start + 3):
			var src := indices[i]
			if not remap.has(src):
				remap[src] = vertices.size()
				vertices.append(points[src])
			faces.append(remap[src])

	func bake() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_INDEX] = faces
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


func _post_import(scene: Node) -> Object:
	for mesh_name: String in CELL_SIZE:
		var instance := scene.find_child(mesh_name, true, false) as MeshInstance3D
		if instance and instance.mesh is ArrayMesh:
			_bake_sections(instance, CELL_SIZE[mesh_name])
	return scene


func _bake_sections(instance: MeshInstance3D, cell_size: float) -> void:
	var source := instance.mesh as ArrayMesh
	var shadow := source.shadow_mesh
	if shadow == null or shadow.get_surface_count() != 1 or source.get_surface_count() != 1:
		return
	var data := shadow.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	if indices.is_empty() or indices.size() != source.surface_get_array_index_len(0):
		return
	var sections := {}
	for i in range(0, indices.size(), 3):
		var p := (points[indices[i]] + points[indices[i + 1]] + points[indices[i + 2]]) / 3.0
		var cell := Vector2i(floori(p.x / cell_size), floori(p.z / cell_size))
		if not sections.has(cell):
			sections[cell] = Section.new()
		sections[cell].add_triangle(points, indices, i)
	var meshes: Array[ArrayMesh] = []
	for section: Section in sections.values():
		meshes.append(section.bake())
	instance.set_meta(&"lis_shadow_sections", meshes)
	print("[LIS] Baked %d shadow sections for %s" % [meshes.size(), instance.name])
