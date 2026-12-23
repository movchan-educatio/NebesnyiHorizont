extends RefCounted

## Fictional modular architecture for the non-combat freestyle game environment.
## Reuses project PBR materials; each solid box has an identical collision shape.

static func build(parent: Node3D, footprint: Rect2, surface_h: Callable, materials: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "FreestyleTerminal"
	parent.add_child(root)
	var center := footprint.get_center()
	var min_ground := float(surface_h.call(center.x, center.y))
	var max_ground := min_ground
	for xx in [footprint.position.x, center.x, footprint.end.x]:
		for zz in [footprint.position.y, center.y, footprint.end.y]:
			var ground := float(surface_h.call(float(xx), float(zz)))
			min_ground = minf(min_ground, ground)
			max_ground = maxf(max_ground, ground)
	root.position = Vector3(center.x, max_ground + 0.06, center.y)

	var groups: Dictionary = {}
	var collider := StaticBody3D.new()
	collider.name = "ArchitectureCollision"
	collider.collision_layer = 1
	collider.collision_mask = 1
	root.add_child(collider)
	var width := footprint.size.x
	var depth := footprint.size.y
	var half_w := width * 0.5
	var half_d := depth * 0.5
	var story := 13.5
	var roof_y := story * 3.0
	var atrium_w := width * 0.32
	var atrium_d := depth * 0.40
	var foundation_h := maxf(0.8, max_ground - min_ground + 0.3)
	_box(groups, collider, Vector3(0.0, -foundation_h * 0.5, 0.0),
			Vector3(width, foundation_h, depth), "ConcreteSlab")

	# Four open galleries on each elevated level; no central slab in the atrium.
	var side_w := (width - atrium_w) * 0.5
	var side_d := (depth - atrium_d) * 0.5
	for level in range(1, 4):
		var y := story * float(level)
		var key := "ConcreteDark" if level == 3 else "ConcreteSlab"
		var height := 0.85 if level == 3 else 0.70
		for sign_x in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sign_x) * (atrium_w + side_w) * 0.5, y, 0.0),
					Vector3(side_w, height, depth), key)
		for sign_z in [-1.0, 1.0]:
			_box(groups, collider, Vector3(0.0, y, float(sign_z) * (atrium_d + side_d) * 0.5),
					Vector3(atrium_w, height, side_d), key)

	# Regular architectural bays, open on every exterior side.
	var x_bays := ceili((width - 5.0) / 26.0)
	var z_bays := ceili((depth - 5.0) / 26.0)
	for i in range(x_bays + 1):
		var x := lerpf(-half_w + 2.5, half_w - 2.5, float(i) / float(x_bays))
		for sign_z in [-1.0, 1.0]:
			_box(groups, collider, Vector3(x, roof_y * 0.5, float(sign_z) * (half_d - 2.5)),
					Vector3(2.4, roof_y, 2.4), "ConcreteLight")
	for i in range(1, z_bays):
		var z := lerpf(-half_d + 2.5, half_d - 2.5, float(i) / float(z_bays))
		for sign_x in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sign_x) * (half_w - 2.5), roof_y * 0.5, z),
					Vector3(2.4, roof_y, 2.4), "ConcreteLight")
	for sign_x in [-1.0, 1.0]:
		for sign_z in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sign_x) * atrium_w * 0.5, roof_y * 0.5,
					float(sign_z) * atrium_d * 0.5), Vector3(2.7, roof_y, 2.7), "Concrete")

	# Broad architectural fascia along slab edges, not across open facade bays.
	for level in range(1, 4):
		var y := story * float(level) + 0.18
		for sign_z in [-1.0, 1.0]:
			_box(groups, collider, Vector3(0.0, y, float(sign_z) * (half_d - 0.18)),
					Vector3(width, 0.65, 0.35), "DarkSteel")
		for sign_x in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sign_x) * (half_w - 0.18), y, 0.0),
					Vector3(0.35, 0.65, depth), "DarkSteel")

	# Batch identical geometry by material rather than duplicating Mesh resources.
	for key in groups.keys():
		var transforms: Array = groups[key]
		var batch := MultiMeshInstance3D.new()
		batch.name = "Batch_" + str(key)
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = transforms.size()
		for i in range(transforms.size()):
			multimesh.set_instance_transform(i, transforms[i])
		batch.multimesh = multimesh
		batch.material_override = materials.get(key, materials.get("Concrete"))
		root.add_child(batch)
	root.set_meta("footprint", footprint)
	root.set_meta("solid_pieces", collider.find_children("*", "CollisionShape3D", false, false).size())
	return root


static func _box(groups: Dictionary, collider: StaticBody3D, center: Vector3, size: Vector3, key: String) -> void:
	if not groups.has(key):
		groups[key] = []
	var transforms: Array = groups[key]
	transforms.append(Transform3D(Basis.IDENTITY.scaled(size), center))
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = center
	collider.add_child(cs)
	# Occlude only the opaque slab itself, never the atrium or the open facade.
	if center.y > 0.0 and size.y <= 0.9 and size.x > 10.0 and size.z > 10.0:
		var occ := OccluderInstance3D.new()
		var box_occ := BoxOccluder3D.new()
		box_occ.size = size - Vector3(0.06, 0.06, 0.06)
		occ.occluder = box_occ
		occ.position = center
		collider.add_child(occ)
