class_name AirportArchitectureOverhaul
extends RefCounted
## Architectural & geometry overhaul for Airport (iOS Metal 60 FPS):
## - Monumentalizes all 5 hangars with structural exterior portal ribs, partially-retracted
##   sliding hangar door leaves on overhead rails, bold hangar number signage, interior overhead
##   roof trusses, warm high-bay ceiling lights, yellow safety floor lines, and side-wall
##   maintenance racks/workstands (keeping central fly-through bore 100% unobstructed!).
## - Dresses Combat NewTerminal with architectural open-bay spandrels, fascia cornices,
##   rooftop mechanical penthouses, illuminated interior ceiling lights, and signage
##   (ZERO windows / ZERO glass — all facade bays remain open fly-through cutouts!).
## - Grounds FuelTanks, WaterTower, and RadarStation bases with concrete plinth collars
##   and removes flat glass panels on FSProp_airport_* structures so openings stay flyable.


static func build_all(level: Node3D, surface_h: Callable, mats: Dictionary,
		hangar_specs: Array[Dictionary], is_fictional_terminal: bool) -> void:
	if level == null or not is_instance_valid(level):
		return
	if level.get_node_or_null("AirportArchitectureOverhaul") != null:
		return
	var root := Node3D.new()
	root.name = "AirportArchitectureOverhaul"
	level.add_child(root)

	_enrich_hangars(root, surface_h, mats, hangar_specs)
	if not is_fictional_terminal:
		_dress_combat_terminal(root, surface_h, mats)
	_ground_industrial_pedestals(root, surface_h, mats)
	_strip_blocking_glass_and_weather_fsprops(level, mats)


# Shadowless localized fill under the ceiling fixtures. Distance fade keeps
# lights outside the current bay out of the phone renderer's light list.
static func _bay_light(parent: Node3D, pos: Vector3, radius: float) -> void:
	var light := OmniLight3D.new()
	light.name = "BayLight"
	light.position = pos
	light.light_color = Color(1.0, 0.90, 0.76)
	light.light_energy = 0.62
	light.light_specular = 0.25
	light.omni_range = radius
	light.omni_attenuation = 0.72
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 38.0
	light.distance_fade_length = 22.0
	parent.add_child(light)


