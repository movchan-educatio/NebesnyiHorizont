extends "res://sceneries/BigLevel.gd"
## Ліс (lis_forest_freestyle) — повноцінна карта BigLevel: фрістайль + всі місії.
## Географія — авторська сцена з maps/lis_forest_freestyle; усе інше (фізика,
## керування, HUD, місії, техніка, піхота) успадковується від BigLevel.

const PbrMapGraphicsScript := preload("res://scripts/util/pbr_map_graphics.gd")
const MAP_SCENE := "res://maps/lis_forest_freestyle/lis_freestyle_map.tscn"
const LisWaterMaskScript = preload("res://maps/lis_forest_freestyle/scripts/lis_water_mask.gd")
const LisRingsScript = preload("res://maps/lis_forest_freestyle/scripts/lis_freestyle_rings.gd")
const LisAaaVisualsScript := preload("res://maps/lis_forest_freestyle/scripts/lis_aaa_visuals.gd")
const DEFAULT_SPAWN := Vector3(-176.0, 9.0, 205.0)

## Маршрут із восьми зон карти (див. Spawn_Z01…Z08 у вихідній сцені).
const COURSE_WAYPOINTS := [
	Vector3(-176, 11, 205), Vector3(-160, 13, 120), Vector3(-48, 12, -45),
	Vector3(195, 42, -118), Vector3(-55, 18, -195), Vector3(-190, 26, -45),
	Vector3(226, 14, 95), Vector3(115, 17, 212),
]

var _map_instance: Node3D = null
var _water_mask: LisWaterMask = null
var _sky_fill_light: DirectionalLight3D = null
var _lis_outpost_exclusions: Array[Rect2] = []
var _lis_structure_footprints: Array[Rect2] = []
var _outer_ground := preload("res://maps/lis_forest_freestyle/scripts/lis_outer_ground.gd").new()
var _outer_mesh: ArrayMesh
var _dry_ground_accum := 0.0
var _guard_probe_ms := 0
var _guard_probe_xz := Vector2(1.0e20, 1.0e20)
var _guard_probe_y := 0.0
var _lis_materials_upgraded := false


func _map_path() -> String:
	return MAP_SCENE


func _apply_map_materials(_node: Node) -> void:
	pass


func _scatter_legacy_map(_instance: Node3D) -> void:
	pass


static func clear_static_caches() -> void:
	LisAaaVisualsScript.clear_static_caches()


func _exit_tree() -> void:
	_lis_outpost_exclusions.clear()
	_lis_structure_footprints.clear()
	_outer_mesh = null
	_outer_ground = null
	_water_mask = null
	_sky_fill_light = null
	_map_instance = null
	super._exit_tree()


func _ready() -> void:
	MAP_GROUND_SAFE = 580.0
	MAP_FLIGHT_BOUND = 660.0
	MAP_AIR_SAFE = 620.0
	_ground_y = 8.0
	set_meta("disable_procedural_grass", true)
	skip_material_upgrade = true
	super._ready()


func _on_map_instance_before_add(instance: Node) -> void:
	if instance == null:
		return
	if "defer_auto_build" in instance:
		instance.set("defer_auto_build", true)
	var scatter := instance.get_node_or_null("ScatterMultiMesh")
	if scatter != null and "defer_auto_build" in scatter:
		scatter.set("defer_auto_build", true)
	for cam in instance.find_children("FPVCamera", "Camera3D", true, false):
		var c := cam as Camera3D
		c.current = false
		c.set_process(false)
		c.set_process_unhandled_input(false)
	for we in instance.find_children("WorldEnvironment", "WorldEnvironment", true, false):
		(we as WorldEnvironment).environment = null
	for light in instance.find_children("Sun", "DirectionalLight3D", true, false):
		(light as DirectionalLight3D).visible = false


func _load_map_async() -> void:
	var en := MenuUI.is_english()
	var t_l0 := Time.get_ticks_msec()
	var t_l := t_l0
	await super._load_map_async()
	var t_sup := Time.get_ticks_msec() - t_l
	t_l = Time.get_ticks_msec()
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	var root := get_node_or_null("MapRoot")
	if root != null:
		for c in root.get_children():
			if c is Node3D and c.name == "LisFreestyleMap":
				_map_instance = c
				break
	if _map_instance != null:
		_prepare_outer_ground()
		var scatter_node := _map_instance.get_node_or_null("ScatterMultiMesh")
		if scatter_node != null and scatter_node.has_method("build_async"):
			await _yield_load_frame(54.0,
					"FOREST SCATTER…" if en else "ЛІСОВИЙ МАСИВ…")
			await scatter_node.call("build_async", Callable(self, "_maybe_yield_load"))
		if _map_instance.has_method("build_async"):
			await _yield_load_frame(58.0,
					"FOREST COLLISIONS…" if en else "ЛІСОВІ КОЛІЗІЇ…")
			await _map_instance.call("build_async", Callable(self, "_maybe_yield_load"))
		elif _map_instance.has_method("_build"):
			await _yield_load_frame(58.0,
					"FOREST SCATTER & COLLISIONS…" if en else "ЛІСОВИЙ МАСИВ ТА КОЛІЗІЇ…")
			_map_instance.call("_build")
	var t_bld := Time.get_ticks_msec() - t_l
	t_l = Time.get_ticks_msec()
	_neutralize_map_extras()
	await _yield_load_frame(63.0,
			"OUTER FOREST PERIMETER…" if en else "РОЗШИРЕНИЙ ПЕРИМЕТР ЛІСУ…")
	_build_lis_expanded_ring(false)
	if _map_instance != null and _map_instance.has_method("_add_scatter_trunk_colliders"):
		_map_instance.call("_add_scatter_trunk_colliders")
	var t_ring := Time.get_ticks_msec() - t_l
	t_l = Time.get_ticks_msec()
	get_tree().paused = false
	await get_tree().physics_frame
	await _yield_load_frame(70.0,
			"FOREST CAMP PROPS…" if en else "ТАБІРНІ ОБ'ЄКТИ ЛІСУ…")
	_build_lis_cc0_camp_props()
	var t_cc0 := Time.get_ticks_msec() - t_l
	t_l = Time.get_ticks_msec()
	await _yield_load_frame(76.0,
			"RIVER MASK & HYDROPHYSICS…" if en else "РІЧКОВА МАСКА Й ГІДРОФІЗИКА…")
	_water_mask = LisWaterMaskScript.new()
	_water_mask.build(self, _map_instance)
	_collect_lis_structure_footprints()
	var t_wat := Time.get_ticks_msec() - t_l
	t_l = Time.get_ticks_msec()
	await _yield_load_frame(80.0,
			"FOREST UNDERGROWTH & OPTICS…" if en else "ЛІСОВИЙ ПІДЛІСОК ТА ОПТИКА…")
	LisAaaVisualsScript.build_lis_aaa_pass(
			_map_instance,
			get_node_or_null("Sun") as DirectionalLight3D,
			LisWaterMaskScript.WATER_LEVEL,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())
	LisAaaVisualsScript.sync_to_sun_and_quality(
			_map_instance,
			get_node_or_null("Sun") as DirectionalLight3D,
			_weather,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())
	if _map_instance != null:
		var scatter_done := _map_instance.get_node_or_null("ScatterMultiMesh")
		if scatter_done != null and scatter_done.has_method("release_transient_build_caches"):
			scatter_done.call("release_transient_build_caches")
	var t_aaa := Time.get_ticks_msec() - t_l
	print("[LOAD_TIMING] Lis total=%dms super_load=%dms build=%dms ring=%dms cc0=%dms water=%dms aaa=%dms" % [
		Time.get_ticks_msec() - t_l0, t_sup, t_bld, t_ring, t_cc0, t_wat, t_aaa
	])
	await _yield_load_frame(82.0,
			"FINALIZING FOREST…" if en else "ФІНАЛІЗАЦІЯ ЛІСУ…")


func _load_map() -> void:
	super._load_map()
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	var root := get_node_or_null("MapRoot")
	if root != null:
		for c in root.get_children():
			if c is Node3D and c.name == "LisFreestyleMap":
				_map_instance = c
				break
	if _map_instance != null and _map_instance.has_method("_build"):
		_prepare_outer_ground()
		var scatter := _map_instance.get_node("ScatterMultiMesh")
		scatter.call("_build_sync")
		_map_instance.call("_build")
	_neutralize_map_extras()
	_build_lis_expanded_ring()
	if _map_instance != null and _map_instance.has_method("_add_scatter_trunk_colliders"):
		_map_instance.call("_add_scatter_trunk_colliders")
	FreestylePropsScript.populate(self, "forest", Callable(self, "_terrain_height_at"), [], Vector3.ZERO, 58, 48.0, 460.0)
	_water_mask = LisWaterMaskScript.new()
	_water_mask.build(self, _map_instance)
	_collect_lis_structure_footprints()
	LisAaaVisualsScript.build_lis_aaa_pass(
			_map_instance,
			get_node_or_null("Sun") as DirectionalLight3D,
			LisWaterMaskScript.WATER_LEVEL,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())
	LisAaaVisualsScript.sync_to_sun_and_quality(
			_map_instance,
			get_node_or_null("Sun") as DirectionalLight3D,
			_weather,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())
	if _map_instance != null:
		var scatter_done := _map_instance.get_node_or_null("ScatterMultiMesh")
		if scatter_done != null and scatter_done.has_method("release_transient_build_caches"):
			scatter_done.call("release_transient_build_caches")


func _prepare_outer_ground() -> void:
	var tp := _map_instance.find_child("terrain_playable", true, false) as MeshInstance3D
	var horizon := _map_instance.find_child("terrain_horizon", true, false) as MeshInstance3D
	_outer_mesh = _outer_ground.build(tp, horizon)
	_map_instance.get_node("ScatterMultiMesh").set("outer_height", _outer_ground.height)


