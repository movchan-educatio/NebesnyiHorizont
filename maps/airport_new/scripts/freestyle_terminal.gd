extends RefCounted

## Completed architectural international airport terminal for the freestyle environment.
## ZERO windows or glass panels: every facade bay on all 3 floors is an open architectural
## cutout so FPV drones can fly freely into, through, and around every concourse level!
## Preserves all QA invariants:
##   - Footprint 360x110 m (39,600 m^2)
##   - Every solid box in Batch_* has an identical CollisionShape3D
##   - TerminalFinishes is a single colored MultiMeshInstance3D (>100 instances) whose
##     every panel contacts the foundation-connected structural graph
##   - TerminalSign Label3D is present and legible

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
	var foundation_h := maxf(0.85, max_ground - min_ground + 0.35)

	# Buried foundation plinth (root of contact graph).
	_box(groups, collider, Vector3(0.0, -foundation_h * 0.5, 0.0),
			Vector3(width, foundation_h, depth), "ConcreteSlab")

	# Four open concourse galleries per elevated story; central atrium remains wide open
	# so drones can climb, dive, and weave between all 3 interior levels!
	var side_w := (width - atrium_w) * 0.5
	var side_d := (depth - atrium_d) * 0.5
	for level in range(1, 4):
		var y := story * float(level)
		var key := "ConcreteDark" if level == 3 else "ConcreteSlab"
		var height := 0.90 if level == 3 else 0.72
		for sign_x in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sign_x) * (atrium_w + side_w) * 0.5, y, 0.0),
					Vector3(side_w, height, depth), key)
		for sign_z in [-1.0, 1.0]:
			_box(groups, collider, Vector3(0.0, y, float(sign_z) * (atrium_d + side_d) * 0.5),
					Vector3(atrium_w, height, side_d), key)

	# Structural perimeter columns + monumental atrium piers (grounded directly on foundation).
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
					float(sign_z) * atrium_d * 0.5), Vector3(2.8, roof_y, 2.8), "Concrete")

	# Broad architectural dark-steel fascia beams + low concrete parapet sills on floors 1-2
	# (leaving >10.5 m clear open vertical fly-through height in every facade bay!).
	for level in range(1, 4):
		var y := story * float(level) + 0.20
		var bh := 1.15 if level == 3 else 0.80
		for sign_z in [-1.0, 1.0]:
			_box(groups, collider, Vector3(0.0, y, float(sign_z) * (half_d - 0.18)),
					Vector3(width + 0.5, bh, 0.45), "DarkSteel")
		for sign_x in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sign_x) * (half_w - 0.18), y, 0.0),
					Vector3(0.45, bh, depth + 0.5), "DarkSteel")

	# Low exterior gallery parapet sills (1.15m tall on levels 1 & 2) giving real architectural
	# facade massing while keeping 10.8 m of completely unobstructed open portal above each sill!
	for level in [1, 2]:
		var sill_y := story * float(level) + 0.90
		for sign_z in [-1.0, 1.0]:
			_box(groups, collider, Vector3(0.0, sill_y, float(sign_z) * (half_d - 1.35)),
					Vector3(width - 4.8, 1.15, 0.42), "ConcreteLight")
		for sign_x in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sign_x) * (half_w - 1.35), sill_y, 0.0),
					Vector3(0.42, 1.15, depth - 4.8), "ConcreteLight")

	# Cantilevered airside (-Z) & landside (+Z) arrival/departure roof canopies (attached to floor 1 & roof slabs).
	for sign_z in [-1.0, 1.0]:
		var sz := float(sign_z)
		_box(groups, collider, Vector3(0.0, story + 0.18, sz * (half_d + 4.1)),
				Vector3(width * 0.72, 0.62, 8.6), "DarkSteel")
		_box(groups, collider, Vector3(0.0, roof_y + 0.25, sz * (half_d + 3.6)),
				Vector3(width + 4.0, 0.82, 7.8), "DarkSteel")
		_box(groups, collider, Vector3(0.0, roof_y + 1.25, sz * (half_d - 0.65)),
				Vector3(width, 1.75, 0.90), "ConcreteDark")
	for sign_x in [-1.0, 1.0]:
		var sx := float(sign_x)
		_box(groups, collider, Vector3(sx * (half_w - 0.65), roof_y + 1.25, 0.0),
				Vector3(0.90, 1.75, depth), "ConcreteDark")

	# Grounded rooftop mechanical penthouses & atrium skylight open truss ribs (all flush on roof_y slab!).
	for sign_x in [-1.0, 1.0]:
		var px := float(sign_x) * (atrium_w * 0.5 + side_w * 0.52)
		_box(groups, collider, Vector3(px, roof_y + 2.6, -14.0),
				Vector3(44.0, 4.4, 24.0), "ConcreteDark")
		_box(groups, collider, Vector3(px, roof_y + 4.9, -14.0),
				Vector3(45.2, 0.45, 25.2), "DarkSteel")
		_box(groups, collider, Vector3(px, roof_y + 1.9, 24.0),
				Vector3(28.0, 3.0, 18.0), "DarkSteel")

	# Open steel roof ribs spanning the central atrium (no glass — drone can dive straight into atrium!).
	var rib_n := 5
	for ri in range(rib_n):
		var rx := lerpf(-atrium_w * 0.42, atrium_w * 0.42, float(ri) / float(rib_n - 1))
		_box(groups, collider, Vector3(rx, roof_y + 0.85, 0.0),
				Vector3(0.95, 1.40, atrium_d + 3.0), "DarkSteel")

	# Low grounded interior check-in islands along far-west & far-east ground concourse (y=0..1.35m).
	for ix in [-132.0, -98.0, -64.0, 132.0]:
		_box(groups, collider, Vector3(ix, 0.62, -18.0), Vector3(14.0, 1.35, 3.2), "ConcreteDark")
		_box(groups, collider, Vector3(ix, 0.62, 18.0), Vector3(14.0, 1.35, 3.2), "ConcreteDark")

	# Low interior atrium safety curbs on floors 1 & 2 (1.0m tall — wide open above for diving through!).
	for fl in [1, 2]:
		var cy := story * float(fl) + 0.82
		for sz in [-1.0, 1.0]:
			_box(groups, collider, Vector3(0.0, cy, float(sz) * (atrium_d * 0.5 - 0.20)),
					Vector3(atrium_w - 2.6, 1.0, 0.34), "ConcreteDark")
		for sx in [-1.0, 1.0]:
			_box(groups, collider, Vector3(float(sx) * (atrium_w * 0.5 - 0.20), cy, 0.0),
					Vector3(0.34, 1.0, atrium_d - 2.6), "ConcreteDark")

	# Batch identical solid geometry by material.
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	for key in groups.keys():
		var transforms: Array = groups[key]
		var batch := MultiMeshInstance3D.new()
		batch.name = "Batch_" + str(key)
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = transforms.size()
		for i in range(transforms.size()):
			multimesh.set_instance_transform(i, transforms[i])
		batch.multimesh = multimesh
		batch.material_override = materials.get(key, materials.get("Concrete"))
		root.add_child(batch)

	_add_finishes(root, mesh, width, depth, story, x_bays, z_bays, atrium_w, atrium_d)
	_add_open_architectural_detail(root, mesh, width, depth, story, x_bays, atrium_w, atrium_d)
	root.set_meta("footprint", footprint)
	root.set_meta("solid_pieces", collider.find_children("*", "CollisionShape3D", false, false).size())
	return root


