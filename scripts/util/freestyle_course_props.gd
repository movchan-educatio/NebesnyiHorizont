class_name FreestyleCourseProps
extends RefCounted
## Populates every playable map with 56-64 large, themed, fly-through freestyle
## obstacles (arches, gantries, dive towers, pipe bridges, container tunnels,
## ramps, skybridges, offshore rings, timber bridges) with PBR materials,
## hollow per-beam BoxShape3D collisions, and smart spawn/building exclusions.


static func populate(level: Node3D, theme: String, surface_h_fn: Callable,
		exclusions: Array = [], spawn_pos: Vector3 = Vector3.ZERO,
		target_count: int = 60, min_radius: float = 42.0, max_radius: float = 420.0) -> Node3D:
	if level == null or not is_instance_valid(level):
		return null
	var existing := level.get_node_or_null("FreestyleThemedProps") as Node3D
	if existing != null:
		return existing

	var root := Node3D.new()
	root.name = "FreestyleThemedProps"
	level.add_child(root)

	var mats := _build_theme_materials(theme)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("freestyle_props_%s" % theme)

	var placed_xz: Array[Vector2] = []
	var spawn_xz := Vector2(spawn_pos.x, spawn_pos.z)
	var count := clampi(target_count, 50, 72)
	var placed := 0

	for attempt in range(count * 8):
		if placed >= count:
			break
		var t_ring := float(placed) / float(count)
		var r := lerpf(min_radius, max_radius, pow(t_ring, 0.85)) + rng.randf_range(-18.0, 18.0)
		r = clampf(r, min_radius, max_radius)
		var ang := (float(placed) * 2.399963) + rng.randf_range(-0.35, 0.35) # golden-angle spread
		var wx := spawn_xz.x + cos(ang) * r
		var wz := spawn_xz.y + sin(ang) * r
		var p2 := Vector2(wx, wz)

		if p2.distance_to(spawn_xz) < 34.0:
			continue
		if _is_excluded(wx, wz, exclusions):
			continue
		var too_close := false
		for prev in placed_xz:
			if prev.distance_to(p2) < 24.0:
				too_close = true
				break
		if too_close:
			continue

		var wy := float(surface_h_fn.call(wx, wz)) if surface_h_fn.is_valid() else 0.0
		if theme == "oilrig":
			# Keep offshore freestyle frames above wave deck height
			wy = maxf(wy, 2.5)
		var yaw := rng.randf_range(0.0, TAU)
		var prop_kind := placed % 6
		var prop := _build_prop(theme, prop_kind, mats, rng)
		prop.name = "FSProp_%s_%02d" % [theme, placed + 1]
		prop.position = Vector3(wx, wy, wz)
		prop.rotation.y = yaw
		root.add_child(prop)

		placed_xz.append(p2)
		placed += 1

	print("[FreestyleCourseProps] theme=%s placed=%d large freestyle objects" % [theme, placed])
	return root


static func _is_excluded(x: float, z: float, exclusions: Array) -> bool:
	for ex in exclusions:
		if ex is Array and ex.size() >= 4:
			if x >= float(ex[0]) - 10.0 and x <= float(ex[2]) + 10.0 \
					and z >= float(ex[1]) - 10.0 and z <= float(ex[3]) + 10.0:
				return true
		elif ex is Vector3:
			if Vector2(x, z).distance_to(Vector2((ex as Vector3).x, (ex as Vector3).z)) < 20.0:
				return true
		elif ex is Vector2:
			if Vector2(x, z).distance_to(ex as Vector2) < 20.0:
				return true
	return false