func _build_lis_expanded_ring(defer_cc0: bool = true) -> void:
	if _map_instance == null or _outer_mesh == null:
		return
	var tp := _map_instance.find_child("terrain_playable", true, false) as MeshInstance3D
	var rw := _map_instance.find_child("river_water", true, false) as MeshInstance3D
	var ring_root := Node3D.new()
	ring_root.name = "LisExpandedRing"
	_map_instance.add_child(ring_root)

	# The terrain shader is assigned during collision setup, after scatter.
	var outer_mesh := _outer_mesh
	outer_mesh.surface_set_material(0, tp.get_active_material(0))
	var outer_mi := MeshInstance3D.new()
	outer_mi.name = "OuterForestTerrain"
	outer_mi.mesh = outer_mesh
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(outer_mi)
	var terrain_parent := _map_instance.get_node_or_null("Terrain")
	var col_body := StaticBody3D.new()
	col_body.name = "OuterForestTerrainCollision"
	col_body.collision_layer = 1
	col_body.collision_mask = 1
	var col_shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(outer_mesh.get_faces())
	col_shape.shape = concave
	col_body.add_child(col_shape)
	if terrain_parent != null:
		terrain_parent.add_child(col_body)
	else:
		ring_root.add_child(col_body)

	# 2. River surface extensions (north & south of +/-500 m) using river_water material.
	var river_mat: Material = rw.get_active_material(0) if rw != null else null
	if river_mat == null:
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.05, 0.14, 0.18, 0.92)
		wm.roughness = 0.12
		river_mat = wm
	for span in [[-924.0, -500.0, "RiverExt_N"], [500.0, 924.0, "RiverExt_S"]]:
		var z0 := float(span[0])
		var z1 := float(span[1])
		var plane := PlaneMesh.new()
		plane.size = Vector2(280.0, absf(z1 - z0))
		var rmi := MeshInstance3D.new()
		rmi.name = String(span[2])
		rmi.mesh = plane
		rmi.material_override = river_mat
		var mid_z := (z0 + z1) * 0.5
		rmi.position = Vector3(LisWaterMaskScript.river_center_x(mid_z), LisWaterMaskScript.WATER_LEVEL, mid_z)
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_root.add_child(rmi)

	# 3. 6 outer forest clearings/outposts with rigid colliders + concrete pad exclusions (zero grass).
	_lis_outpost_exclusions.clear()
	var outposts := [
		["res://Assets/frontline/bunker.glb", Vector2(-560.0, -520.0), 0.3, Vector2(16.0, 14.0)],
		["res://Assets/frontline/observation_post.glb", Vector2(560.0, -480.0), -0.4, Vector2(14.0, 14.0)],
		["res://Assets/handcrafted/forge/steppe_15_watchtower_steppe.glb", Vector2(-620.0, 140.0), 0.6, Vector2(14.0, 14.0)],
		["res://Assets/handcrafted/forge/village_04_kolkhoz_hangar_holed.glb", Vector2(580.0, 220.0), -0.2, Vector2(26.0, 18.0)],
		["res://Assets/frontline/bunker.glb", Vector2(-520.0, 560.0), 1.2, Vector2(16.0, 14.0)],
		["res://Assets/frontline/observation_post.glb", Vector2(540.0, 620.0), -0.8, Vector2(14.0, 14.0)],
	]
	var pad_mat := StandardMaterial3D.new()
	pad_mat.resource_name = "LisOutpostFoundationStone"
	pad_mat.albedo_texture = load("res://maps/lis_forest_freestyle/meshes/structures_concrete_floor_worn_001_diff.jpg") as Texture2D
	pad_mat.normal_enabled = true
	pad_mat.normal_texture = load("res://maps/lis_forest_freestyle/meshes/structures_concrete_floor_worn_001_nor_gl.jpg") as Texture2D
	pad_mat.normal_scale = 1.15
	pad_mat.albedo_color = Color(0.56, 0.57, 0.52, 1.0)
	pad_mat.roughness = 0.92
	pad_mat.metallic = 0.0
	pad_mat.uv1_triplanar = true
	pad_mat.uv1_world_triplanar = true
	pad_mat.uv1_scale = Vector3(0.20, 0.20, 0.20)
	for op in outposts:
		var p2: Vector2 = op[1]
		var half2: Vector2 = op[3]
		var rx := LisWaterMaskScript.river_center_x(p2.y)
		if absf(p2.x - rx) < 110.0:
			p2.x = rx + (-140.0 if p2.x < rx else 140.0)
		var gy := _outer_ground.height(p2.x, p2.y)
		var pad := MeshInstance3D.new()
		var pb := BoxMesh.new()
		# Deep 6.5m concrete foundation plinth skirt so outer outposts NEVER overhang hillside slopes!
		pb.size = Vector3(half2.x * 2.0, 6.5, half2.y * 2.0)
		pad.mesh = pb
		pad.material_override = pad_mat
		pad.position = Vector3(p2.x, gy - 3.05, p2.y)
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pad.visibility_range_end = 420.0
		ring_root.add_child(pad)
		_lis_outpost_exclusions.append(Rect2(p2 - half2 - Vector2(4.0, 4.0), (half2 + Vector2(4.0, 4.0)) * 2.0))
		var gpath := String(op[0])
		if ResourceLoader.exists(gpath):
			var packed := load(gpath) as PackedScene
			if packed != null:
				var inst := packed.instantiate() as Node3D
				if inst != null:
					inst.position = Vector3(p2.x, gy + 0.15, p2.y)
					inst.rotation.y = float(op[2])
					ring_root.add_child(inst)
					for existing_cs in inst.find_children("*", "CollisionShape3D", true, false):
						var ecs := existing_cs as CollisionShape3D
						if ecs != null and ecs.shape is ConcavePolygonShape3D:
							(ecs.shape as ConcavePolygonShape3D).backface_collision = true
					var obody := StaticBody3D.new()
					obody.collision_layer = 1
					obody.collision_mask = 1
					inst.add_child(obody)
					var full_aabb := AABB()
					var has_full_aabb := false
					for mi_n in inst.find_children("*", "MeshInstance3D", true, false):
						var mi := mi_n as MeshInstance3D
						if mi != null and mi.mesh != null:
							var is_glass := false
							for si in range(mi.mesh.get_surface_count()):
								var sm := mi.get_active_material(si)
								if sm != null and String(sm.resource_name).to_lower().contains("glass"):
									is_glass = true
									break
							if is_glass:
								mi.visible = false
								continue
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
							mi.visibility_range_end = 480.0
							var maabb := mi.mesh.get_aabb()
							var t_aabb := mi.transform * maabb
							full_aabb = t_aabb if not has_full_aabb else full_aabb.merge(t_aabb)
							has_full_aabb = true
							var cs := CollisionShape3D.new()
							var bs := BoxShape3D.new()
							bs.size = Vector3(maxf(maabb.size.x, 0.4), maxf(maabb.size.y, 0.4), maxf(maabb.size.z, 0.4))
							cs.shape = bs
							cs.transform = Transform3D(mi.transform.basis, mi.transform * maabb.get_center())
							obody.add_child(cs)
					if has_full_aabb and not OS.has_environment("QA_NO_OCCLUDERS"):
						if full_aabb.size.x >= 5.0 and full_aabb.size.y >= 3.0 and full_aabb.size.z >= 5.0:
							var box_occ := BoxOccluder3D.new()
							box_occ.size = full_aabb.size * 0.72
							var occ_i := OccluderInstance3D.new()
							occ_i.name = "OutpostOcc"
							occ_i.occluder = box_occ
							occ_i.position = full_aabb.get_center()
							inst.add_child(occ_i)

	var scatter := _map_instance.get_node_or_null("ScatterMultiMesh")
	if scatter != null and scatter.has_method("build_expanded_ring"):
		scatter.call("build_expanded_ring", _lis_outpost_exclusions,
				_outer_ground.height,
				Callable(LisWaterMaskScript, "river_center_x"),
				Callable(LisWaterMaskScript, "river_half_width"))
	if defer_cc0:
		call_deferred("_build_lis_cc0_camp_props")


func _build_lis_cc0_camp_props(retry: int = 0) -> void:
	if _map_instance == null or not is_instance_valid(_map_instance):
		return
	if _map_instance.get_node_or_null("LisCC0Props") != null:
		return
	var space := get_world_3d().direct_space_state
	if space == null and retry < 2:
		call_deferred("_build_lis_cc0_camp_props", retry + 1)
		return
	LisAaaVisualsScript.ensure_terrain_grid(_map_instance)
	var camp_root := Node3D.new()
	camp_root.name = "LisCC0Props"
	_map_instance.add_child(camp_root)

	var gate_pts: Array[Vector3] = []
	var gate_segs: Array[Dictionary] = []
	var gates_node := _map_instance.get_node_or_null("FPVGates")
	if gates_node != null:
		for ch in gates_node.get_children():
			if ch is Node3D:
				var gn := ch as Node3D
				gate_pts.append(gn.global_position)
				var gfwd := -gn.global_transform.basis.z.normalized()
				var ga := gn.global_position - gfwd * 10.0
				var gb := gn.global_position + gfwd * 10.0
				gate_segs.append({
					"a": Vector2(ga.x, ga.z),
					"ab": Vector2(gb.x - ga.x, gb.z - ga.z),
				})
	for wp in COURSE_WAYPOINTS:
		gate_pts.append(wp as Vector3)

	var rng := RandomNumberGenerator.new()
	rng.seed = 419507
	var batches: Dictionary = {}
	var placed: Array[Vector2] = []

	var try_place := func(prop_id: String, px: float, pz: float, yaw: float, sc: float, min_sep: float) -> void:
		if not CC0PropLibrary.has_prop(prop_id):
			return
		var rx := LisWaterMaskScript.river_center_x(pz)
		var rhw := LisWaterMaskScript.river_half_width(pz)
		if absf(px - rx) < rhw + 10.0:
			return
		if Vector2(px, pz).distance_to(Vector2(DEFAULT_SPAWN.x, DEFAULT_SPAWN.z)) < 12.0:
			return
		var p2 := Vector2(px, pz)
		for gp in gate_pts:
			if p2.distance_to(Vector2(gp.x, gp.z)) < 11.5:
				return
		for gs in gate_segs:
			var sa: Vector2 = gs["a"]
			var sab: Vector2 = gs["ab"]
			var lsq := sab.length_squared()
			var t := clampf((p2 - sa).dot(sab) / lsq, 0.0, 1.0) if lsq > 0.001 else 0.5
			if p2.distance_to(sa + sab * t) < 11.5:
				return
		for prev in placed:
			if Vector2(px, pz).distance_to(prev) < min_sep:
				return
		var gy := NAN
		if space != null:
			var rq := PhysicsRayQueryParameters3D.create(Vector3(px, 120.0, pz), Vector3(px, -35.0, pz))
			rq.collision_mask = 1
			var hit := space.intersect_ray(rq)
			if not hit.is_empty():
				var nrm := hit["normal"] as Vector3
				if nrm.y < 0.80:
					return
				gy = float((hit["position"] as Vector3).y)
		if is_nan(gy):
			if absf(px) > 300.0 or absf(pz) > 300.0:
				gy = _outer_ground.height(px, pz)
			else:
				var grid_y := LisAaaVisualsScript.sample_terrain_height(px, pz)
				if grid_y > -900.0:
					var grid_nrm := LisAaaVisualsScript.sample_terrain_normal(px, pz)
					if grid_nrm.y < 0.80:
						return
					gy = grid_y
		if is_nan(gy) or gy < LisWaterMaskScript.WATER_LEVEL + 0.8:
			return
		if not batches.has(prop_id):
			var arr: Array[Transform3D] = []
			batches[prop_id] = arr
		var py := gy + CC0PropLibrary.get_ground_y_offset(prop_id, sc) - 0.04
		(batches[prop_id] as Array[Transform3D]).append(
			Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(px, py, pz)))
		placed.append(Vector2(px, pz))

	# Camp / clearing clusters around playable clearings & course trails
	var camp_anchors := [
		Vector2(-152.0, 185.0), Vector2(-132.0, 92.0), Vector2(-78.0, -28.0),
		Vector2(165.0, -92.0), Vector2(-38.0, -168.0), Vector2(-162.0, -24.0),
		Vector2(196.0, 72.0), Vector2(92.0, 194.0),
		Vector2(-560.0, -520.0), Vector2(560.0, -480.0), Vector2(-620.0, 140.0), Vector2(580.0, 220.0),
	]
	var camp_items := [
		["wooden_crate_02", 1.15], ["wooden_military_crate", 1.20], ["barrel_01", 1.10],
		["concrete_road_barrier", 1.25], ["portable_generator", 1.15], ["metal_jerrycan_green", 1.5],
	]
	for ai in range(camp_anchors.size()):
		var c: Vector2 = camp_anchors[ai]
		for k in range(5):
			var spec: Array = camp_items[(ai + k) % camp_items.size()]
			var px := c.x + rng.randf_range(-16.0, 16.0)
			var pz := c.y + rng.randf_range(-16.0, 16.0)
			try_place.call(String(spec[0]), px, pz, rng.randf_range(0.0, TAU), float(spec[1]), 3.5)

	# Natural boulders, moss rocks & tree stumps throughout clearings
	for i in range(90):
		var rx := rng.randf_range(-620.0, 620.0)
		var rz := rng.randf_range(-620.0, 620.0)
		var roll := rng.randf()
		if roll < 0.34:
			try_place.call("boulder_01", rx, rz, rng.randf_range(0.0, TAU), rng.randf_range(0.95, 1.55), 5.0)
		elif roll < 0.68:
			try_place.call("rock_07", rx, rz, rng.randf_range(0.0, TAU), rng.randf_range(2.2, 3.6), 4.0)
		else:
			try_place.call("tree_stump_01", rx, rz, rng.randf_range(0.0, TAU), rng.randf_range(0.90, 1.25), 5.0)

	for prop_id in batches.keys():
		var pid := String(prop_id)
		var vis := 360.0 if pid in ["boulder_01", "tree_stump_01", "concrete_road_barrier"] else 280.0
		CC0PropLibrary.spawn_multimesh(camp_root, "LisCC0_" + pid, pid, batches[pid], vis, false)
		if pid in ["wooden_crate_02", "wooden_military_crate", "barrel_01", "concrete_road_barrier", "portable_generator", "boulder_01", "rock_07", "tree_stump_01"]:
			CC0PropLibrary.add_multimesh_colliders(camp_root, "LisCC0_" + pid + "_Col", pid, batches[pid])
	print("[LIS] CC0 camp & nature props placed: %d instances (%d types)" % [placed.size(), batches.size()])