static func _enrich_hangars(root: Node3D, surface_h: Callable, mats: Dictionary,
		hangar_specs: Array[Dictionary]) -> void:
	var steel_xfs: Array[Transform3D] = []
	var door_xfs: Array[Transform3D] = []
	var light_xfs: Array[Transform3D] = []
	var rack_parts := {}
	var detail_xfs: Array[Transform3D] = []
	var detail_cols: Array[Color] = []

	var yellow_stripe := Color(0.88, 0.68, 0.14)
	var hazard_orange := Color(0.76, 0.34, 0.12)
	var tool_blue := Color(0.18, 0.34, 0.48)
	var rack_grey := Color(0.32, 0.34, 0.36)
	var sign_dark := Color(0.12, 0.16, 0.21)

	for hi: int in range(hangar_specs.size()):
		var spec: Dictionary = hangar_specs[hi]
		var p2: Vector2 = spec["pos"] as Vector2
		var yaw: float = float(spec["yaw"])
		var sc: float = float(spec["scale"])
		var gy: float = float(surface_h.call(p2.x, p2.y))
		var h_xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p2.x, gy, p2.y))

		for side in [-1.0, 1.0]:
			_bay_light(root, h_xf * (Vector3(side * 9.0, 5.2, 0.0) * sc), 12.0 * sc)

		# Hangar.glb local extents (scaled by sc):
		#   X in [-21*sc .. +21*sc] (open fly-through gates at +-21*sc)
		#   Z in [-13*sc .. +13*sc] (side walls at +-13*sc)
		#   Gate lintel Y ~ 6.35*sc, roof apex Y ~ 10.2*sc
		var half_len: float = 21.0 * sc
		var half_w: float = 13.0 * sc
		var lintel_y: float = 6.35 * sc
		var eave_y: float = 6.55 * sc
		var apex_y: float = 9.85 * sc

		# 1. Exterior monumental portal frame ribs & overhead sliding door tracks at BOTH ends.
		for end_sgn: float in [-1.0, 1.0]:
			var gx: float = end_sgn * (half_len + 0.26)
			# Heavy steel header beam & door rail track flush under the gable overhang.
			steel_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.75, 0.65, half_w * 1.94)),
					Vector3(gx, lintel_y + 0.15, 0.0)))
			# Corner portal box piers flush under the roofline eave (zero roof poke-through!).
			for side_sgn: float in [-1.0, 1.0]:
				steel_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.95, eave_y, 1.15)),
						Vector3(gx, eave_y * 0.5, side_sgn * (half_w - 0.50))))
				# Partially retracted giant corrugated hangar door leaf parked neatly on each jamb
				# (leaves ~16.5*sc = 22 m central fly-through opening 100% clear!).
				var leaf_w: float = 3.2 * sc
				door_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.42, lintel_y - 0.15, leaf_w)),
						Vector3(gx + end_sgn * 0.36, (lintel_y - 0.15) * 0.5 + 0.05, side_sgn * (half_w - leaf_w * 0.5 - 0.35))))
				# Yellow-black gate jamb bumper markings.
				detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.55, 2.2, 0.42)),
						Vector3(gx + end_sgn * 0.35, 1.10, side_sgn * (half_w - leaf_w - 0.55))))
				detail_cols.append(yellow_stripe)

			# Dark aviation fascia plaque above gate with crisp HANGAR 01..05 signage.
			var board_y: float = lintel_y + 1.55 * sc
			detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.28, 1.65 * sc, 9.6 * sc)),
					Vector3(gx + end_sgn * 0.25, board_y, 0.0)))
			detail_cols.append(sign_dark)
			detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.32, 0.16 * sc, 9.6 * sc)),
					Vector3(gx + end_sgn * 0.28, board_y - 0.78 * sc, 0.0)))
			detail_cols.append(yellow_stripe)

			var lbl := Label3D.new()
			lbl.name = "HangarSign_%d_%s" % [hi + 1, "P" if end_sgn > 0.0 else "N"]
			lbl.text = "HANGAR 0%d" % (hi + 1)
			lbl.font_size = 96
			lbl.pixel_size = 0.0155 * sc
			lbl.outline_size = 4
			lbl.outline_modulate = Color(0.04, 0.06, 0.09)
			lbl.modulate = Color(0.95, 0.93, 0.88)
			lbl.transform = h_xf * Transform3D(Basis(Vector3.UP, PI * 0.5 if end_sgn > 0.0 else -PI * 0.5),
					Vector3(gx + end_sgn * 0.46, board_y + 0.05, 0.0))
			root.add_child(lbl)

		# 2. Interior structural steel ceiling trusses & warm high-bay sodium light panels (every bay!).
		for ti: int in range(5):
			var tx: float = lerpf(-half_len * 0.76, half_len * 0.76, float(ti) / 4.0)
			# Horizontal overhead steel tie-beam kept strictly inside sloped roof envelope (no poke-through!).
			steel_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.42, 0.48, half_w * 1.72)),
					Vector3(tx, lintel_y + 0.15, 0.0)))
			steel_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.36, apex_y - lintel_y - 0.55, 0.36)),
					Vector3(tx, (lintel_y + apex_y) * 0.5, 0.0)))
			# High-bay warm sodium lighting fixtures hanging cleanly at lintel level (never blocking bore).
			for lz: float in [-half_w * 0.44, 0.0, half_w * 0.44]:
				light_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(2.8, 0.22, 0.85)),
						Vector3(tx, lintel_y - 0.05, lz)))

		var walls := root.get_parent().get_node_or_null(String(spec.name) + "_Walls") as StaticBody3D
		# 3. Interior safety floor clearance stripes + side-wall maintenance gantries, workbenches,
		#    tool cabinets & hydraulic service jacks (strictly tucked at |Z| >= half_w - 2.6 m!).
		for side_sgn: float in [-1.0, 1.0]:
			# Continuous yellow floor clearance boundary stripe marking central taxiway bay.
			detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(half_len * 1.92, 0.05, 0.36)),
					Vector3(0.0, 0.03, side_sgn * (half_w - 3.6))))
			detail_cols.append(yellow_stripe)

			# Side-wall steel maintenance catwalk / storage racks + tool cabinets.
			var wz: float = side_sgn * (half_w - 1.55)
			if not walls:
				detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(half_len * 1.45, 0.24, 2.0)),
						Vector3(0.0, 3.2, wz)))
				detail_cols.append(rack_grey)
			for ri: int in range(6):
				var rx: float = lerpf(-half_len * 0.70, half_len * 0.70, float(ri) / 5.0)
				if walls:
					# Each rack bay, post and cabinet falls with its own cladding.
					rx = (float(ri) - 2.5) * 7.0 * sc
					for part: CollisionShape3D in walls.get_children():
						if absf(part.position.x - rx) < 0.1 and signf(part.position.z) == side_sgn:
							rack_parts[part] = detail_xfs.size()
							break
					detail_xfs.append(h_xf * Transform3D(Basis.from_scale(Vector3(6.9 * sc, 0.24, 2.0)),
							Vector3(rx, 3.2, wz)))
					detail_cols.append(rack_grey)
				# Vertical rack support posts grounded on hangar slab.
				detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.24, 3.3, 0.24)),
						Vector3(rx, 1.65, side_sgn * (half_w - 2.45))))
				detail_cols.append(rack_grey)
				# Tool cabinets, spare parts crates & aviation service carts tucked along walls.
				if ri % 2 == 0:
					detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(2.8, 1.65, 1.35)),
							Vector3(rx + 1.6, 0.82, wz)))
					detail_cols.append(tool_blue if (ri + hi) % 2 == 0 else hazard_orange)
				else:
					detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(3.4, 1.15, 1.55)),
							Vector3(rx + 1.6, 0.58, wz)))
					detail_cols.append(rack_grey)

		# Central floor nose-wheel centerline guide stripe running cleanly through the hangar bore.
		detail_xfs.append(h_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(half_len * 2.15, 0.05, 0.34)),
				Vector3(0.0, 0.03, 0.0)))
		detail_cols.append(yellow_stripe)

	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	# Visibility is evaluated from each shared batch's center, not the nearest
	# instance. Include both approaches to the outer hangars in every batch.
	const HANGAR_RANGE := 960.0
	_spawn_mm(root, "HangarSteelTrusses_MM", cube, steel_xfs, mats.get("HangarPaintedFrame", mats.get("DarkSteel")), HANGAR_RANGE)
	_spawn_mm(root, "HangarSlidingDoors_MM", cube, door_xfs, mats.get("HangarPaintedCladding", mats.get("ConcreteDark")), HANGAR_RANGE)

	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(1.0, 0.92, 0.74, 1.0)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.84, 0.52)
	lmat.emission_energy_multiplier = 1.05
	lmat.roughness = 0.22
	_spawn_mm(root, "HangarBayLights_MM", cube, light_xfs, lmat, HANGAR_RANGE)

	var dmat := StandardMaterial3D.new()
	dmat.vertex_color_use_as_albedo = true
	dmat.roughness = 0.62
	dmat.metallic = 0.24
	_spawn_colored_mm(root, "HangarInteriorDetail_MM", cube, detail_xfs, detail_cols, dmat, HANGAR_RANGE)
	# The low/eco vegetation limit would otherwise hide the entire batch
	# while the player is still inside hangar 4 or 5.
	for batch_name in ["HangarSteelTrusses_MM", "HangarSlidingDoors_MM", "HangarBayLights_MM", "HangarInteriorDetail_MM"]:
		root.get_node(batch_name).set_meta(&"keep_visibility_range", true)
	for part in rack_parts:
		part.set_meta(&"field_trim", [root.get_node("HangarInteriorDetail_MM"), rack_parts[part], 3])
	print("[AirportOverhaul] monumentalized %d hangars with trusses, doors, signage & interior bays" % hangar_specs.size())


