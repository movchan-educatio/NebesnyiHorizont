class_name FreestyleCourseProps
extends RefCounted
## Populates every playable map with 56-64 large, themed, fly-through freestyle
## obstacles built from 60 custom Blender PBR architectural .glb models
## (11-13 unique map-styled models per biome: Airport, Promzona, Ruins, Oil Rig,
## Forest) with cached hollow two-sided trimesh collisions and smart exclusions.

const PROP_BASE := "res://Assets/Props/Freestyle/"

const ALL_MODELS: Array[String] = [
	# Airport (13)
	"fs_01_airport_gantry.glb",
	"fs_02_airport_jetway.glb",
	"fs_03_airport_hangar_arch.glb",
	"fs_04_airport_radar_tower.glb",
	"fs_16_ap_blast_deflector.glb",
	"fs_17_ap_approach_lights.glb",
	"fs_18_ap_fuel_farm.glb",
	"fs_19_ap_atc_cab_frame.glb",
	"fs_20_ap_baggage_overpass.glb",
	"fs_21_ap_hangar_door_frame.glb",
	"fs_22_ap_windsock_mast_arch.glb",
	"fs_23_ap_deicing_boom.glb",
	"fs_24_ap_cargo_loader_frame.glb",
	# Promzona / Industrial (13)
	"fs_05_ind_container_tunnel.glb",
	"fs_06_ind_pipe_bridge.glb",
	"fs_07_ind_tower_crane.glb",
	"fs_08_ind_cooling_portal.glb",
	"fs_25_ind_silo_bridge.glb",
	"fs_26_ind_gantry_crane.glb",
	"fs_27_ind_smokestack_pair.glb",
	"fs_28_ind_conveyor_inclined.glb",
	"fs_29_ind_transformer_portal.glb",
	"fs_30_ind_boiler_frame.glb",
	"fs_31_ind_hopper_bay.glb",
	"fs_32_ind_pipe_manifold_arch.glb",
	"fs_33_ind_water_tower.glb",
	# Ruins / City (12)
	"fs_09_ruins_overpass.glb",
	"fs_10_ruins_skybridge.glb",
	"fs_11_ruins_scaffold_tower.glb",
	"fs_34_ruins_panel_arch.glb",
	"fs_35_ruins_collapsed_stair.glb",
	"fs_36_ruins_metro_portal.glb",
	"fs_37_ruins_billboard_frame.glb",
	"fs_38_ruins_brick_archway.glb",
	"fs_39_ruins_elevator_shaft.glb",
	"fs_40_ruins_pedestrian_truss.glb",
	"fs_41_ruins_factory_sawtooth.glb",
	"fs_42_ruins_tram_gantry.glb",
	# Oil Rig / Offshore (11)
	"fs_12_oilrig_helipad_ring.glb",
	"fs_13_oilrig_flare_boom.glb",
	"fs_43_oil_derrick_crown.glb",
	"fs_44_oil_pedestal_crane.glb",
	"fs_45_oil_jacket_truss.glb",
	"fs_46_oil_separator_skid.glb",
	"fs_47_oil_lifeboat_davit.glb",
	"fs_48_oil_comms_mast.glb",
	"fs_49_oil_catwalk_bridge.glb",
	"fs_50_oil_riser_manifold.glb",
	"fs_51_oil_vent_stack.glb",
	# Forest / Woodland (11)
	"fs_14_forest_timber_bridge.glb",
	"fs_15_forest_watchtower.glb",
	"fs_52_for_log_cabin_frame.glb",
	"fs_53_for_stone_aqueduct.glb",
	"fs_54_for_hunting_blind.glb",
	"fs_55_for_logging_gantry.glb",
	"fs_56_for_suspension_bridge.glb",
	"fs_57_for_radio_relay.glb",
	"fs_58_for_stone_gatehouse.glb",
	"fs_59_for_zip_tower.glb",
	"fs_60_for_dam_sluice_frame.glb",
]

