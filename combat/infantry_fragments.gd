## Reuse the uniform and equipment geometry of each authored infantry skin.
## Build rigid sections once, then place them from the live skeleton on impact.
extends RefCounted

const ANCHORS := [&"Chest", &"Head", &"LeftUpperArm", &"RightUpperArm",
		&"LeftUpperLeg", &"RightUpperLeg", &"WeaponMount"]
const KICKS := [Vector3(0.7, 5.1, 1.4), Vector3(-1.3, 4.1, 2.6),
		Vector3(-4.4, 5.3, -1.8), Vector3(4.1, 5.9, 1.2),
		Vector3(-2.6, 4.7, 1.4), Vector3(2.8, 4.1, -1.7), Vector3(3.6, 6.3, -3.1)]
static var _cache := {}


static func clear_cache() -> void:
	_cache.clear()


static func _section(bone: String) -> int:
	if bone == "WeaponMount":
		return 6
	if bone == "Head" or bone == "Neck":
		return 1
	if bone.begins_with("Left") or bone.begins_with("Right"):
		var leg := bone.contains("Leg") or bone.ends_with("Foot") or bone.ends_with("Toes")
		return (4 if leg else 2) + int(bone.begins_with("Right"))
	return 0


static func prepare(model: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.skin == null or part.mesh == null or _cache.has(part.mesh):
			continue
		var skeleton := part.get_parent() as Skeleton3D
		if skeleton == null or skeleton.find_bone("WeaponMount") < 0:
			continue
		var skin := part.skin
		var sections := PackedInt32Array()
		var binds := {}
		for i in skin.get_bind_count():
			var bone := skin.get_bind_name(i)
			sections.append(_section(bone))
			binds[bone] = skin.get_bind_pose(i)
		if not binds.has_all(ANCHORS):
			continue
		var groups: Array[PackedVector3Array] = []
		for anchor in ANCHORS:
			groups.append(PackedVector3Array())
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if arrays[Mesh.ARRAY_BONES] == null or points.is_empty():
				continue
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			@warning_ignore("integer_division")
			var stride := bones.size() / points.size()
			var indices: PackedInt32Array
			if arrays[Mesh.ARRAY_INDEX] != null:
				indices = arrays[Mesh.ARRAY_INDEX]
			var indexed := not indices.is_empty()
			var count := indices.size() if indexed else points.size()
			for i in range(0, count - 2, 3):
				var a := indices[i] if indexed else i
				var b := indices[i + 1] if indexed else i + 1
				var c := indices[i + 2] if indexed else i + 2
				var group := sections[bones[a * stride]]
				if sections[bones[b * stride]] == sections[bones[c * stride]]:
					group = sections[bones[b * stride]]
				groups[group].append(points[a])
				groups[group].append(points[b])
				groups[group].append(points[c])
		var pieces := {}
		for i in ANCHORS.size():
			if groups[i].is_empty():
				continue
			var vertices: PackedVector3Array = binds[ANCHORS[i]] * groups[i]
			var color := Color("232527") if i == 6 else (Color("38392e") if i < 2 else Color("454733"))
			pieces[i] = DestructionFx.fragment_mesh(vertices, color)
		if pieces.size() == ANCHORS.size():
			_cache[part.mesh] = pieces


static func scatter(unit: Node3D, model: Node3D) -> bool:
	if not is_instance_valid(model) or _cache.is_empty() or not DestructionFx.has_fragment_room(unit, ANCHORS.size()):
		return false
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not _cache.has(part.mesh):
			continue
		var skeleton := part.get_parent() as Skeleton3D
		if skeleton == null:
			continue
		for i in ANCHORS.size():
			var piece := MeshInstance3D.new()
			piece.name = "UniformSection%d" % i
			piece.mesh = _cache[part.mesh][i]
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			unit.add_child(piece)
			var bone := skeleton.find_bone(ANCHORS[i])
			piece.global_transform = skeleton.global_transform * skeleton.get_bone_global_pose(bone)
			var impulse: Vector3 = KICKS[i] * Vector3(1.55, 1, 1.55)
			DestructionFx.detach(unit, piece, unit.global_position.y, impulse, 0.24 if i == 0 else 0.13)
		model.hide()
		model.process_mode = Node.PROCESS_MODE_DISABLED
		return true
	return false
