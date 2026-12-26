extends RefCounted

# Short-lived triangle index in forward-aligned model space. Keep only sampled
# points on the model, never a second persistent copy of the GLB geometry.
var _surface := TriangleMesh.new()
var _valid := false


func _init(root: Node3D, structure: Array, alignment: Transform3D) -> void:
	var vertices := PackedVector3Array()
	for item in structure:
		var part := item as MeshInstance3D
		if not is_instance_valid(part) or not part.visible or part.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cursor := part as Node3D
		while cursor != null and cursor != root:
			xf = cursor.transform * xf
			cursor = cursor.get_parent_node_3d()
		if cursor == root:
			vertices.append_array((alignment * xf) * part.mesh.get_faces())
	if not vertices.is_empty():
		_valid = _surface.create_from_faces(vertices)


func probe(origin: Vector3, direction: Vector3) -> Vector3:
	if not _valid:
		return Vector3.INF
	var hit := _surface.intersect_segment(origin, origin + direction)
	return hit.get("position", Vector3.INF)


func mounts(span: float, center: Vector3, motors: Array) -> Dictionary:
	var mounts_by_zone := {}
	var up := Vector3.UP * span * 2.0
	var back := Vector3.BACK * span * 2.0
	for frac: float in [0.0, 0.025, -0.025, 0.06, -0.06, 0.12]:
		var origin := center + Vector3.BACK * span * frac
		var bottom := probe(origin - up * 0.5, up)
		if bottom.is_finite():
			mounts_by_zone["belly"] = bottom
			break
	for frac: float in [0.0, -0.03, 0.03, -0.06, 0.06, -0.12, 0.12]:
		var at := center + Vector3.UP * span * frac
		var front := probe(at - back * 0.5, back)
		var rear := probe(at + back * 0.5, -back)
		if front.is_finite() and rear.is_finite() and rear.z - front.z > span * 0.08:
			mounts_by_zone["front"] = front
			mounts_by_zone["rear"] = rear
			break
	var slots := {"status": 0.075, "fin": 0.035, "action": -0.10, "plate": 0.13}
	for slot in slots:
		var ratio: float = slots[slot]
		mounts_by_zone[slot] = probe(center + Vector3.BACK * span * ratio + up * 0.5, -up)
	for side: float in [-1.0, 1.0]:
		mounts_by_zone["rail_left" if side < 0.0 else "rail_right"] = probe(
				center + Vector3.RIGHT * side * span * 0.042 - up * 0.5, up)
	for motor in motors:
		var pos: Vector3 = motor.active_pos
		for t: float in [0.46, 0.62, 0.68, 0.82]:
			var arm := Vector3(pos.x * t, pos.y, pos.z * t)
			motor[t] = probe(arm - up * 0.5, up)
	return mounts_by_zone