const THEME_POOLS: Dictionary = {
	"airport": [
		"fs_01_airport_gantry.glb",
		"fs_02_airport_jetway.glb",
		"fs_03_airport_hangar_arch.glb",
		"fs_04_airport_radar_tower.glb",
		"fs_16_ap_blast_deflector.glb",
		"fs_17_ap_approach_lights.glb",
		"fs_18_ap_fuel_farm.glb",
		"fs_19_ap_atc_cab_frame.glb",
		"fs_20_ap_baggage_overpass.glb",
		"fs_21_ap_hangar_door_frame.glb",
		"fs_22_ap_windsock_mast_arch.glb",
		"fs_23_ap_deicing_boom.glb",
		"fs_24_ap_cargo_loader_frame.glb",
	],
	"promzona": [
		"fs_05_ind_container_tunnel.glb",
		"fs_06_ind_pipe_bridge.glb",
		"fs_07_ind_tower_crane.glb",
		"fs_08_ind_cooling_portal.glb",
		"fs_25_ind_silo_bridge.glb",
		"fs_26_ind_gantry_crane.glb",
		"fs_27_ind_smokestack_pair.glb",
		"fs_28_ind_conveyor_inclined.glb",
		"fs_29_ind_transformer_portal.glb",
		"fs_30_ind_boiler_frame.glb",
		"fs_31_ind_hopper_bay.glb",
		"fs_32_ind_pipe_manifold_arch.glb",
		"fs_33_ind_water_tower.glb",
	],
	"ruins": [
		"fs_09_ruins_overpass.glb",
		"fs_10_ruins_skybridge.glb",
		"fs_11_ruins_scaffold_tower.glb",
		"fs_34_ruins_panel_arch.glb",
		"fs_35_ruins_collapsed_stair.glb",
		"fs_36_ruins_metro_portal.glb",
		"fs_37_ruins_billboard_frame.glb",
		"fs_38_ruins_brick_archway.glb",
		"fs_39_ruins_elevator_shaft.glb",
		"fs_40_ruins_pedestrian_truss.glb",
		"fs_41_ruins_factory_sawtooth.glb",
		"fs_42_ruins_tram_gantry.glb",
	],
	"oilrig": [
		"fs_12_oilrig_helipad_ring.glb",
		"fs_13_oilrig_flare_boom.glb",
		"fs_43_oil_derrick_crown.glb",
		"fs_44_oil_pedestal_crane.glb",
		"fs_45_oil_jacket_truss.glb",
		"fs_46_oil_separator_skid.glb",
		"fs_47_oil_lifeboat_davit.glb",
		"fs_48_oil_comms_mast.glb",
		"fs_49_oil_catwalk_bridge.glb",
		"fs_50_oil_riser_manifold.glb",
		"fs_51_oil_vent_stack.glb",
	],
	"forest": [
		"fs_14_forest_timber_bridge.glb",
		"fs_15_forest_watchtower.glb",
		"fs_52_for_log_cabin_frame.glb",
		"fs_53_for_stone_aqueduct.glb",
		"fs_54_for_hunting_blind.glb",
		"fs_55_for_logging_gantry.glb",
		"fs_56_for_suspension_bridge.glb",
		"fs_57_for_radio_relay.glb",
		"fs_58_for_stone_gatehouse.glb",
		"fs_59_for_zip_tower.glb",
		"fs_60_for_dam_sluice_frame.glb",
	],
}