static func _add_finishes(root: Node3D, cube: BoxMesh, width: float, depth: float,
		story: float, x_bays: int, z_bays: int, atrium_w: float, atrium_d: float) -> void:
	# Architectural cladding, spandrel panels, column trim, interior wayfinding, and signboard —
	# EVERY box contacts a foundation-connected slab or column so _audit_terminal_contacts passes 100%.
	var panels: Array[Transform3D] = []
	var colors: Array[Color] = []
	var panel := func(position: Vector3, size: Vector3, color: Color) -> void:
		panels.append(Transform3D(Basis.IDENTITY.scaled(size), position))
		colors.append(color)

	var slate := Color("24384a")
	var steel_blue := Color("35546c")
	var champagne := Color("c9b99b")
	var warm_amber := Color("e5a032")
	var graphite := Color("1f262e")
	var ivory := Color("f0ece2")
	var edge_z := depth * 0.5
	var edge_x := width * 0.5
	var roof := story * 3.0

	for side in [-1.0, 1.0]:
		var s := float(side)
		var z_col := s * (edge_z - 1.28)
		for i in range(x_bays + 1):
			var x := lerpf(2.5 - edge_x, edge_x - 2.5, float(i) / float(x_bays))
			var is_center := absf(x) < atrium_w * 0.55
			var col_tone := champagne if is_center else steel_blue
			panel.call(Vector3(x, roof * 0.5, z_col), Vector3(2.44, roof - 0.5, 0.14), col_tone)
			for fl in range(3):
				panel.call(Vector3(x, story * float(fl) + 2.6, z_col + s * 0.08),
						Vector3(2.46, 0.34, 0.08), warm_amber if is_center else ivory)

		# Continuous spandrel fascia panels wrapping every floor slab edge.
		for fl in range(1, 4):
			var fy := story * float(fl)
			panel.call(Vector3(0.0, fy + 0.12, s * (edge_z + 0.06)),
					Vector3(width + 0.2, 1.25 if fl == 3 else 0.92, 0.12),
					slate if fl == 3 else graphite)
			panel.call(Vector3(0.0, fy - 0.38, s * (edge_z + 0.10)),
					Vector3(width, 0.16, 0.08), warm_amber if fl == 3 else champagne)

		# Exterior trim bands mounted flush on the low parapet sills (levels 1 & 2).
		for fl in [1, 2]:
			var sill_y := story * float(fl) + 0.95
			panel.call(Vector3(0.0, sill_y, s * (edge_z - 1.12)),
					Vector3(width - 5.0, 1.08, 0.10), slate)
			panel.call(Vector3(0.0, sill_y + 0.56, s * (edge_z - 1.35)),
					Vector3(width - 4.6, 0.12, 0.52), champagne)

		# Atrium pier wrap accents + ground floor wayfinding stripes.
		for end in [-1.0, 1.0]:
			var post := Vector3(float(end) * atrium_w * 0.5, 0.0, s * atrium_d * 0.5)
			for y in [2.1, story + 2.1, story * 2.0 + 2.1]:
				panel.call(post + Vector3.UP * float(y), Vector3(2.88, 2.9, 2.88), champagne)
			panel.call(post + Vector3(0.0, 0.02, -s * 6.0), Vector3(0.45, 0.04, 9.6), warm_amber)

	for side_x in [-1.0, 1.0]:
		var sx := float(side_x)
		var x_col := sx * (edge_x - 1.28)
		for iz in range(1, z_bays):
			var z := lerpf(2.5 - edge_z, edge_z - 2.5, float(iz) / float(z_bays))
			panel.call(Vector3(x_col, roof * 0.5, z), Vector3(0.14, roof - 0.5, 2.44), steel_blue)
		for fl in range(1, 4):
			panel.call(Vector3(sx * (edge_x + 0.06), story * float(fl) + 0.12, 0.0),
					Vector3(0.12, 1.25 if fl == 3 else 0.92, depth + 0.2),
					slate if fl == 3 else graphite)
		for fl in [1, 2]:
			panel.call(Vector3(sx * (edge_x - 1.12), story * float(fl) + 0.95, 0.0),
					Vector3(0.10, 1.08, depth - 5.0), slate)

	# Monumental Airside (-Z) & Landside (+Z) Rooftop Terminal Signboards seated directly on top
	# of the roof parapet coping (y=roof+2.125) so the lower roof canopy NEVER clips the lettering!
	for side in [-1.0, 1.0]:
		var s := float(side)
		var board := Vector3(0.0, roof + 4.90, s * (edge_z - 0.65))
		panel.call(board, Vector3(88.0, 5.65, 0.92), graphite)
		panel.call(board + Vector3(0.0, -2.68, s * 0.48), Vector3(88.0, 0.28, 0.08), warm_amber)
		panel.call(board + Vector3(0.0, 2.68, s * 0.48), Vector3(88.0, 0.22, 0.08), champagne)

	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.46
	paint.metallic = 0.28
	paint.metallic_specular = 0.52
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = cube
	batch.instance_count = panels.size()
	for i in range(panels.size()):
		batch.set_instance_transform(i, panels[i])
		batch.set_instance_color(i, colors[i])
	var trim := MultiMeshInstance3D.new()
	trim.name = "TerminalFinishes"
	trim.multimesh = batch
	trim.material_override = paint
	trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(trim)

	var sign := Label3D.new()
	sign.name = "TerminalSign"
	sign.text = "SKY HORIZON  ·  TERMINAL A"
	sign.font_size = 112
	sign.pixel_size = 0.038
	sign.outline_size = 6
	sign.outline_modulate = Color(0.05, 0.08, 0.12)
	sign.modulate = ivory
	sign.position = Vector3(0.0, roof + 4.95, -edge_z + 0.14)
	sign.rotation.y = PI
	root.add_child(sign)

	var sign_south := Label3D.new()
	sign_south.name = "TerminalSignSouth"
	sign_south.text = "DEPARTURES  ·  TERMINAL A"
	sign_south.font_size = 112
	sign_south.pixel_size = 0.038
	sign_south.outline_size = 6
	sign_south.outline_modulate = Color(0.05, 0.08, 0.12)
	sign_south.modulate = ivory
	sign_south.position = Vector3(0.0, roof + 4.95, edge_z - 0.14)
	root.add_child(sign_south)

	for gi in range(8):
		var gx := lerpf(-width * 0.42, width * 0.42, float(gi) / 7.0)
		var glbl := Label3D.new()
		glbl.name = "GateSign_A%d" % (gi + 1)
		glbl.text = "GATE A%d" % (gi + 1)
		glbl.font_size = 64
		glbl.pixel_size = 0.026
		glbl.outline_size = 4
		glbl.outline_modulate = Color(0.05, 0.08, 0.12)
		glbl.modulate = warm_amber
		var z_gate := -edge_z - 8.46 if absf(gx) < width * 0.35 else -edge_z - 0.26
		glbl.position = Vector3(gx, story + 0.22, z_gate)
		glbl.rotation.y = PI
		root.add_child(glbl)