func _neutralize_map_extras() -> void:
	if _map_instance == null:
		return
	for cam in _map_instance.find_children("FPVCamera", "Camera3D", true, false):
		var camera := cam as Camera3D
		camera.current = false
		camera.set_process(false)
	for we in _map_instance.find_children("WorldEnvironment", "WorldEnvironment", true, false):
		(we as WorldEnvironment).environment = null
	for light in _map_instance.find_children("Sun", "DirectionalLight3D", true, false):
		(light as DirectionalLight3D).visible = false


func _tune_map_environment() -> void:
	super._tune_map_environment()
	var qlevel := QualityManager.get_active_level()
	var eco := QualityManager.is_eco_mode()
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if we != null and we.environment != null:
		var env := we.environment
		if not _lis_materials_upgraded:
			_lis_materials_upgraded = true
			MaterialUpgrader.upgrade(self, "forest")
		preload("res://scripts/util/map_ambience_player.gd").attach(self, "forest", -10.5)
		if get_node_or_null("LivingWorld") == null:
			var _lw := LivingWorld.new()
			_lw.name = "LivingWorld"
			add_child(_lw)
			_lw.setup("lis_forest_freestyle", get_node_or_null("Drone") as Node3D, qlevel, 0.0)
		PbrMapGraphicsScript.apply_ios_pc_grade(env, sun, "forest")
		# Phase 2.4 Forest / Lis cool alpine sky fill & blue aerial perspective (post-grade override).
		_apply_lis_alpine_grade(env)

	if sun != null:
		sun.rotation_degrees = Vector3(-23.5, 118.8, 0.0)
		sun.light_energy = 2.68
		sun.light_color = Color(1.0, 0.91, 0.75)
		sun.light_volumetric_fog_energy = 0.0
		if not OS.has_environment("QA_NO_SHADOW"):
			if qlevel == QualityManager.Level.LOW or eco or QualityManager.is_mobile_renderer():
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 115.0 if (qlevel == QualityManager.Level.LOW or eco) else 140.0
				sun.directional_shadow_split_1 = 0.26
				sun.directional_shadow_fade_start = 0.84
				sun.directional_shadow_blend_splits = false
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 240.0 if qlevel == QualityManager.Level.HIGH else 220.0
				sun.directional_shadow_split_1 = 0.11
				sun.directional_shadow_split_2 = 0.30
				sun.directional_shadow_split_3 = 0.60
				sun.directional_shadow_fade_start = 0.86
				sun.directional_shadow_blend_splits = true
			sun.shadow_bias = 0.11
			sun.shadow_normal_bias = 1.65
			sun.shadow_blur = 0.95
		if we != null and we.environment != null:
			QualityManager.align_sky_to_sun(we.environment, sun)

	# Cool shadowless alpine sky fill light to lift deep valley shadows into crisp slate-blue.
	var fill := get_node_or_null("LisSkyFill") as DirectionalLight3D
	if fill == null:
		fill = DirectionalLight3D.new()
		fill.name = "LisSkyFill"
		add_child(fill)
	_sky_fill_light = fill
	fill.shadow_enabled = false
	fill.directional_shadow_max_distance = 0.0
	fill.rotation_degrees = Vector3(-44.0, (sun.rotation_degrees.y if sun != null else 118.8) + 180.0, 0.0)
	fill.light_color = Color(0.50, 0.72, 0.98) if _weather != 3 else Color(0.50, 0.70, 1.0)
	fill.light_energy = 0.58 if _weather != 3 else 0.36
	fill.light_specular = 0.12 if _weather != 3 else 0.22
	fill.light_volumetric_fog_energy = 0.0

	if _map_instance != null:
		LisAaaVisualsScript.sync_to_sun_and_quality(_map_instance, sun, _weather, qlevel, eco)


func _apply_lis_alpine_grade(env: Environment) -> void:
	if env == null:
		return
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 0.92
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.58
	env.ambient_light_color = Color(0.48, 0.67, 0.90)
	env.ambient_light_energy = 0.88
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.04
	env.tonemap_white = 6.2
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.01 if _weather != 3 else 1.08
	env.adjustment_contrast = 1.09 if _weather != 3 else 1.02
	env.adjustment_saturation = 1.08 if _weather != 3 else 0.84
	env.adjustment_color_correction = LisAaaVisualsScript.get_alpine_agx_lut() if _weather != 3 else null
	# Hard Rule 1: keep all Forward+/heavy screen-space passes strictly disabled on iOS Mobile.
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.0
	env.fog_height_density = 0.0
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.ssil_enabled = false
	env.ssao_enabled = false
	if _weather != 3:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.00056
		env.fog_light_color = Color(0.64, 0.79, 0.88)
		env.fog_light_energy = 0.94
		env.fog_sun_scatter = 0.40
		env.fog_aerial_perspective = 0.62
		env.fog_sky_affect = 0.22
	if _is_mobile_runtime() and _weather == 0:
		preload("res://scripts/util/mobile_daylight.gd").apply(env, "Lis")


func _apply_weather() -> void:
	super._apply_weather()
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if _weather == 0 and we != null and we.environment != null:
		_apply_lis_alpine_grade(we.environment)
	if _sky_fill_light != null and is_instance_valid(_sky_fill_light):
		match _weather:
			1:
				_sky_fill_light.light_color = Color(0.54, 0.68, 0.88)
				_sky_fill_light.light_energy = 0.38
			2:
				_sky_fill_light.light_color = Color(0.42, 0.54, 0.76)
				_sky_fill_light.light_energy = 0.24
			3:
				_sky_fill_light.light_color = Color(0.32, 0.50, 0.86)
				_sky_fill_light.light_energy = 0.26
			4:
				_sky_fill_light.light_color = Color(0.76, 0.68, 0.56)
				_sky_fill_light.light_energy = 0.30
			_:
				_sky_fill_light.light_color = Color(0.50, 0.72, 0.98)
				_sky_fill_light.light_energy = 0.58
	if _map_instance != null:
		LisAaaVisualsScript.sync_to_sun_and_quality(
				_map_instance, sun, _weather, QualityManager.get_active_level(), QualityManager.is_eco_mode())


func _authored_freestyle_waypoints() -> Array:
	if _map_instance != null:
		var gates := _map_instance.get_node_or_null("FPVGates")
		if gates != null and gates.get_child_count() > 0:
			var out: Array = []
			for ch in gates.get_children():
				if ch is Marker3D:
					out.append((ch as Marker3D).global_position)
			if not out.is_empty():
				return out
	return COURSE_WAYPOINTS