# Pure RefCounted resource cache (zero orphan Node3D leaks on exit):
# model_file -> Array of { "mesh": Mesh, "xform": Transform3D, "shape": ConcavePolygonShape3D }
static var _part_cache: Dictionary = {}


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

	var pool: Array = THEME_POOLS.get(theme, THEME_POOLS["promzona"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("freestyle_props_pbr60_%s" % theme)

	var placed_xz: Array[Vector2] = []
	var spawn_xz := Vector2(spawn_pos.x, spawn_pos.z)
	var count := clampi(target_count, 50, 72)
	var placed := 0
	var colliders_added := 0

	for _attempt in range(count * 9):
		if placed >= count:
			break
		var t_ring := float(placed) / float(count)
		var r := lerpf(min_radius, max_radius, pow(t_ring, 0.85)) + rng.randf_range(-18.0, 18.0)
		r = clampf(r, min_radius, max_radius)
		var ang := (float(placed) * 2.399963) + rng.randf_range(-0.35, 0.35) # golden-angle spread
		var wx := spawn_xz.x + cos(ang) * r
		var wz := spawn_xz.y + sin(ang) * r
		var p2 := Vector2(wx, wz)

		if p2.distance_to(spawn_xz) < 36.0:
			continue
		if _is_excluded(wx, wz, exclusions):
			continue
		var too_close := false
		for prev in placed_xz:
			if prev.distance_to(p2) < 26.0:
				too_close = true
				break
		if too_close:
			continue

		var wy := float(surface_h_fn.call(wx, wz)) if surface_h_fn.is_valid() else 0.0
		if theme == "oilrig":
			wy = maxf(wy, 2.5)
		var yaw := rng.randf_range(0.0, TAU)
		var model_file: String = pool[placed % pool.size()]
		var sc := rng.randf_range(0.88, 1.14)

		var prop := _instantiate_prop(model_file, sc, true)
		if prop == null:
			continue
		prop.name = "FSProp_%s_%02d" % [theme, placed + 1]
		prop.position = Vector3(wx, wy, wz)
		prop.rotation.y = yaw
		root.add_child(prop)

		var col_body := prop.get_node_or_null("PropCol")
		if col_body != null:
			colliders_added += col_body.get_child_count()

		placed_xz.append(p2)
		placed += 1

	print("[FreestyleCourseProps] theme=%s placed=%d PBR models (%d unique in pool, %d trimesh colliders)" % [
		theme, placed, pool.size(), colliders_added
	])
	return root


static func load_model_instance(model_file: String) -> Node3D:
	return _instantiate_prop(model_file, 1.0, false)


static func clear_cache() -> void:
	_part_cache.clear()


static func _instantiate_prop(model_file: String, uniform_scale: float, with_collision: bool) -> Node3D:
	var parts := _get_or_load_parts(model_file)
	if parts.is_empty():
		return null

	var root := Node3D.new()
	var body: StaticBody3D = null
	if with_collision:
		body = StaticBody3D.new()
		body.name = "PropCol"
		body.collision_layer = 1
		body.collision_mask = 1
		body.scale = Vector3.ONE * uniform_scale
		root.add_child(body)

	var visual := Node3D.new()
	visual.name = "Visual"
	visual.scale = Vector3.ONE * uniform_scale
	root.add_child(visual)

	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p["mesh"]
		mi.transform = p["xform"]
		mi.visibility_range_end = 740.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		visual.add_child(mi)

		if body != null and p["shape"] != null:
			var cs := CollisionShape3D.new()
			cs.shape = p["shape"]
			cs.transform = p["xform"]
			body.add_child(cs)

	return root


static func _get_or_load_parts(model_file: String) -> Array:
	if _part_cache.has(model_file):
		return _part_cache[model_file]

	var res_path := PROP_BASE + model_file
	var scene_root: Node3D = null

	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path)
		if loaded is PackedScene:
			scene_root = (loaded as PackedScene).instantiate() as Node3D

	if scene_root == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var err := doc.append_from_file(abs_path, state)
			if err == OK:
				scene_root = doc.generate_scene(state) as Node3D

	if scene_root == null:
		push_warning("[FreestyleCourseProps] Failed to load model: %s" % res_path)
		return []

	var parts: Array = []
	_extract_parts(scene_root, Transform3D.IDENTITY, parts)
	scene_root.free()

	_part_cache[model_file] = parts
	return parts


static func _extract_parts(node: Node, parent_xform: Transform3D, parts: Array) -> void:
	var cur_xform := parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var shape := mi.mesh.create_trimesh_shape()
			if shape is ConcavePolygonShape3D:
				(shape as ConcavePolygonShape3D).backface_collision = true
			parts.append({
				"mesh": mi.mesh,
				"xform": cur_xform,
				"shape": shape,
			})

	for child in node.get_children():
		_extract_parts(child, cur_xform, parts)


static func _is_excluded(x: float, z: float, exclusions: Array) -> bool:
	for ex in exclusions:
		if ex is Array and ex.size() >= 4:
			if x >= float(ex[0]) - 10.0 and x <= float(ex[2]) + 10.0 \
					and z >= float(ex[1]) - 10.0 and z <= float(ex[3]) + 10.0:
				return true
		elif ex is Vector3:
			if Vector2(x, z).distance_to(Vector2((ex as Vector3).x, (ex as Vector3).z)) < 22.0:
				return true
		elif ex is Vector2:
			if Vector2(x, z).distance_to(ex as Vector2) < 22.0:
				return true
	return false