static func _dress_combat_terminal(root: Node3D, surface_h: Callable, mats: Dictionary) -> void:
	# Enriches Combat NewTerminal with crisp structural roof fascia, mechanical penthouses,
	# warm interior lighting, and terminal signage — ZERO windows/glass so all bays stay flyable!
	var apron_y: float = float(surface_h.call(44.0, 78.0))
	for x in [-2.0, 44.0, 90.0]:
		_bay_light(root, Vector3(x, apron_y + 6.0, 78.0), 14.0)
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE

	var steel_xfs: Array[Transform3D] = []
	var light_xfs: Array[Transform3D] = []
	var accent_xfs: Array[Transform3D] = []
	var accent_cols: Array[Color] = []

	# Architectural roofline fascia trim & rooftop mechanical penthouses on NewTerminal (x in [-24..112], z in [52..104], y ~ 19.5m).
	var cx: float = 44.0
	var cz: float = 78.0
	var tw: float = 138.0
	var td: float = 52.0
	var roof_y: float = apron_y + 19.2

	for sz: float in [-1.0, 1.0]:
		steel_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(tw + 2.0, 1.35, 0.85)),
				Vector3(cx, roof_y, cz + sz * (td * 0.5 + 0.3))))
		accent_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(tw, 0.28, 0.14)),
				Vector3(cx, roof_y - 0.55, cz + sz * (td * 0.5 + 0.78))))
		accent_cols.append(Color(0.86, 0.64, 0.18))
	for sx: float in [-1.0, 1.0]:
		steel_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 1.35, td + 2.0)),
				Vector3(cx + sx * (tw * 0.5 + 0.3), roof_y, cz)))
		# Grounded rooftop HVAC mechanical boxes.
		steel_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(24.0, 3.4, 14.0)),
				Vector3(cx + sx * 36.0, roof_y + 1.8, cz)))

	# Airside signboard mounted cleanly proud of north HeroFacade (zero girder Z-clipping!).
	accent_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(58.0, 4.5, 0.45)),
			Vector3(cx, roof_y + 1.8, cz - td * 0.5 - 2.35)))
	accent_cols.append(Color(0.11, 0.15, 0.20))

	var lbl := Label3D.new()
	lbl.name = "CombatTerminalSign"
	lbl.text = "TERMINAL A  ·  DEPARTURES"
	lbl.font_size = 96
	lbl.pixel_size = 0.032
	lbl.outline_size = 5
	lbl.outline_modulate = Color(0.04, 0.06, 0.09)
	lbl.modulate = Color(0.94, 0.92, 0.88)
	lbl.position = Vector3(cx, roof_y + 1.9, cz - td * 0.5 - 2.62)
	lbl.rotation.y = PI
	root.add_child(lbl)

	# Warm interior concourse light strips along underside of upper deck (zero collision).
	for gx: int in range(-12, 102, 18):
		light_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(10.0, 0.14, 0.65)),
				Vector3(float(gx), apron_y + 6.4, cz)))
		light_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(10.0, 0.14, 0.65)),
				Vector3(float(gx), apron_y + 12.6, cz)))

	_spawn_mm(root, "CombatTerminalSteel_MM", cube, steel_xfs, mats.get("DarkSteel", mats.get("ConcreteDark")), 1400.0)
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.98, 0.92, 0.80, 1.0)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.88, 0.68)
	lmat.emission_energy_multiplier = 0.95
	_spawn_mm(root, "CombatTerminalLights_MM", cube, light_xfs, lmat, 820.0)
	var amat := StandardMaterial3D.new()
	amat.vertex_color_use_as_albedo = true
	amat.roughness = 0.48
	amat.metallic = 0.25
	_spawn_colored_mm(root, "CombatTerminalAccents_MM", cube, accent_xfs, accent_cols, amat, 1200.0)