func _spawn_training_rings() -> void:
	_rings_total = 0
	for old_ring in _training_rings:
		if is_instance_valid(old_ring):
			old_ring.queue_free()
	_training_rings.clear()
	_training_ring_positions.clear()
	_freestyle_ring_specs.clear()
	if _next_ring_preview != null and is_instance_valid(_next_ring_preview):
		_next_ring_preview.queue_free()
	_next_ring_preview = null
	if _next_turn_arrow != null and is_instance_valid(_next_turn_arrow):
		_next_turn_arrow.queue_free()
	_next_turn_arrow = null
	_ring_clean_streak = 0
	if Global.play_mode != Global.PlayMode.TRAINING or Global.combat_training:
		return
	if _triggers == null or _map_instance == null:
		return
	var gates_node := _map_instance.get_node_or_null("FPVGates")
	if gates_node == null or gates_node.get_child_count() == 0:
		gates_node = LisRingsScript.build_markers(_map_instance, Callable(self, "_find_ground_y"))
	if gates_node == null:
		return
	var ring_mesh: ArrayMesh = LisRingsScript.get_ring_mesh(_map_instance)
	var markers: Array[Marker3D] = []
	for ch in gates_node.get_children():
		if ch is Marker3D:
			markers.append(ch as Marker3D)
	var line := FreestyleCourseScript.mobile_line("lis_forest_freestyle")
	if not line.is_empty():
		var selected: Array[Marker3D] = []
		for index in line:
			selected.append(markers[index - 1])
		markers = selected
	var total := markers.size()
	for i in range(total):
		var marker := markers[i]
		var radius := float(marker.get_meta("radius", 4.6))
		var base_col := FreestyleCourseScript.gate_color()

		var gate := Area3D.new()
		gate.name = "LisGate%02d" % (i + 1)
		_triggers.add_child(gate)
		gate.global_transform = Transform3D(marker.global_transform.basis.orthonormalized(), marker.global_position)

		var col_shape := CollisionShape3D.new()
		col_shape.name = "CoreTrigger"
		var sphere := SphereShape3D.new()
		sphere.radius = maxf(2.4, radius * 0.92)
		col_shape.shape = sphere
		gate.add_child(col_shape)

		var frame_mat := FreestyleCourseScript.create_horizon_face_material(base_col)
		var glow_mat := FreestyleCourseScript._glow_material(base_col.lightened(0.1))

		var mi := MeshInstance3D.new()
		mi.name = "GatePanel"
		mi.mesh = FreestyleCourseScript.build_horizon_gate_mesh(1.0, false)
		mi.scale = Vector3.ONE * radius
		mi.set_surface_override_material(0, FreestyleCourseScript.create_horizon_bezel_material())
		mi.set_surface_override_material(1, frame_mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(mi)

		var glow := MeshInstance3D.new()
		glow.name = "InnerGlow"
		glow.mesh = FreestyleCourseScript.build_horizon_halo_mesh(1.0, false)
		glow.scale = Vector3.ONE * radius
		glow.material_override = glow_mat
		glow.visible = false
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(glow)

		var lbl := Label3D.new()
		lbl.name = "GateNumber"
		if i == 0:
			lbl.text = "START 1/%d" % total
		elif i == total - 1:
			lbl.text = "FINISH %d/%d" % [total, total]
		else:
			lbl.text = "%d/%d" % [i + 1, total]
		lbl.font_size = 64
		lbl.pixel_size = 0.022
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = false
		lbl.modulate = Color(1.0, 0.97, 0.84, 0.96)
		lbl.outline_modulate = Color(0.02, 0.04, 0.06, 0.92)
		lbl.outline_size = 10
		lbl.position = Vector3(0.0, radius * 1.48 + 0.85, 0.0)
		gate.add_child(lbl)

		gate.set_meta("training_ring_index", i)
		gate.set_meta("ring_radius", radius)
		gate.set_meta("ring_material", frame_mat)
		gate.set_meta("ring_frame_mat", frame_mat)
		gate.set_meta("ring_glow_mat", glow_mat)
		gate.set_meta("ring_base_color", base_col)
		gate.visible = true
		gate.monitoring = (i == 0)
		gate.body_entered.connect(_on_ring_entered.bind(gate))
		_training_rings.append(gate)
		_training_ring_positions.append(marker.global_position)
		_freestyle_ring_specs.append({
			"pos": marker.global_position,
			"dir": -marker.global_transform.basis.z.normalized(),
			"size": radius,
			"shape": 0,
			"color": base_col,
		})
		_rings_total += 1
	_ensure_next_ring_preview()
	_sync_active_training_ring(false)
	call_deferred("_refresh_route_after_physics")
	print("[LisLevel] spawned %d authored kit_ring_gate checkpoints" % _rings_total)


var _ground_y_cache: Dictionary = {}


## [param overhead_y] lets the drone guard ignore bridge/trestle decks that sit
## above the aircraft: the ray keeps going and reports the terrain underneath.
## Caching is disabled for those probes because the same XZ cell has two valid
## answers (deck for spawn markers, river bank for the guard).
func _find_ground_y(x: float, z: float, overhead_y: float = 1.0e20) -> float:
	var use_cache := overhead_y >= 1.0e20
	var cell := Vector2i(int(round(x * 0.5)), int(round(z * 0.5)))
	if use_cache and _ground_y_cache.has(cell):
		return float(_ground_y_cache[cell])
	var space := get_world_3d().direct_space_state
	if space == null:
		return DEFAULT_SPAWN.y
	var ground_root: Node = null
	if _map_instance != null:
		ground_root = _map_instance.get_node_or_null("Terrain")
	if ground_root == null:
		ground_root = get_node_or_null("MapRoot")
	var exclude: Array[RID] = []
	var drone := get_node_or_null("Drone")
	if drone is CollisionObject3D:
		exclude.append((drone as CollisionObject3D).get_rid())
	var tree := get_tree()
	if tree != null:
		for grp in ["drone", "combat_target", "enemy_infantry", "enemy_vehicle", "kamikaze_drone"]:
			for n in tree.get_nodes_in_group(grp):
				if n is CollisionObject3D:
					var rid := (n as CollisionObject3D).get_rid()
					if not exclude.has(rid):
						exclude.append(rid)
	var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, 400.0, z), Vector3(x, -200.0, z))
	query.collision_mask = 1
	query.exclude = exclude
	for _i in range(16):
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			if use_cache:
				_ground_y_cache[cell] = DEFAULT_SPAWN.y
			return DEFAULT_SPAWN.y
		var collider: Object = hit.get("collider")
		var is_map_hit := ground_root == null
		if ground_root != null and collider is Node:
			var col_node := collider as Node
			is_map_hit = col_node == ground_root or ground_root.is_ancestor_of(col_node)
		if is_map_hit:
			var y_hit := (hit["position"] as Vector3).y
			if y_hit > overhead_y and _is_overhead_structure(collider):
				# Bridge deck / trestle above the drone: keep the ray going so
				# the aircraft is not teleported up onto the roadway.
				if collider is CollisionObject3D:
					var deck_rid := (collider as CollisionObject3D).get_rid()
					if not exclude.has(deck_rid):
						exclude.append(deck_rid)
						query.exclude = exclude
						continue
				break
			if use_cache:
				_ground_y_cache[cell] = y_hit
			return y_hit
		if collider is CollisionObject3D:
			var hit_rid := (collider as CollisionObject3D).get_rid()
			if not exclude.has(hit_rid):
				exclude.append(hit_rid)
				query.exclude = exclude
				continue
		break
	return DEFAULT_SPAWN.y


func _is_overhead_structure(collider: Object) -> bool:
	var node := collider as Node
	while node != null:
		var nm := String(node.name).to_lower()
		if nm.contains("bridge") or nm.contains("trestle") or nm.contains("overpass"):
			return true
		node = node.get_parent()
	return false


func _is_ground_spot_clear(x: float, z: float) -> bool:
	if absf(x) > MAP_GROUND_SAFE or absf(z) > MAP_GROUND_SAFE:
		return false
	if _water_mask != null and _water_mask.ready_ok:
		return _water_mask.is_spot_valid(x, z, true)
	return not LisWaterMaskScript.is_wet_point(x, z, _find_ground_y(x, z), true)


func _spawn_is_wet(x: float, z: float, ground: float) -> bool:
	return LisWaterMaskScript.is_wet_point(x, z, ground, false)


func _find_dry_spot(x: float, z: float) -> Vector2:
	if _water_mask != null and _water_mask.ready_ok:
		var dry := _water_mask.nearest_dry_spot(x, z, true, true)
		return Vector2(dry.x, dry.z)
	return super._find_dry_spot(x, z)


