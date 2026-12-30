## Split the normalized GLB once per model. Moving attachments use their own pivots.
extends RefCounted

const FRAME := 0
const CAB := 1
const LEFT := 2
const RIGHT := 3
const BACK := 4
const COUNT := 5
const IMPULSES := [Vector3.ZERO, Vector3(4, 9, -7), Vector3(-9, 7, 1),
		Vector3(9, 9, 2), Vector3(-3, 8, 8)]
static var _models := {}


static func clear_cache() -> void:
	_models.clear()


static func _is_body(part: MeshInstance3D) -> bool:
	if part.mesh == null or part.name.begins_with("GradPack_") or part.name == &"RadarDish":
		return false
	var parent := part.get_parent()
	while parent != null and parent.name != &"Model":
		if parent.name in [&"CopeCage", &"MainRotor", &"TailRotor", &"Turret", &"TurretMount", &"GunTurret"]:
			return false
		parent = parent.get_parent()
	return true


static func prepare(model: Node3D, box: Vector3) -> void:
	var key: String = model.get_meta("source_glb")
	if _models.has(key) or DisplayServer.get_name() == "headless":
		return
	var groups: Array[PackedVector3Array] = []
	for i in COUNT:
		groups.append(PackedVector3Array())
	var inv := (model.get_parent() as Node3D).global_transform.affine_inverse()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not _is_body(part):
			continue
		var faces := (inv * part.global_transform) * part.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			_partition(groups, box, faces[i], faces[i + 1], faces[i + 2])
	var pieces: Array[ArrayMesh] = []
	for section in COUNT:
		var vertices := groups[section]
		if vertices.is_empty():
			pieces.append(null)
			continue
		var color := Color("292725") if section == FRAME else Color("303529")
		pieces.append(DestructionFx.fragment_mesh(vertices, color))
	_models[key] = pieces


## Large, flat truck panels use just two triangles. Subdivide long edges at
## load time to keep the torn edges local to the appropriate body section.
static func _partition(groups: Array[PackedVector3Array], box: Vector3,
		a: Vector3, b: Vector3, c: Vector3) -> void:
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	if maxf(ab, maxf(bc, ca)) > 1.44:
		if bc >= ab and bc >= ca:
			var mid := b.lerp(c, 0.5)
			_partition(groups, box, a, b, mid)
			_partition(groups, box, a, mid, c)
		elif ca > ab:
			var mid := c.lerp(a, 0.5)
			_partition(groups, box, b, c, mid)
			_partition(groups, box, b, mid, a)
		else:
			var mid := a.lerp(b, 0.5)
			_partition(groups, box, c, a, mid)
			_partition(groups, box, c, mid, b)
		return
	var center := (a + b + c) / 3.0
	var section := FRAME
	if center.y > box.y * 0.38:
		if center.z < -box.z * 0.14:
			section = CAB
		elif center.z > box.z * 0.32:
			section = BACK
		else:
			section = LEFT if center.x < 0.0 else RIGHT
	groups[section].append(a)
	groups[section].append(b)
	groups[section].append(c)


static func break_apart(unit: Node3D, model: Node3D, ground: float) -> void:
	var pieces: Array = _models.get(model.get_meta("source_glb", ""), [])
	if pieces.is_empty() or not DestructionFx.has_fragment_room(unit, COUNT - 1):
		return
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if _is_body(part):
			part.hide()
	for i in COUNT:
		if pieces[i] == null:
			continue
		var section := MeshInstance3D.new()
		section.mesh = pieces[i]
		section.name = "WreckSection%d" % i
		section.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		unit.add_child(section)
		if i != FRAME:
			var pad := section.mesh.get_aabb().size.y * unit.global_basis.y.length() * 0.45
			DestructionFx.detach(unit, section, ground, IMPULSES[i], pad)