static func _ground_industrial_pedestals(root: Node3D, surface_h: Callable, mats: Dictionary) -> void:
	# Ensures FuelTanks, WaterTower, and RadarStation bases have solid buried concrete foundation
	# plinths extending well below terrain undulations (zero visible ground gaps at sloped joints!).
	var pad_xfs: Array[Transform3D] = []
	for spec in [
		[Vector2(250.0, -300.0), Vector3(38.0, 1.4, 33.0), 0.3],    # FuelTanks containment bund slab
		[Vector2(320.0, -340.0), Vector3(11.5, 1.4, 11.5), 0.0],    # WaterTower foundation plinth
		[Vector2(300.0, -80.0),  Vector3(18.5, 1.2, 16.0), 0.4],    # RadarStation east pad
		[Vector2(-215.0, -235.0), Vector3(18.5, 1.2, 16.0), -0.65], # RadarStation west pad
		[Vector2(-350.0, 120.0), Vector3(18.0, 1.2, 13.5), 0.4],    # Substation concrete plinth
	]:
		var p2: Vector2 = spec[0] as Vector2
		var sz: Vector3 = spec[1] as Vector3
		var yaw: float = float(spec[2])
		var gy: float = float(surface_h.call(p2.x, p2.y))
		# Top sits flush at gy + 0.08, extending 1.1..1.3 m underground to eliminate any slope gap.
		pad_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(sz),
				Vector3(p2.x, gy - sz.y * 0.5 + 0.08, p2.y)))

	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	_spawn_mm(root, "AirportIndustrialPlinths_MM", cube, pad_xfs, mats.get("ConcreteDark", mats.get("Concrete")), 1100.0)