func _special_ground_point(x: float, z: float) -> Vector3:
	var px := clampf(x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	var pz := clampf(z, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	if _water_mask != null and _water_mask.ready_ok:
		var dry := _water_mask.nearest_dry_spot(px, pz, true, true)
		return Vector3(dry.x, dry.y + 0.05, dry.z)
	if not _is_ground_spot_clear(px, pz):
		var dry2 := _find_dry_spot(px, pz)
		px = dry2.x
		pz = dry2.y
	return Vector3(px, _find_ground_y(px, pz) + 0.05, pz)


func _collect_lis_structure_footprints() -> void:
	_lis_structure_footprints.clear()
	for r in _lis_outpost_exclusions:
		_lis_structure_footprints.append(r)
	if _map_instance == null:
		return
	for group_name in ["Structures", "FreestyleGeometry"]:
		var grp := _map_instance.get_node_or_null(group_name)
		if grp == null:
			continue
		var stack: Array[Node] = [grp]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				if mi.mesh != null and mi.visible:
					var nm := String(mi.name).to_lower()
					if not nm.contains("ring") and not nm.contains("gate") and not nm.contains("bridge"):
						var laabb := mi.mesh.get_aabb()
						if laabb.size.length_squared() > 0.01:
							var xf := mi.global_transform
							var min_x := 1.0e9
							var max_x := -1.0e9
							var min_z := 1.0e9
							var max_z := -1.0e9
							var min_y := 1.0e9
							for corner_i in range(8):
								var c_pt := xf * laabb.get_endpoint(corner_i)
								min_x = minf(min_x, c_pt.x)
								max_x = maxf(max_x, c_pt.x)
								min_z = minf(min_z, c_pt.z)
								max_z = maxf(max_z, c_pt.z)
								min_y = minf(min_y, c_pt.y)
							var sx := max_x - min_x
							var sz := max_z - min_z
							if sx <= 85.0 and sz <= 85.0 and (sx >= 2.2 or sz >= 2.2):
								var cx := 0.5 * (min_x + max_x)
								var cz := 0.5 * (min_z + max_z)
								var gy := 0.0
								if _water_mask != null and _water_mask.ready_ok:
									var t := _water_mask.sample_terrain(cx, cz)
									gy = float(t.get("y", 0.0))
								else:
									gy = _find_ground_y(cx, cz)
								# Skip overhead sky-arches high above vehicles; keep all ground-touching
								# structures, ruin shells, stilted treehouses, watchtowers and ramps.
								if min_y <= gy + 3.6:
									_lis_structure_footprints.append(Rect2(min_x, min_z, sx, sz))
			for ch in cur.get_children():
				stack.append(ch)


func _in_building_footprint(x: float, z: float, pad: float = 0.0) -> bool:
	for r in _lis_structure_footprints:
		if x >= r.position.x - pad and x <= r.end.x + pad \
				and z >= r.position.y - pad and z <= r.end.y + pad:
			return true
	return super._in_building_footprint(x, z, pad)


func _sanitize_ground_waypoints(wps: Array, closed_loop: bool = true) -> Array:
	if wps.is_empty():
		return wps
	var base_wps: Array = wps
	if _water_mask != null and _water_mask.ready_ok:
		base_wps = _water_mask.build_dry_route(wps, true, closed_loop)
	var seed_pts: Array[Vector3] = []
	for wp in base_wps:
		if wp is Vector3:
			var v: Vector3 = wp as Vector3
			seed_pts.append(Vector3(v.x, _find_ground_y(v.x, v.z), v.z))
	if seed_pts.size() >= 2:
		var planned := GroundRoutePlanner.plan_polyline(self, seed_pts, 5.2, MAP_GROUND_SAFE - 14.0, closed_loop)
		if planned.size() >= 2:
			return planned
	return base_wps


func _map_water_level() -> float:
	return LisWaterMaskScript.WATER_LEVEL


func _physics_process(delta: float) -> void:
	if not is_level_ready:
		return
	super._physics_process(delta)
	# Unit banking checks do not need physics-rate cadence: 4 Hz keeps the
	# whole vehicle/infantry group scan + water probes off the frame budget.
	_dry_ground_accum += delta
	if _dry_ground_accum >= 0.25:
		_dry_ground_accum = 0.0
		_enforce_dry_ground_units()
	_guard_drone_above_terrain()


func _guard_drone_above_terrain() -> void:
	if is_operator_launch_active():
		return
	var drone := get_node_or_null("Drone") as RigidBody3D
	if drone == null or not is_instance_valid(drone) or drone.freeze:
		return
	var p := drone.global_position
	if absf(p.x) > MAP_FLIGHT_BOUND or absf(p.z) > MAP_FLIGHT_BOUND:
		return
	# Reuse the last ground probe: one full-world raycast per 3 m of travel or
	# 0.5 s instead of one every physics frame.
	var now := Time.get_ticks_msec()
	var xz := Vector2(p.x, p.z)
	if now - _guard_probe_ms >= 100 or _guard_probe_xz.distance_squared_to(xz) > 2.25:
		_guard_probe_ms = now
		_guard_probe_xz = xz
		_guard_probe_y = _find_ground_y(p.x, p.z, p.y + 1.0)
	var gy := _guard_probe_y
	var bottom_ext := float(drone.call("_body_bottom_extent")) if drone.has_method("_body_bottom_extent") else 0.12
	if p.y < gy + bottom_ext - 0.01:
		drone.global_position = Vector3(p.x, gy + bottom_ext + 0.02, p.z)
		var lv := drone.linear_velocity
		if lv.y < 0.0:
			drone.linear_velocity = Vector3(lv.x, 0.0, lv.z)


func _enforce_dry_ground_units() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for n in tree.get_nodes_in_group("vehicle"):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var v := n as Node3D
		if v.get("is_destroyed") == true:
			continue
		var k: int = (int(v.get("kind")) if v.get("kind") != null else 0)
		if k == Vehicle.Kind.HELI or k == Vehicle.Kind.SHAHED:
			continue
		_keep_unit_on_dry_bank(v, true)
	for n in tree.get_nodes_in_group("enemy_infantry"):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var inf := n as Node3D
		if inf.get("is_destroyed") == true:
			continue
		_keep_unit_on_dry_bank(inf, false)


func _keep_unit_on_dry_bank(unit: Node3D, is_vehicle: bool) -> void:
	var p := unit.global_position
	var buf := LisWaterMaskScript.SHORE_BUFFER_VEH if is_vehicle else LisWaterMaskScript.SHORE_BUFFER_INF
	var look := 3.2 if is_vehicle else 1.6
	var fwd := -unit.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.001:
		fwd = fwd.normalized()
	else:
		fwd = Vector3.FORWARD
	var ahead := p + fwd * look
	var cur_wet := LisWaterMaskScript.is_wet_point(p.x, p.z, p.y, is_vehicle)
	var ahead_near := LisWaterMaskScript.distance_to_water_edge(ahead.x, ahead.z) < buf
	if not cur_wet and not ahead_near:
		return
	var bank := LisWaterMaskScript.bank_side(p.x, p.z)
	var inland_dir := Vector3(float(bank), 0.0, 0.0)
	if cur_wet:
		var rx := LisWaterMaskScript.river_center_x(p.z)
		var hw := LisWaterMaskScript.river_half_width(p.z)
		var target_x := clampf(rx + float(bank) * (hw + buf + 2.5), -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
		var dry := _water_mask.nearest_dry_spot(target_x, p.z, is_vehicle, true) if (_water_mask != null and _water_mask.ready_ok) \
				else Vector3(target_x, _find_ground_y(target_x, p.z), p.z)
		unit.global_position = Vector3(dry.x, dry.y + (0.1 if is_vehicle else 0.0), dry.z)
	var inland_yaw := atan2(-inland_dir.x, -inland_dir.z)
	if not is_vehicle:
		unit.rotation.y = inland_yaw
		var p_axis_v = unit.get("_patrol_axis")
		var p_axis: Vector3 = p_axis_v if p_axis_v is Vector3 else Vector3(0.0, 0.0, 1.0)
		var orig_v = unit.get("_patrol_origin")
		var safe_orig := unit.global_position + inland_dir * 8.0
		if absf(p_axis.x) > 0.65:
			# Axis points toward the river bank; realign parallel to shore and anchor inland.
			unit.set("_patrol_axis", Vector3(0.0, 0.0, 1.0))
			unit.set("_patrol_origin", safe_orig)
		else:
			var dot_in := p_axis.dot(inland_dir)
			if absf(dot_in) > 0.05:
				unit.set("_patrol_dir", 1.0 if dot_in > 0.0 else -1.0)
			if orig_v is Vector3:
				var ov: Vector3 = orig_v as Vector3
				if LisWaterMaskScript.distance_to_water_edge(ov.x, ov.z) < buf + 4.0:
					unit.set("_patrol_origin", safe_orig)
		if unit.get("_panic_dir") is Vector3:
			unit.set("_panic_dir", inland_dir)
	else:
		# Steer gently inland instead of slamming yaw or blindly skipping waypoints every 0.25s.
		unit.set("_water_detour_yaw", inland_yaw)
		unit.set("_water_detour_left", 1.8)
		if cur_wet:
			unit.rotation.y = inland_yaw
			var wps = unit.get("_waypoints")
			if (wps is Array or wps is PackedVector3Array) and wps.size() > 1:
				var idx: int = (int(unit.get("_wp_index")) if unit.get("_wp_index") != null else 0) % wps.size()
				var wp: Vector3 = wps[idx]
				if LisWaterMaskScript.distance_to_water_edge(wp.x, wp.z) < buf \
						or Vector2(wp.x - p.x, wp.z - p.z).length() < 24.0:
					unit.set("_wp_index", (idx + 1) % wps.size())


func _find_lis_spawn() -> Dictionary:
	var raw_xz := Vector2(-176.0, 205.0)
	var yaw := 0.0
	if Global.play_mode == Global.PlayMode.TUTORIAL or (Global.play_mode == Global.PlayMode.TRAINING and Global.combat_training):
		# Open dry flat 190m west strip along -Z (z=240 -> z=50), well clear of structures & river.
		raw_xz = Vector2(-255.0, 240.0)
		yaw = 0.0
	elif Global.play_mode == Global.PlayMode.COMBAT and Global.special_mission in [2, 11]:
		# Launch right behind Convoy A on the west ridge so the drone starts inside the escort leash.
		raw_xz = Vector2(-218.0, -232.0)
		yaw = PI
	elif Global.play_mode == Global.PlayMode.TRAINING:
		raw_xz = Vector2(-176.0, 205.0)
		yaw = deg_to_rad(14.0)
	else:
		# Combat / Special ops: dry Basecamp apron facing northeast toward the valley.
		raw_xz = Vector2(-176.0, 205.0)
		yaw = deg_to_rad(-28.0)

	var exclusions := _spawn_exclusions()
	if _water_mask != null and _water_mask.ready_ok:
		var dry := _water_mask.nearest_dry_spawn(raw_xz.x, raw_xz.y, exclusions)
		raw_xz = Vector2(dry.x, dry.z)
	var resolved := _resolve_spawn_position(raw_xz)
	var pos2: Vector2 = resolved["pos"]
	var gy := float(resolved["ground"])
	if LisWaterMaskScript.is_wet_point(pos2.x, pos2.y, gy, false) and _water_mask != null and _water_mask.ready_ok:
		var fallback := _water_mask.nearest_dry_spawn(pos2.x, pos2.y, exclusions)
		pos2 = Vector2(fallback.x, fallback.z)
		gy = fallback.y
	return {"xz": pos2, "ground": gy, "yaw": yaw}


func _place_drone_over_ground() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	var sp := _find_lis_spawn()
	var pos2: Vector2 = sp["xz"]
	var gy := float(sp["ground"])
	var yaw := float(sp["yaw"])
	_ground_y = gy
	var barrel_top := _setup_launch_barrel(Vector3(pos2.x, gy, pos2.y))
	var spawn_y := maxf(gy + SPAWN_SAFE_OFFSET, gy + barrel_top + 0.03)
	var pos := Vector3(pos2.x, spawn_y, pos2.y)
	var spawn_basis := Basis(Vector3.UP, yaw)
	var spawn_xform := Transform3D(spawn_basis, pos)
	var respawn := get_node_or_null("Respawn") as Node3D
	if respawn != null:
		respawn.global_transform = spawn_xform
	_add_spawn_pad(pos2, gy)
	d.global_transform = spawn_xform
	_drone_prev_pos = d.global_position
	_drone_last_speed = 0.0
	_drone_peak_speed = 0.0
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	if d.has_method("reset_motion_history"):
		d.reset_motion_history()
	var fc = d.get("flight_controller")
	if fc != null and fc.has_method("reset"):
		fc.reset()
	d.freeze = true
	var existing_model := d.get_node_or_null("DroneModel")
	if existing_model == null or int(existing_model.get_meta("preset_index", -1)) != Global.drone_preset \
			or int(existing_model.get_meta("workshop_config_rev", -1)) != DroneCatalog.get_workshop_config_revision():
		DroneCatalog.apply_to_drone(d, Global.drone_preset)
	else:
		_sync_fpv_drone_model(false, false, true)
	if fc != null:
		if not fc.armed.is_connected(_on_drone_armed):
			fc.armed.connect(_on_drone_armed)
		if not fc.arm_failed.is_connected(_on_arm_failed):
			fc.arm_failed.connect(_on_arm_failed)
	if not d.respawned.is_connected(_on_respawned):
		d.respawned.connect(_on_respawned)


func _on_drone_armed(mode: int) -> void:
	super._on_drone_armed(mode)


# ---------------------------------------------------------------------------
#  Freestyle / Combat / Special Mission overrides tuned for 600x600m Forest
# ---------------------------------------------------------------------------
func _spawn_vehicles() -> void:
	var lowspec := QualityManager.get_active_level() == QualityManager.Level.LOW
	var west_loop := [
		Vector3(-225.0, 0.0, -145.0), Vector3(-135.0, 0.0, -145.0),
		Vector3(-135.0, 0.0, 75.0), Vector3(-225.0, 0.0, 75.0),
	]
	var east_loop := [
		Vector3(135.0, 0.0, -110.0), Vector3(225.0, 0.0, -110.0),
		Vector3(225.0, 0.0, 115.0), Vector3(135.0, 0.0, 115.0),
	]
	_add_vehicle(Vehicle.Kind.TRUCK, west_loop, 8.5, false, false, 0.0, false)
	_add_vehicle(Vehicle.Kind.APC, east_loop, 9.2, false, false, 0.0, false)
	if not lowspec:
		_add_vehicle(Vehicle.Kind.TANK, [
			Vector3(-215.0, 0.0, -40.0), Vector3(-140.0, 0.0, -40.0),
			Vector3(-140.0, 0.0, 45.0), Vector3(-215.0, 0.0, 45.0),
		], 6.5, false, false, 0.0, false)
		_add_vehicle(Vehicle.Kind.HELI,
			_loop_waypoints(0.0, 0.0, 165.0, 8, 0.4), 12.0, false, false, 68.0, false)


func _spawn_combat_mission(mission_id: int) -> void:
	_mission_targets_total = 0
	_mission_targets_destroyed = 0
	_kills.clear()
	randomize()
	_offset_targets = false
	_mission_offset = Vector3(randf_range(-14.0, 14.0), 0.0, randf_range(-14.0, 14.0))

	var _arch := MissionCatalog.get_campaign_archetype(mission_id)
	match _arch:
		1:
			# Spread infantry across 4 distant forest ridges instead of one small circle.
			var sectors := [
				Vector3(-340.0, 0.0, -190.0),
				Vector3(330.0, 0.0, 195.0),
				Vector3(-290.0, 0.0, 260.0),
				Vector3(320.0, 0.0, -230.0),
			]
			sectors.shuffle()
			var sp_xz := _player_spawn_xz()
			var inf_count := 6
			if Global.difficulty == Global.Difficulty.RECRUIT:
				inf_count = 4
			elif Global.difficulty == Global.Difficulty.ACE:
				inf_count = 8
			for i in range(inf_count):
				var sec: Vector3 = (sectors[i % sectors.size()] as Vector3) + _mission_offset
				if Vector2(sec.x, sec.z).distance_to(sp_xz) < 135.0:
					var safe_bc := _ensure_enemy_xz_clearance(
						Vector2(sec.x, sec.z), 135.0, MAP_GROUND_SAFE - 24.0, false)
					sec = Vector3(safe_bc.x, 0.0, safe_bc.y)
				var sub_idx := i / sectors.size()
				var angle := float(sub_idx) * 2.5 + float(i) * 0.9 + randf_range(-0.25, 0.25)
				var dist := randf_range(28.0, 56.0)
				var raw_p := sec + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
				var dry_i := _find_dry_spot(raw_p.x, raw_p.z)
				var pos := Vector3(dry_i.x, 0.0, dry_i.y)
				var patrol_ang := randf() * TAU
				var axis := Vector3(cos(patrol_ang), 0.0, sin(patrol_ang))
				var inf_var: String = ["assault", "heavy", "sniper"][i % 3]
				if Global.difficulty == Global.Difficulty.ACE and i >= 6:
					inf_var = "spetsnaz"  # ACE elites map to the sniper rig
				_add_mission_infantry(pos, axis, randf_range(8.0, 12.0), randf_range(1.05, 1.35), true, inf_var)

		2:
			var tank_box := [
				Vector3(-390.0, 0.0, -240.0) + _mission_offset,
				Vector3(-210.0, 0.0, -240.0) + _mission_offset,
				Vector3(-210.0, 0.0, 180.0) + _mission_offset,
				Vector3(-390.0, 0.0, 180.0) + _mission_offset,
			]
			var apc_box := [
				Vector3(210.0, 0.0, -220.0) + _mission_offset,
				Vector3(390.0, 0.0, -220.0) + _mission_offset,
				Vector3(390.0, 0.0, 220.0) + _mission_offset,
				Vector3(210.0, 0.0, 220.0) + _mission_offset,
			]
			_add_vehicle(Vehicle.Kind.TANK, tank_box, randf_range(5.4, 6.4), true, true)
			_add_vehicle(Vehicle.Kind.APC, apc_box, randf_range(9.8, 11.2), true, true)
			if Global.difficulty == Global.Difficulty.ACE:
				var bmp_box := [
					Vector3(145.0, 0.0, -175.0) + _mission_offset,
					Vector3(225.0, 0.0, -175.0) + _mission_offset,
					Vector3(225.0, 0.0, -70.0) + _mission_offset,
					Vector3(145.0, 0.0, -70.0) + _mission_offset,
				]
				_add_vehicle(Vehicle.Kind.BMP, bmp_box, 8.8, true, true)
			_add_mission_infantry(Vector3(-168.0, 0.0, 20.0), Vector3(1.0, 0.0, 0.0), 12.0, 1.7, false)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_mission_infantry(Vector3(168.0, 0.0, 25.0), Vector3(-1.0, 0.0, 0.0), 12.0, 1.7, false)
			_add_aa_gun(Vector3(-145.0, 0.0, -55.0), false)

		3:
			var heli_pts := _loop_waypoints(0.0, -10.0, 130.0, 8, 0.25)
			_add_vehicle(Vehicle.Kind.HELI, heli_pts, randf_range(11.5, 13.5), true, true, randf_range(56.0, 68.0))
			var sam_box := [
				Vector3(145.0, 0.0, -170.0) + _mission_offset,
				Vector3(230.0, 0.0, -170.0) + _mission_offset,
				Vector3(230.0, 0.0, -55.0) + _mission_offset,
				Vector3(145.0, 0.0, -55.0) + _mission_offset,
			]
			_add_vehicle(Vehicle.Kind.SAM, sam_box, 4.4, true, true)
			if Global.difficulty == Global.Difficulty.ACE:
				var m3_bmp := [
					Vector3(-215.0, 0.0, -65.0) + _mission_offset,
					Vector3(-135.0, 0.0, 55.0) + _mission_offset,
				]
				_add_vehicle(Vehicle.Kind.BMP, m3_bmp, 8.6, true, true)
			_add_aa_gun(Vector3(-175.0, 0.0, 45.0), false)
			_add_aa_gun(Vector3(172.0, 0.0, -75.0), false)

		4:
			var p_pts1 := [
				Vector3(-225.0, 0.0, -175.0), Vector3(215.0, 0.0, -120.0),
				Vector3(205.0, 0.0, 165.0), Vector3(-210.0, 0.0, 100.0),
			]
			var p_pts2 := [
				Vector3(220.0, 0.0, -170.0), Vector3(-200.0, 0.0, -135.0),
				Vector3(-220.0, 0.0, 180.0), Vector3(210.0, 0.0, 125.0),
			]
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts1, randf_range(17.5, 21.5), true, false, randf_range(62.0, 76.0))
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts2, randf_range(17.5, 21.5), true, false, randf_range(68.0, 82.0))
			var m4_sam := [
				Vector3(-215.0, 0.0, -80.0), Vector3(-135.0, 0.0, 65.0),
			]
			_add_vehicle(Vehicle.Kind.SAM, m4_sam, 4.6, true, true)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				var m4_bmp := [
					Vector3(145.0, 0.0, -145.0), Vector3(145.0, 0.0, 125.0),
				]
				_add_vehicle(Vehicle.Kind.BMP, m4_bmp, 9.2, true, true)
			if Global.difficulty == Global.Difficulty.ACE:
				var m4_apc := [
					Vector3(-215.0, 0.0, 95.0), Vector3(-135.0, 0.0, 165.0),
				]
				_add_vehicle(Vehicle.Kind.APC, m4_apc, 9.6, true, true, 0.0, true, "btr8")
			_add_aa_gun(Vector3(-180.0, 0.0, 25.0), false)
			_add_aa_gun(Vector3(185.0, 0.0, 50.0), false)

	_offset_targets = false
	if mission_id != 1:
		_spawn_frontline_bonus_targets()
	print("[LisLevel] spawned Combat Mission %d/20 with %d required targets" % [mission_id, _mission_targets_total])


	_spawn_extended_mission_reinforcements(mission_id)

func _spawn_frontline_bonus_targets() -> void:
	var spots := [
		[Vector3(-160.0, 0.0, 145.0), Vector3(1.0, 0.0, 0.0), 12.0],
		[Vector3(-190.0, 0.0, -55.0), Vector3(0.0, 0.0, 1.0), 12.0],
		[Vector3(185.0, 0.0, 85.0), Vector3(-1.0, 0.0, 0.0), 12.0],
	]
	for spot in spots:
		var p: Vector3 = spot[0]
		_add_mission_infantry(p, spot[1] as Vector3, float(spot[2]), 1.65, false)


func _spawn_reinforcement_wave() -> void:
	if _mission_finished or _reinforcement_wave >= 4:
		return
	_reinforcement_wave += 1
	if _reinforcement_wave >= 4:
		var timer := get_node_or_null("ReinforcementTimer") as Timer
		if timer != null:
			timer.stop()
	var anchors := [Vector2(-170.0, 85.0), Vector2(175.0, -35.0), Vector2(-185.0, -70.0), Vector2(170.0, 95.0)]
	var anc: Vector2 = anchors[(_reinforcement_wave - 1) % anchors.size()]
	var dry := _find_dry_spot(anc.x + randf_range(-25.0, 25.0), anc.y + randf_range(-25.0, 25.0))
	_add_mission_infantry(Vector3(dry.x, 0.0, dry.y), Vector3(1.0, 0.0, 0.4), 10.0, 1.75, false)
	_set_flash("ПІДКРІПЛЕННЯ ПРОТИВНИКА · ПІХОТА" if not MenuUI.is_english()
			else "ENEMY REINFORCEMENTS · INFANTRY")


func _spawn_special_mission(mission_id: int) -> void:
	_mission_targets_total = 0
	_mission_targets_destroyed = 0
	_kills.clear()
	_special_index = 0
	_special_hold = 0.0
	_special_zones.clear()
	_special_beacons.clear()
	_special_convoy = null
	_special_convoy_far_timer = 0.0
	_special_convoy_warned = false
	_special_convoy_stall_anchor = Vector3.ZERO
	_special_convoy_stall = 0.0
	_special_convoy_recoveries = 0
	_special_convoy_b = null
	_special_convoy_b_dest = Vector3.ZERO
	_special_convoy_b_start = Vector3.ZERO
	_special_convoy_b_stall_anchor = Vector3.ZERO
	_special_convoy_b_stall = 0.0
	_special_convoy_b_recoveries = 0
	_dawn_defense_pos = Vector3.ZERO
	_dawn_defense_beacon = null
	_reserved_ground_route.clear()
	_special_extract_active = false
	_special_extract_hold = 0.0
	_special_extract_point = _special_ground_point(-176.0, 205.0)
	_special_extract_beacon = null
	_special_pickup_prop = null
	_offset_targets = false
	_intercept_wave = 0
	_intercept_timer = 0.0
	_intercept_warned = false
	_intercept_leaks = 0
	_intercept_missiles.clear()

	match mission_id:
		1:
			_add_special_zone(Vector3(-160.0, 0.0, 145.0), 42.0, 2.0, "РОЗВІДКА 1/3")
			_add_special_zone(Vector3(-185.0, 0.0, -95.0), 42.0, 2.0, "РОЗВІДКА 2/3")
			_add_special_zone(Vector3(185.0, 0.0, -135.0), 44.0, 2.0, "РОЗВІДКА 3/3")
			_spawn_special_guards([
				Vector3(-145.0, 0.0, 95.0), Vector3(-168.0, 0.0, -60.0), Vector3(165.0, 0.0, -95.0),
			])
		2:
			_setup_special_escort()
		3:
			_add_special_zone(Vector3(175.0, 0.0, 92.0), 38.0, 2.5, "ЕВАКУАЦІЯ · ПІЛОТ")
			_add_special_zone(Vector3(-176.0, 0.0, 205.0), 46.0, 2.5, "ЕВАКУАЦІЯ · БАЗА")
			_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], true)
			_spawn_special_guards([
				Vector3(155.0, 0.0, 68.0), Vector3(195.0, 0.0, 115.0),
			])
		4:
			_add_special_zone(Vector3(-150.0, 0.0, 130.0), 36.0, 2.0, "ВАНТАЖ · ЗАБРАТИ")
			_add_special_zone(Vector3(-188.0, 0.0, -100.0), 38.0, 2.0, "ВАНТАЖ · ДОСТАВИТИ")
			_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], false)
			_spawn_special_guards([
				Vector3(-165.0, 0.0, 45.0), Vector3(-195.0, 0.0, -55.0),
			])
		5:
			_spawn_special_strike(false)
		6:
			_spawn_special_strike(true)
		7:
			_spawn_special_rear_convoy()
		8:
			_spawn_special_oreshnik(false)
		9:
			_spawn_special_oreshnik(true)
		10:
			_spawn_special_missile_intercept()
		11:
			_setup_special_dual_escort()
		12:
			_setup_special_dawn_defense()
		13:
			_setup_special_sar_landing()
		14:
			_setup_special_recon_strike()

	if mission_id >= 5 and mission_id <= 10:
		_special_extract_beacon = _spawn_special_beacon(_special_extract_point,
				_txt("ВИХІД · БАЗА", "EXFIL · BASE"), Color(0.35, 0.95, 0.75))
		_special_extract_beacon.visible = false
	print("[LisLevel] spawned Special Operation %d (%s), targets=%d" % [
		mission_id, Global.get_special_mission_name(mission_id), _mission_targets_total
	])