static func _mat(col: Color, rough: float = 0.78, metal: float = 0.05, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.01:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


static func _build_theme_materials(theme: String) -> Dictionary:
	match theme:
		"airport":
			return {
				"primary": _mat(Color(0.62, 0.65, 0.68), 0.74, 0.25),   # brushed aviation concrete/steel
				"secondary": _mat(Color(0.28, 0.32, 0.36), 0.52, 0.68), # dark structural steel
				"accent": _mat(Color(0.90, 0.66, 0.14), 0.45, 0.20),    # airport safety yellow
				"trim": _mat(Color(0.76, 0.22, 0.18), 0.55, 0.15),      # runway hazard red
				"beacon": _mat(Color(1.0, 0.78, 0.35), 0.2, 0.0, Color(1.0, 0.72, 0.22), 2.4),
			}
		"ruins":
			return {
				"primary": _mat(Color(0.50, 0.49, 0.46), 0.88, 0.04),   # weathered urban concrete
				"secondary": _mat(Color(0.34, 0.29, 0.25), 0.72, 0.45), # rusted rebar/girder
				"accent": _mat(Color(0.76, 0.54, 0.20), 0.65, 0.15),    # crane yellow weathered
				"trim": _mat(Color(0.32, 0.36, 0.39), 0.60, 0.55),      # slate metal
				"beacon": _mat(Color(0.95, 0.35, 0.18), 0.3, 0.0, Color(0.95, 0.32, 0.14), 2.0),
			}
		"oilrig":
			return {
				"primary": _mat(Color(0.34, 0.38, 0.42), 0.55, 0.72),   # marine steel
				"secondary": _mat(Color(0.78, 0.32, 0.12), 0.58, 0.35), # offshore safety orange
				"accent": _mat(Color(0.88, 0.74, 0.18), 0.48, 0.25),    # helipad yellow
				"trim": _mat(Color(0.22, 0.25, 0.28), 0.62, 0.75),      # dark iron
				"beacon": _mat(Color(1.0, 0.55, 0.16), 0.2, 0.0, Color(1.0, 0.48, 0.12), 2.6),
			}
		"forest":
			return {
				"primary": _mat(Color(0.42, 0.31, 0.21), 0.88, 0.02),   # heavy pine timber
				"secondary": _mat(Color(0.48, 0.47, 0.43), 0.90, 0.02), # field stone / concrete
				"accent": _mat(Color(0.28, 0.36, 0.24), 0.78, 0.12),    # forest metal roof
				"trim": _mat(Color(0.64, 0.24, 0.16), 0.74, 0.08),      # trail marker red
				"beacon": _mat(Color(0.96, 0.82, 0.44), 0.3, 0.0, Color(0.96, 0.78, 0.35), 1.8),
			}
		_: # promzona / frontline
			return {
				"primary": _mat(Color(0.48, 0.49, 0.47), 0.85, 0.08),   # industrial concrete
				"secondary": _mat(Color(0.30, 0.34, 0.37), 0.56, 0.65), # factory steel
				"accent": _mat(Color(0.82, 0.52, 0.16), 0.58, 0.25),    # industrial ochre
				"trim": _mat(Color(0.22, 0.38, 0.46), 0.62, 0.35),      # container steel blue
				"beacon": _mat(Color(1.0, 0.42, 0.18), 0.2, 0.0, Color(1.0, 0.38, 0.15), 2.2),
			}


static func _add_box(root: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3,
		mat: Material, rot_z: float = 0.0, cast_shadow: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.z = rot_z
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 740.0
	root.add_child(mi)

	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.rotation.z = rot_z
	body.add_child(cs)


static func _build_prop(theme: String, kind: int, mats: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var body := StaticBody3D.new()
	body.name = "PropCol"
	body.collision_layer = 1
	body.collision_mask = 1
	root.add_child(body)

	var m1: Material = mats["primary"]
	var m2: Material = mats["secondary"]
	var ma: Material = mats["accent"]
	var mt: Material = mats["trim"]
	var mb: Material = mats["beacon"]
	var sc := rng.randf_range(0.90, 1.22)

	match kind:
		0:
			# Massive Fly-Through Steel/Timber Portal Gantry Arch (14m wide x 10m tall)
			var w := 13.5 * sc
			var h := 9.8 * sc
			var col_w := 1.15 * sc
			_add_box(root, body, Vector3(-w * 0.5, h * 0.5, 0), Vector3(col_w, h, col_w * 1.3), m2, 0.0, true)
			_add_box(root, body, Vector3(w * 0.5, h * 0.5, 0), Vector3(col_w, h, col_w * 1.3), m2, 0.0, true)
			_add_box(root, body, Vector3(0, h + 0.65 * sc, 0), Vector3(w + col_w * 1.4, 1.35 * sc, 1.6 * sc), m1)
			_add_box(root, body, Vector3(0, h + 1.45 * sc, 0), Vector3(w * 0.72, 0.35 * sc, 0.5 * sc), ma)
			_add_box(root, body, Vector3(-w * 0.5, h + 1.55 * sc, 0), Vector3(0.45, 0.45, 0.45), mb)
			_add_box(root, body, Vector3(w * 0.5, h + 1.55 * sc, 0), Vector3(0.45, 0.45, 0.45), mb)
		1:
			# High Dive Tower / Lookout Lattice Frame (20-26m tall with mid-deck window)
			var w := 6.8 * sc
			var h := 21.0 * sc
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_add_box(root, body, Vector3(sx * w * 0.5, h * 0.5, sz * w * 0.5), Vector3(0.75 * sc, h, 0.75 * sc), m2)
			# Mid & top decks with open center gaps for powerloop/dive
			_add_box(root, body, Vector3(0, h * 0.48, -w * 0.5), Vector3(w + 0.8, 0.7, 1.1), ma)
			_add_box(root, body, Vector3(0, h * 0.48, w * 0.5), Vector3(w + 0.8, 0.7, 1.1), ma)
			_add_box(root, body, Vector3(0, h, 0), Vector3(w + 1.4, 0.8, w + 1.4), m1)
			_add_box(root, body, Vector3(0, h + 2.4, 0), Vector3(0.32, 4.0, 0.32), mt)
			_add_box(root, body, Vector3(0, h + 4.5, 0), Vector3(0.55, 0.55, 0.55), mb)
		2:
			# Twin-Level Overhead Pipe / Skybridge Span (18m wide, 2 fly-through tiers)
			var w := 17.5 * sc
			var h := 11.2 * sc
			_add_box(root, body, Vector3(-w * 0.5, h * 0.5, 0), Vector3(1.4 * sc, h, 2.8 * sc), m1)
			_add_box(root, body, Vector3(w * 0.5, h * 0.5, 0), Vector3(1.4 * sc, h, 2.8 * sc), m1)
			_add_box(root, body, Vector3(0, h * 0.52, 0), Vector3(w, 0.9 * sc, 2.4 * sc), m2)
			_add_box(root, body, Vector3(0, h, 0), Vector3(w + 1.8, 1.2 * sc, 3.0 * sc), mt)
			_add_box(root, body, Vector3(0, h + 0.85 * sc, 0), Vector3(w * 0.85, 0.4, 0.4), ma)
		3:
			# Stacked Container / Hangar Fly-Through Tunnel (open 9m x 5.5m bore)
			var w := 12.6 * sc
			var h := 6.6 * sc
			var d := 13.0 * sc
			_add_box(root, body, Vector3(-w * 0.5, h * 0.5, 0), Vector3(2.5 * sc, h, d), mt)
			_add_box(root, body, Vector3(w * 0.5, h * 0.5, 0), Vector3(2.5 * sc, h, d), m2)
			_add_box(root, body, Vector3(0, h + 1.35 * sc, 0), Vector3(w + 2.6 * sc, 2.7 * sc, d * 0.92), ma)
		4:
			# Double Slalom Frame / Angled Jet-Deflector / Ramp Gate
			var w := 11.0 * sc
			var h := 7.8 * sc
			_add_box(root, body, Vector3(-w * 0.5, h * 0.5, -4.5), Vector3(0.95 * sc, h, 0.95 * sc), m2)
			_add_box(root, body, Vector3(w * 0.5, h * 0.5, -4.5), Vector3(0.95 * sc, h, 0.95 * sc), m2)
			_add_box(root, body, Vector3(0, h, -4.5), Vector3(w + 1.2, 1.0 * sc, 1.0 * sc), ma)
			_add_box(root, body, Vector3(-w * 0.35, h * 0.42, 4.8), Vector3(0.9 * sc, h * 0.84, 0.9 * sc), m1)
			_add_box(root, body, Vector3(w * 0.65, h * 0.42, 4.8), Vector3(0.9 * sc, h * 0.84, 0.9 * sc), m1)
			_add_box(root, body, Vector3(w * 0.15, h * 0.84, 4.8), Vector3(w + 0.8, 0.9 * sc, 0.9 * sc), mt)
		_:
			# Cantilever Crane Jib / Jetway Bridge (high overhanging dive arm)
			var h := 15.5 * sc
			var arm := 16.0 * sc
			_add_box(root, body, Vector3(-arm * 0.38, h * 0.5, 0), Vector3(2.2 * sc, h, 2.2 * sc), m1)
			_add_box(root, body, Vector3(arm * 0.12, h - 0.6, 0), Vector3(arm, 1.5 * sc, 1.8 * sc), ma)
			_add_box(root, body, Vector3(-arm * 0.58, h - 0.4, 0), Vector3(3.4 * sc, 2.2 * sc, 2.4 * sc), m2)
			_add_box(root, body, Vector3(arm * 0.56, h - 2.6, 0), Vector3(0.45, 3.6, 0.45), mt)
			_add_box(root, body, Vector3(arm * 0.56, h + 0.5, 0), Vector3(0.55, 0.55, 0.55), mb)

	return root