static func _strip_blocking_glass_and_weather_fsprops(level: Node3D, mats: Dictionary) -> void:
	# Removes flat cyan glass panes on FSProp_airport_* & building BrokenGlass meshes so EVERY
	# architectural opening is a clean open fly-through cutout (per user requirement)!
	var hidden_glass: int = 0
	for node: Node in level.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm: String = String(mi.name)
		# Skip LightMast lamp housings (those are small floodlight bulbs, not building windows).
		if nm.begins_with("LightMast"):
			continue
		var hide_mi: bool = false
		if nm.ends_with("_BrokenGlass") and (nm.begins_with("NewTerminal") or nm.begins_with("HeroFacade")
				or nm.begins_with("ControlTower") or nm.begins_with("Substation") or nm.begins_with("WatchTower")):
			hide_mi = true
		else:
			for s: int in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.get_active_material(s)
				if sm == null:
					continue
				var ml: String = String(sm.resource_name).to_lower()
				if ml == "glass" or ml == "m_glass" or ml == "m_glass_dark":
					hide_mi = true
					break
				elif ml == "concrete" or ml == "m_concrete":
					var pnode: Node = mi.get_parent()
					if pnode != null and String(pnode.name) == "Visual":
						var conc_m: Material = mats.get("Concrete", null)
						if conc_m != null:
							mi.set_surface_override_material(s, conc_m)
		if hide_mi:
			mi.visible = false
			for ch: Node in mi.get_children():
				if ch is StaticBody3D:
					(ch as StaticBody3D).collision_layer = 0
					(ch as StaticBody3D).collision_mask = 0
			hidden_glass += 1
	if hidden_glass > 0:
		print("[AirportOverhaul] opened %d building/prop window panes into glass-free fly-through cutouts" % hidden_glass)


static func _spawn_mm(parent: Node3D, node_name: String, mesh: Mesh,
		xfs: Array[Transform3D], mat: Material, vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	if mat != null:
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
	for i: int in range(xfs.size()):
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