func _build_lis_escort_route(raw_pts: Array) -> Array[Vector3]:
	var seed_pts: Array[Vector3] = []
	for p2 in raw_pts:
		var v2: Vector2 = p2 as Vector2
		seed_pts.append(_special_ground_point(v2.x, v2.y))
	var dry := seed_pts
	if _water_mask != null and _water_mask.ready_ok:
		dry = _water_mask.build_dry_route(seed_pts, true, false)
	var planned := GroundRoutePlanner.plan_polyline(self, dry, 5.6, MAP_GROUND_SAFE - 14.0, false)
	if planned.size() >= 2:
		return planned
	return dry


func _setup_special_escort() -> void:
	var route := _build_lis_escort_route([
		Vector2(-222.0, -225.0), Vector2(-208.0, -125.0),
		Vector2(-195.0, -15.0), Vector2(-198.0, 105.0), Vector2(-208.0, 218.0),
	])
	var vehicle := VEHICLE.new()
	vehicle.kind = Vehicle.Kind.TRUCK
	vehicle.hostile = false
	vehicle.track_drone = false
	vehicle.move_speed = 11.5
	add_child(vehicle)
	vehicle.max_health = 480.0
	vehicle.health = 480.0
	vehicle.global_position = route[0] + Vector3.UP * 0.2
	vehicle.set_waypoints(route)
	vehicle.remove_from_group("combat_target")
	vehicle.add_to_group("escort_convoy")
	vehicle.destroyed.connect(_on_escort_destroyed)
	_special_convoy = vehicle
	_special_convoy_start = route[0]
	_special_convoy_dest = route[route.size() - 1]
	var guard_spots: Array = []
	for t in [0.28, 0.56, 0.82]:
		var p := _point_on_route(route, float(t))
		var dry_g := _find_dry_spot(p.x - 24.0, p.z)
		guard_spots.append(Vector3(dry_g.x, 0.0, dry_g.y))
	_spawn_special_guards(guard_spots)
	var ambush := _point_on_route(route, 0.70)
	var amb_dry := _find_dry_spot(ambush.x + 28.0, ambush.z)
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(amb_dry.x, 0.0, amb_dry.y),
		Vector3(amb_dry.x - 26.0, 0.0, amb_dry.y + 32.0),
	], 5.6, true, false, 0.0, false, "btr8")


