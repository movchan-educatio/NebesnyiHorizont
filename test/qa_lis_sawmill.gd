extends Node
## Regression for the displaced -colonly bodies above the riverside sawmill.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _run() -> void:
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_training = false
	Global.special_mission = 0
	Global.combat_mission = 12
	Global.difficulty = Global.Difficulty.RECRUIT
	Global.menu_settings["selected_map"] = "lis_forest_freestyle"
	var level := (load("res://sceneries/LisLevel.tscn") as PackedScene).instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var deadline := Time.get_ticks_msec() + 90000
	while not level.get("is_level_ready"):
		if Time.get_ticks_msec() > deadline:
			push_error("LisLevel failed to load")
			get_tree().quit(1)
			return
		await get_tree().process_frame
	await get_tree().physics_frame
	var space := level.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 0.35
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = sphere
	sweep.collision_mask = 1
	var failures := 0
	# Metal roof, concrete chimney and timber beams at the old export origin.
	for start in [Vector3(-55, 15, 148), Vector3(-44, 15, 148), Vector3(-56, 21, 148)]:
		sweep.transform = Transform3D(Basis.IDENTITY, start)
		sweep.motion = Vector3(0, 0, -40)
		var fraction := space.cast_motion(sweep)[0]
		if fraction < 1.0:
			push_error("Blocked sawmill flight at %s" % (start + sweep.motion * fraction))
			failures += 1
	# The visible wall must still stop the drone.
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-68, 10, 148), Vector3(-68, 10, 130), 1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.collider.name != &"z02_sawmill_concrete_body":
		push_error("Missing sawmill wall collision")
		failures += 1
	var map := level.get_node("MapRoot/LisFreestyleMap")
	for pair in [["Structures/z02_sawmill_concrete", "MillShadows"], ["Terrain/terrain_playable", "TerrainShadows"]]:
		var source := map.get_node(pair[0]) as MeshInstance3D
		var shadows := map.get_node_or_null(pair[1])
		if not _matches_shadow_geometry(source, shadows):
			push_error("Shadow sections differ from %s. Check the GLB import." % pair[0])
			failures += 1
	# Independently trace the original layer, excluding everything except
	# Terrain. Include the roof, river, both forest banks and the outer ring.
	var terrain := map.get_node("Terrain")
	var exclude: Array[RID] = []
	for body: PhysicsBody3D in level.find_children("*", "PhysicsBody3D", true, false):
		if not terrain.is_ancestor_of(body):
			exclude.append(body.get_rid())
	ray.exclude = exclude
	for point: Vector2 in [Vector2(-68, 137), Vector2(-94, 118), Vector2(-176, 205),
			Vector2(12, -30), Vector2(146, 66), Vector2(381, 155), Vector2(-454, -312)]:
		ray.from = Vector3(point.x, 400, point.y)
		ray.to = Vector3(point.x, -200, point.y)
		hit = space.intersect_ray(ray)
		var height: float = level._find_ground_y(point.x, point.y, 15.0)
		if hit.is_empty() or absf(height - hit.position.y) > 0.001:
			push_error("Unexpected flight ground height at %s" % point)
			failures += 1
	print("[LIS-SAWMILL] TAC-12 failures=", failures)
	get_tree().quit(1 if failures else 0)


func _matches_shadow_geometry(source: MeshInstance3D, root: Node) -> bool:
	if root == null or root.get_child_count() < 2 or source.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return false
	var original := (source.mesh as ArrayMesh).shadow_mesh
	var expected := PackedInt32Array()
	_append_triangles(original, expected)
	var actual := PackedInt32Array()
	for part: MeshInstance3D in root.get_children():
		if part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
				or not part.global_transform.is_equal_approx(source.global_transform):
			return false
		_append_triangles(part.mesh, actual)
	expected.sort()
	actual.sort()
	return expected == actual


# Ignore section order, but check the positions and winding of each triangle.
func _append_triangles(mesh: Mesh, result: PackedInt32Array) -> void:
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		result.append(hash(Basis(faces[i], faces[i + 1], faces[i + 2])))
