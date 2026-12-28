extends RefCounted

## structures.glb batches whole zones by material. Partition only the two
## authored shells, before their original solid trimeshes enter the cache.
const Breakage := preload("res://combat/field_breakage.gd")


static func _section(p: Vector3, timber: bool) -> int:
	# Local coordinates in structures.glb. Keep the camp gate and rubble fixed.
	if timber:
		if absf(p.x + 231.0) < 5.0 and absf(p.z - 201.0) < 4.0:
			return 1
		if absf(p.x + 200.0) < 5.0 and absf(p.z - 213.0) < 4.0:
			return 2
	elif absf(p.z + 95.0) < 2.0:
		# Nine arcade piers, each with the lintel directly above it.
		return 1 + roundi((p.x + 230.0) / 10.0)
	elif p.z < -110.0:
		# Two independent halves of each of three ruined stone houses.
		var house := roundi((p.x + 228.0) / 30.0)
		return 10 + house * 2 + int(p.x > -228.0 + house * 30.0)
	return 0


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _islands(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	# Weld UV/normal seams only for connectivity. Whole bricks, including
	# bevels and back faces, must stay together when a neighbouring bay falls.
	var parent := PackedInt32Array()
	parent.resize(vertices.size())
	var weld := {}
	for i in vertices.size():
		parent[i] = weld.get_or_add(vertices[i], i)
	for i in range(0, indices.size(), 3):
		var a := _root(parent, indices[i])
		parent[_root(parent, indices[i + 1])] = a
		parent[_root(parent, indices[i + 2])] = a
	for i in vertices.size():
		parent[i] = _root(parent, i)
	return parent


static func _remove_import_proxy(src: MeshInstance3D) -> void:
	# Godot converts the adjacent "-colonly" sibling to an anonymous body.
	# Verify its local bounds before retiring this extra unsectioned collider.
	var next := src.get_index() + 1
	if next >= src.get_parent().get_child_count():
		return
	var proxy := src.get_parent().get_child(next) as StaticBody3D
	if not proxy or proxy.get_child_count() != 1:
		return
	var cs := proxy.get_child(0) as CollisionShape3D
	if not cs or not cs.shape is ConcavePolygonShape3D:
		return
	var points: PackedVector3Array = cs.shape.get_faces()
	if points.is_empty():
		return
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	var expected := src.mesh.get_aabb()
	if box.position.distance_to(expected.position) < 0.2 and box.end.distance_to(expected.end) < 0.2:
		cs.disabled = true
		proxy.queue_free()


static func build(src: MeshInstance3D) -> int:
	if src.mesh.get_surface_count() != 1 or Breakage.Visuals.level_for(src) == null:
		return 0
	var data := src.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var tangents: PackedFloat32Array = data[Mesh.ARRAY_TANGENT]
	var timber := src.name == &"z01_basecamp_wood"
	var ids := _islands(vertices, indices)
	var islands := {}
	for i in vertices.size():
		var p := vertices[i]
		var box: AABB = islands.get(ids[i], AABB(p, Vector3.ZERO))
		islands[ids[i]] = box.expand(p)
	var parts := {}
	var bounds := {}
	for island in islands:
		var box: AABB = islands[island]
		var key := _section(box.get_center(), timber)
		if not parts.has(key):
			parts[key] = SurfaceTool.new()
			parts[key].begin(Mesh.PRIMITIVE_TRIANGLES)
			bounds[key] = box
		bounds[key] = bounds[key].merge(box)
		islands[island] = key
	if parts.size() < 2 or not parts.has(0):
		return 0

	# Keep the static remainder on the original node at its original origin.
	bounds[0] = AABB()
	# Copy each vertex once, keeping the imported shading and local pivots.
	var counts := {}
	var local := PackedInt32Array()
	local.resize(vertices.size())
	for i in vertices.size():
		var key: int = islands[ids[i]]
		ids[i] = key
		var st: SurfaceTool = parts[key]
		local[i] = counts.get(key, 0)
		counts[key] = local[i] + 1
		st.set_normal(normals[i])
		st.set_uv(uv[i])
		if not tangents.is_empty():
			var t := i * 4
			st.set_tangent(Plane(tangents[t], tangents[t + 1], tangents[t + 2], tangents[t + 3]))
		st.add_vertex(vertices[i] - bounds[key].get_center())
	for i in indices:
		parts[ids[i]].add_index(local[i])

	_remove_import_proxy(src)
	var mat := src.get_active_material(0)
	for key in parts:
		var mesh: ArrayMesh = parts[key].commit()
		var pivot: Vector3 = bounds[key].get_center()
		var body := StaticBody3D.new()
		body.name = "%s_Section_%d" % [src.name, key]
		body.transform = src.transform
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(mesh.get_faces())
		cs.shape = shape
		cs.position = pivot
		body.add_child(cs)
		src.add_sibling(body)
		if key == 0:
			src.mesh = mesh
			src.material_override = mat
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, pivot))
		var visual := MultiMeshInstance3D.new()
		visual.multimesh = mm
		visual.transform = src.transform
		visual.material_override = mat
		visual.cast_shadow = src.cast_shadow
		src.add_sibling(visual)
		Breakage.register(body, visual)
	return parts.size()