func _update_escort_mission(delta: float, drone: Drone) -> void:
	if _special_convoy == null or not is_instance_valid(_special_convoy):
		_special_fail("КОЛОНУ ЗНИЩЕНО — СУПРОВІД ПРОВАЛЕНО")
		return
	var max_leash := maxf(280.0, MAP_GROUND_SAFE * 0.95)
	var dist := drone.global_position.distance_to(_special_convoy.global_position)
	if dist > max_leash:
		_special_convoy_far_timer += delta
		if _special_convoy_far_timer > 4.0 and not _special_convoy_warned:
			_special_convoy_warned = true
			_set_flash(_txt("НЕ ВІДРИВАЙТЕСЯ ВІД КОЛОНИ!", "STAY WITH THE CONVOY!"))
			_play_radio_callout(_txt("ТРИМАЙТЕСЬ БЛИЖЧЕ ДО КОЛОНИ", "KEEP CLOSER TO THE CONVOY"), true)
		if _special_convoy_far_timer > 12.0:
			_special_fail("КОЛОНУ ВТРАЧЕНО — СУПРОВІД ПРОВАЛЕНО")
			return
	else:
		_special_convoy_far_timer = maxf(_special_convoy_far_timer - delta * 2.0, 0.0)
		if _special_convoy_far_timer < 1.0:
			_special_convoy_warned = false
	if _special_convoy.global_position.distance_to(_special_convoy_dest) < 55.0:
		_finish_special_success()
		return
	if _special_convoy_stall_anchor == Vector3.ZERO:
		_special_convoy_stall_anchor = _special_convoy.global_position
	if _special_convoy.global_position.distance_to(_special_convoy_stall_anchor) < 0.35:
		_special_convoy_stall += delta
	else:
		_special_convoy_stall_anchor = _special_convoy.global_position
		_special_convoy_stall = 0.0
	if _special_convoy_stall >= 4.0:
		_special_convoy_stall = 0.0
		_special_convoy_recoveries += 1
		if _special_convoy_recoveries >= 2:
			_special_convoy_recoveries = 0
			var reroute := GroundRoutePlanner.plan(self, _special_convoy.global_position, _special_convoy_dest, 5.2, MAP_GROUND_SAFE - 14.0)
			if reroute.size() >= 2:
				_special_convoy.call("set_waypoints", reroute)
			else:
				_special_convoy.call("escort_emergency_advance")
		else:
			_special_convoy.call("escort_emergency_advance")


func _setup_special_dual_escort() -> void:
	_setup_special_escort()
	var route_b := _build_lis_escort_route([
		Vector2(185.0, -210.0), Vector2(175.0, -90.0),
		Vector2(168.0, 25.0), Vector2(177.0, 76.0),
	])
	var vehicle_b := VEHICLE.new()
	vehicle_b.kind = Vehicle.Kind.TRUCK
	vehicle_b.hostile = false
	vehicle_b.track_drone = false
	vehicle_b.move_speed = 11.0
	add_child(vehicle_b)
	vehicle_b.max_health = 480.0
	vehicle_b.health = 480.0
	vehicle_b.global_position = route_b[0] + Vector3.UP * 0.2
	vehicle_b.set_waypoints(route_b)
	vehicle_b.remove_from_group("combat_target")
	vehicle_b.add_to_group("escort_convoy")
	vehicle_b.destroyed.connect(_on_escort_destroyed)
	_special_convoy_b = vehicle_b
	_special_convoy_b_start = route_b[0]
	_special_convoy_b_dest = route_b[route_b.size() - 1]


func _update_dual_escort_mission(delta: float, drone: Drone) -> void:
	if _special_convoy == null or not is_instance_valid(_special_convoy) \
			or _special_convoy_b == null or not is_instance_valid(_special_convoy_b):
		_special_fail("КОЛОНУ ЗНИЩЕНО — СУПРОВІД ПРОВАЛЕНО")
		return
	var max_leash := maxf(290.0, MAP_GROUND_SAFE)
	var dist := minf(drone.global_position.distance_to(_special_convoy.global_position),
			drone.global_position.distance_to(_special_convoy_b.global_position))
	if dist > max_leash:
		_special_convoy_far_timer += delta
		if _special_convoy_far_timer > 4.0 and not _special_convoy_warned:
			_special_convoy_warned = true
			_set_flash(_txt("НЕ ВІДРИВАЙТЕСЯ ВІД КОЛОН!", "STAY WITH THE CONVOYS!"))
		if _special_convoy_far_timer > 12.0:
			_special_fail("КОЛОНУ ВТРАЧЕНО — СУПРОВІД ПРОВАЛЕНО")
			return
	else:
		_special_convoy_far_timer = maxf(_special_convoy_far_timer - delta * 2.0, 0.0)
	var a_arrived := _special_convoy.global_position.distance_to(_special_convoy_dest) < 55.0
	var b_arrived := _special_convoy_b.global_position.distance_to(_special_convoy_b_dest) < 55.0
	if a_arrived and b_arrived:
		_finish_special_success()
		return
	if not a_arrived:
		if _special_convoy_stall_anchor == Vector3.ZERO:
			_special_convoy_stall_anchor = _special_convoy.global_position
		if _special_convoy.global_position.distance_to(_special_convoy_stall_anchor) < 0.35:
			_special_convoy_stall += delta
		else:
			_special_convoy_stall_anchor = _special_convoy.global_position
			_special_convoy_stall = 0.0
		if _special_convoy_stall >= 4.0:
			_special_convoy_stall = 0.0
			_special_convoy_recoveries += 1
			if _special_convoy_recoveries >= 2:
				_special_convoy_recoveries = 0
				var reroute := GroundRoutePlanner.plan(self, _special_convoy.global_position, _special_convoy_dest, 5.2, MAP_GROUND_SAFE - 14.0)
				if reroute.size() >= 2:
					_special_convoy.call("set_waypoints", reroute)
				else:
					_special_convoy.call("escort_emergency_advance")
			else:
				_special_convoy.call("escort_emergency_advance")
	if not b_arrived:
		if _special_convoy_b_stall_anchor == Vector3.ZERO:
			_special_convoy_b_stall_anchor = _special_convoy_b.global_position
		if _special_convoy_b.global_position.distance_to(_special_convoy_b_stall_anchor) < 0.35:
			_special_convoy_b_stall += delta
		else:
			_special_convoy_b_stall_anchor = _special_convoy_b.global_position
			_special_convoy_b_stall = 0.0
		if _special_convoy_b_stall >= 4.0:
			_special_convoy_b_stall = 0.0
			_special_convoy_b_recoveries += 1
			if _special_convoy_b_recoveries >= 2:
				_special_convoy_b_recoveries = 0
				var reroute_b := GroundRoutePlanner.plan(self, _special_convoy_b.global_position, _special_convoy_b_dest, 5.2, MAP_GROUND_SAFE - 14.0)
				if reroute_b.size() >= 2:
					_special_convoy_b.call("set_waypoints", reroute_b)
				else:
					_special_convoy_b.call("escort_emergency_advance")
			else:
				_special_convoy_b.call("escort_emergency_advance")