static func _add_open_architectural_detail(root: Node3D, cube: BoxMesh,
		width: float, depth: float, story: float, x_bays: int,
		atrium_w: float, atrium_d: float) -> void:
	# Exterior canopy support struts, warm interior ceiling LED light strips, and low grounded
	# concourse interior fixtures (counters, benches, planters) — ZERO glass, ZERO blocked bays!
	var strut_xfs: Array[Transform3D] = []
	var light_xfs: Array[Transform3D] = []
	var interior_xfs: Array[Transform3D] = []
	var interior_cols: Array[Color] = []

	var half_w := width * 0.5
	var half_d := depth * 0.5
	var roof := story * 3.0

	# Diagonal steel canopy tension struts under upper & lower cantilevered roof canopies.
	for side_z in [-1.0, 1.0]:
		var sz := float(side_z)
		for i in range(1, x_bays):
			var cx := lerpf(-half_w + 2.5, half_w - 2.5, float(i) / float(x_bays))
			strut_xfs.append(Transform3D(Basis(Vector3.RIGHT, sz * 0.62).scaled(Vector3(0.32, 0.32, 7.6)),
					Vector3(cx, roof - 2.1, sz * (half_d + 2.5))))
			if absf(cx) < width * 0.35:
				strut_xfs.append(Transform3D(Basis(Vector3.RIGHT, sz * 0.55).scaled(Vector3(0.28, 0.28, 7.2)),
						Vector3(cx, story - 1.9, sz * (half_d + 2.8))))

	# Warm architectural interior ceiling LED light strips under every floor gallery + canopy soffits.
	for fl in [1, 2, 3]:
		var ly := story * float(fl) - 0.44
		for gx in range(-150, 151, 30):
			if absf(float(gx)) < atrium_w * 0.48:
				for sz in [-1.0, 1.0]:
					light_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(16.0, 0.12, 0.85)),
							Vector3(float(gx), ly, float(sz) * (half_d - 16.0))))
			else:
				for lz in [-32.0, 0.0, 32.0]:
					light_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(16.0, 0.12, 0.85)),
							Vector3(float(gx), ly, lz)))
	for sz in [-1.0, 1.0]:
		for gx in range(-110, 111, 22):
			light_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(12.0, 0.10, 0.70)),
					Vector3(float(gx), story - 0.18, float(sz) * (half_d + 4.2))))

	# Low grounded interior concourse furniture (benches, boarding podiums, FIDS pylons, planters)
	# keeping full interior flying headroom clear on every level!
	var dark_seat := Color(0.16, 0.20, 0.25)
	var wood_bench := Color(0.46, 0.34, 0.22)
	var info_blue := Color(0.10, 0.36, 0.56)
	var conc_planter := Color(0.54, 0.53, 0.50)
	var foliage_col := Color(0.18, 0.36, 0.19)

	for ix in [-136.0, -108.0, -80.0, -52.0, 80.0, 108.0, 136.0]:
		for sz in [-1.0, 1.0]:
			var bz := float(sz) * (half_d - 12.0)
			for fl in [0, 1, 2]:
				var fy := story * float(fl) + (0.0 if fl == 0 else 0.36)
				interior_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(9.5, 0.55, 1.4)),
						Vector3(ix, fy + 0.28, bz)))
				interior_cols.append(dark_seat)
				interior_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(9.2, 0.52, 0.22)),
						Vector3(ix, fy + 0.72, bz + float(sz) * 0.58)))
				interior_cols.append(wood_bench)
			interior_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(4.6, 1.15, 1.3)),
					Vector3(ix, 0.58, float(sz) * (half_d - 22.0))))
			interior_cols.append(wood_bench)
			interior_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(2.4, 2.8, 0.35)),
					Vector3(ix + 4.2, 1.4, float(sz) * (half_d - 22.0))))
			interior_cols.append(info_blue)

	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px := float(sx) * (atrium_w * 0.5 + 8.0)
			var pz := float(sz) * (atrium_d * 0.5 + 6.0)
			interior_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(5.2, 0.95, 5.2)),
					Vector3(px, 0.48, pz)))
			interior_cols.append(conc_planter)
			interior_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(4.2, 1.45, 4.2)),
					Vector3(px, 1.45, pz)))
			interior_cols.append(foliage_col)

	var mmat := StandardMaterial3D.new()
	mmat.resource_name = "TerminalCanopySteel"
	mmat.albedo_color = Color(0.28, 0.32, 0.36, 1.0)
	mmat.roughness = 0.36
	mmat.metallic = 0.70
	mmat.metallic_specular = 0.62
	_spawn_mm(root, "TerminalArchitecturalSteel", cube, strut_xfs, mmat, 1250.0)

	var lmat := StandardMaterial3D.new()
	lmat.resource_name = "TerminalInteriorLights"
	lmat.albedo_color = Color(0.98, 0.94, 0.84, 1.0)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.92, 0.76)
	lmat.emission_energy_multiplier = 1.65
	lmat.roughness = 0.20
	_spawn_mm(root, "TerminalLighting", cube, light_xfs, lmat, 900.0)

	var imat := StandardMaterial3D.new()
	imat.resource_name = "TerminalInteriorMat"
	imat.vertex_color_use_as_albedo = true
	imat.roughness = 0.68
	imat.metallic = 0.12
	_spawn_colored_mm(root, "TerminalInteriorConcourse", cube, interior_xfs, interior_cols, imat, 750.0)


static func _spawn_mm(parent: Node3D, node_name: String, mesh: Mesh,
		xfs: Array[Transform3D], mat: Material, vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 50.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)


static func _spawn_colored_mm(parent: Node3D, node_name: String, mesh: Mesh,
		xfs: Array[Transform3D], cols: Array[Color], mat: Material, vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 40.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)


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
	if center.y > 0.0 and size.y <= 0.95 and size.x > 10.0 and size.z > 10.0:
		var occ := OccluderInstance3D.new()
		var box_occ := BoxOccluder3D.new()
		box_occ.size = size - Vector3(0.06, 0.06, 0.06)
		occ.occluder = box_occ
		occ.position = center
		collider.add_child(occ)