func _spawn_special_strike(ew_breach: bool) -> void:
	var sam_route := [
		Vector3(145.0, 0.0, -75.0), Vector3(215.0, 0.0, -75.0),
		Vector3(215.0, 0.0, 65.0), Vector3(145.0, 0.0, 65.0),
	]
	_add_vehicle(Vehicle.Kind.SAM, sam_route, 4.8, true, true)
	var bmp_route := [
		Vector3(-220.0, 0.0, -45.0), Vector3(-135.0, 0.0, -45.0),
		Vector3(-135.0, 0.0, 75.0), Vector3(-220.0, 0.0, 75.0),
	]
	_add_vehicle(Vehicle.Kind.BMP, bmp_route, 9.2, true, true)
	_spawn_special_guards([
		Vector3(-160.0, 0.0, 120.0), Vector3(165.0, 0.0, 45.0),
	], false, "spetsnaz" if ew_breach else "")
	_add_aa_gun(Vector3(-155.0, 0.0, -25.0), false)
	if ew_breach:
		_spawn_special_guards([Vector3(175.0, 0.0, -55.0)], false, "spetsnaz")
		_add_aa_gun(Vector3(185.0, 0.0, -90.0), false)


func _spawn_special_rear_convoy() -> void:
	var btr_route := [
		Vector3(-220.0, 0.0, 60.0), Vector3(-135.0, 0.0, -35.0),
		Vector3(-145.0, 0.0, -135.0), Vector3(-220.0, 0.0, -60.0),
	]
	_add_vehicle(Vehicle.Kind.APC, btr_route, 9.0, true, true, 0.0, true, "btr8")
	var mtsm_route := [
		Vector3(145.0, 0.0, -45.0), Vector3(220.0, 0.0, -45.0),
		Vector3(220.0, 0.0, 75.0), Vector3(145.0, 0.0, 75.0),
	]
	_add_vehicle(Vehicle.Kind.APC, mtsm_route, 7.2, true, true, 0.0, true, "mtsm")
	var ural_route := [
		Vector3(-220.0, 0.0, -140.0), Vector3(-150.0, 0.0, -70.0),
		Vector3(-160.0, 0.0, 35.0),
	]
	_add_vehicle(Vehicle.Kind.TRUCK, ural_route, 8.0, true, false, 0.0, true, "ural")
	_spawn_special_guards([
		Vector3(-165.0, 0.0, 25.0), Vector3(175.0, 0.0, -25.0),
	], true, "spetsnaz")
	_add_aa_gun(Vector3(-185.0, 0.0, -112.0), false)


func _spawn_special_oreshnik(deep_strike: bool) -> void:
	var oreshnik_route := [
		Vector3(145.0, 0.0, -110.0), Vector3(220.0, 0.0, -110.0),
		Vector3(220.0, 0.0, -180.0), Vector3(145.0, 0.0, -180.0),
	]
	_add_vehicle(Vehicle.Kind.SAM, oreshnik_route, 3.6 if deep_strike else 3.4, true, true, 0.0, true, "oreshnik")
	var btr_route := [
		Vector3(-220.0, 0.0, -20.0), Vector3(-140.0, 0.0, -20.0),
		Vector3(-140.0, 0.0, -100.0), Vector3(-220.0, 0.0, -100.0),
	]
	_add_vehicle(Vehicle.Kind.APC, btr_route, 9.2 if deep_strike else 8.6, true, true, 0.0, true, "btr8")
	_add_aa_gun(Vector3(-165.0, 0.0, -45.0), false)
	if deep_strike:
		var sam_route := [
			Vector3(145.0, 0.0, -35.0), Vector3(215.0, 0.0, -35.0),
			Vector3(215.0, 0.0, 55.0), Vector3(145.0, 0.0, 55.0),
		]
		_add_vehicle(Vehicle.Kind.SAM, sam_route, 4.6, true, true)
		var mtsm_route := [
			Vector3(-215.0, 0.0, 20.0), Vector3(-140.0, 0.0, 20.0),
			Vector3(-140.0, 0.0, 95.0), Vector3(-215.0, 0.0, 95.0),
		]
		_add_vehicle(Vehicle.Kind.APC, mtsm_route, 7.2, true, true, 0.0, true, "mtsm")
		_spawn_special_guards([
			Vector3(-175.0, 0.0, 60.0), Vector3(175.0, 0.0, -65.0),
		], true, "spetsnaz")
		_add_aa_gun(Vector3(185.0, 0.0, -125.0), false)
	else:
		var ural_route := [
			Vector3(150.0, 0.0, -45.0), Vector3(215.0, 0.0, 45.0),
		]
		_add_vehicle(Vehicle.Kind.TRUCK, ural_route, 7.2, true, false, 0.0, true, "ural")
		_spawn_special_guards([
			Vector3(-170.0, 0.0, -55.0), Vector3(175.0, 0.0, -75.0),
		], false, "spetsnaz")


func _spawn_missile_wave() -> void:
	var count: int = MISSILE_WAVE_COUNTS[_intercept_wave]
	var wave_no := _intercept_wave + 1
	var edge_x := 760.0
	var lane_half := 520.0
	var lane_step := (lane_half * 2.0) / maxf(float(count) - 1.0, 1.0)
	for i in range(count):
		var lane := randf_range(-lane_half, lane_half) if count == 1 \
				else -lane_half + lane_step * float(i) + randf_range(-8.0, 8.0)
		var goal_lane := clampf(lane + randf_range(-16.0, 16.0), -lane_half, lane_half)
		var altitude := randf_range(76.0, 96.0)
		var speed := randf_range(26.0, 36.0) * Global.get_difficulty_missile_speed_scale()
		_spawn_intercept_target(edge_x, lane, goal_lane, lane_half, altitude, speed)
	_intercept_wave += 1
	_set_flash(_txt("ХВИЛЯ %d — РАКЕТИ В ПОВІТРІ!" % wave_no, "WAVE %d — MISSILES AIRBORNE!" % wave_no))
	_play_alert("incoming")


func _setup_special_dawn_defense() -> void:
	_dawn_defense_pos = _special_ground_point(-176.0, 170.0)
	_dawn_defense_beacon = _spawn_special_beacon(_dawn_defense_pos, "ОПОРНИЙ ПУНКТ", Color(0.95, 0.76, 0.28))
	var bmp_route := [
		_special_ground_point(-230.0, -110.0),
		_special_ground_point(-180.0, 90.0),
	]
	_add_vehicle(Vehicle.Kind.BMP, bmp_route, 7.6, true, true)
	var apc_route := [
		_special_ground_point(-125.0, -95.0),
		_special_ground_point(-160.0, 95.0),
	]
	_add_vehicle(Vehicle.Kind.APC, apc_route, 8.0, true, true, 0.0, true, "btr8")
	if Global.difficulty == Global.Difficulty.ACE:
		var tank_route := [
			_special_ground_point(-185.0, -160.0),
			_special_ground_point(-170.0, 75.0),
		]
		_add_vehicle(Vehicle.Kind.TANK, tank_route, 5.8, true, true)
	_spawn_special_guards([
		Vector3(-200.0, 0.0, 35.0), Vector3(-148.0, 0.0, 45.0),
	], true, "spetsnaz")
	_add_aa_gun(Vector3(-195.0, 0.0, -25.0), false)


func _setup_special_sar_landing() -> void:
	_add_special_zone(Vector3(175.0, 0.0, 95.0), 38.0, 2.5, "РЯТУВАЛЬНА ЗОНА · ПОСАДКА")
	_add_special_zone(Vector3(-176.0, 0.0, 205.0), 44.0, 2.5, "БАЗА · ПОСАДКА")
	_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], true)
	_spawn_special_guards([
		Vector3(155.0, 0.0, 65.0), Vector3(198.0, 0.0, 120.0),
	], false)


func _spawn_kamikaze_drones() -> void:
	super._spawn_kamikaze_drones()
	for kz in get_tree().get_nodes_in_group("enemy_kamikaze"):
		if kz is Node3D:
			var n := kz as Node3D
			var p := n.global_position
			if p.y < 88.0:
				n.global_position = Vector3(p.x, 88.0, p.z)


func _setup_reb() -> void:
	super._setup_reb()
	if _reb != null:
		_reb.base_range_m = maxf(880.0, MAP_FLIGHT_BOUND * 2.6)


func _ew_truck_route() -> Array:
	return [
		Vector3(-275.0, 0.0, -150.0), Vector3(-265.0, 0.0, 120.0),
	]


func _recon_strike_specs() -> Dictionary:
	return {
		"tank": [Vector3(-220.0, 0.0, -90.0), Vector3(-150.0, 0.0, 55.0)],
		"sam": [Vector3(150.0, 0.0, -75.0), Vector3(215.0, 0.0, 65.0)],
		"ew": [Vector3(-275.0, 0.0, -150.0), Vector3(-265.0, 0.0, 120.0)],
		"g1": _special_ground_point(-165.0, 120.0),
		"g2": _special_ground_point(170.0, 45.0),
	}
