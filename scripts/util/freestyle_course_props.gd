class_name FreestyleCourseProps
extends RefCounted
## Populates every playable map with 56-64 large, biome-styled, fly-through
## freestyle structures built from 60 custom Blender PBR architectural .glb
## models (11-13 unique models per map) with:
##   - Real-world architectural scaling (50-72m river/canal bridges, 28-44m
##     hangars/gantries/towers, 4-12m clear fly-through gaps for FPV drones)
##   - Context-aware placement: bridges span perpendicular across real rivers
##     (Forest river_water, Promzona canal & northern river); dry-land props
##     avoid water channels; Airport/Ruins structures align to runway/street axes
##   - Cached hollow two-sided trimesh collisions with thin-snag filtering
##     (beacons/glass non-blocking; all structural beams/piers/arches solid).

const PROP_BASE := "res://Assets/Props/Freestyle/"
const FrontlineTerrainScript := preload("res://scripts/util/frontline_terrain.gd")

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

# Dedicated bridge models placed specifically across rivers/canals (never random flat grass!)
const WATER_BRIDGE_POOLS: Dictionary = {
	"forest": [
		"fs_14_forest_timber_bridge.glb",
		"fs_53_for_stone_aqueduct.glb",
		"fs_56_for_suspension_bridge.glb",
		"fs_60_for_dam_sluice_frame.glb",
	],
	"promzona": [
		"fs_06_ind_pipe_bridge.glb",
		"fs_25_ind_silo_bridge.glb",
		"fs_28_ind_conveyor_inclined.glb",
		"fs_32_ind_pipe_manifold_arch.glb",
	],
}

# Land-based pools per map (bridges excluded from random land scatter on river maps)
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
		"fs_07_ind_tower_crane.glb",
		"fs_08_ind_cooling_portal.glb",
		"fs_26_ind_gantry_crane.glb",
		"fs_27_ind_smokestack_pair.glb",
		"fs_29_ind_transformer_portal.glb",
		"fs_30_ind_boiler_frame.glb",
		"fs_31_ind_hopper_bay.glb",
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
		"fs_15_forest_watchtower.glb",
		"fs_52_for_log_cabin_frame.glb",
		"fs_54_for_hunting_blind.glb",
		"fs_55_for_logging_gantry.glb",
		"fs_57_for_radio_relay.glb",
		"fs_58_for_stone_gatehouse.glb",
		"fs_59_for_zip_tower.glb",
	],
}

# Real-world architectural scale ranges (min, max) guaranteeing generous FPV
# fly-through clearances (3.5-18m) and monumental scale for bridges/hangars.
const MODEL_SCALE_RANGE: Dictionary = {
	# Forest river bridges & aqueducts (2.6x-3.2x -> 54-76m long spanning the 72m river!)
	"fs_14_forest_timber_bridge.glb": Vector2(2.75, 3.15),
	"fs_53_for_stone_aqueduct.glb": Vector2(2.65, 3.05),
	"fs_56_for_suspension_bridge.glb": Vector2(2.85, 3.25),
	"fs_60_for_dam_sluice_frame.glb": Vector2(2.55, 2.95),
	# Promzona canal/river crossings (2.1x-2.6x -> 44-56m spans!)
	"fs_06_ind_pipe_bridge.glb": Vector2(2.15, 2.50),
	"fs_25_ind_silo_bridge.glb": Vector2(1.95, 2.30),
	"fs_28_ind_conveyor_inclined.glb": Vector2(2.05, 2.40),
	"fs_32_ind_pipe_manifold_arch.glb": Vector2(2.10, 2.45),
	# Widebody Airport hangars, portals, jetways & bridges (1.45x-1.85x)
	"fs_01_airport_gantry.glb": Vector2(1.45, 1.75),
	"fs_02_airport_jetway.glb": Vector2(1.50, 1.80),
	"fs_03_airport_hangar_arch.glb": Vector2(1.55, 1.85),
	"fs_20_ap_baggage_overpass.glb": Vector2(1.55, 1.85),
	"fs_21_ap_hangar_door_frame.glb": Vector2(1.55, 1.85),
	"fs_23_ap_deicing_boom.glb": Vector2(1.45, 1.70),
	# Urban Ruins overpasses, skybridges, colonnades & buildings (1.45x-1.85x)
	"fs_09_ruins_overpass.glb": Vector2(1.60, 1.95),
	"fs_10_ruins_skybridge.glb": Vector2(1.55, 1.85),
	"fs_34_ruins_panel_arch.glb": Vector2(1.45, 1.70),
	"fs_35_ruins_collapsed_stair.glb": Vector2(1.40, 1.65),
	"fs_36_ruins_metro_portal.glb": Vector2(1.45, 1.70),
	"fs_38_ruins_brick_archway.glb": Vector2(1.55, 1.85),
	"fs_39_ruins_elevator_shaft.glb": Vector2(1.40, 1.65),
	"fs_40_ruins_pedestrian_truss.glb": Vector2(1.60, 1.90),
	"fs_41_ruins_factory_sawtooth.glb": Vector2(1.50, 1.75),
	"fs_42_ruins_tram_gantry.glb": Vector2(1.45, 1.75),
	# Offshore Oil Rig massive marine modules (1.45x-1.85x)
	"fs_12_oilrig_helipad_ring.glb": Vector2(1.45, 1.70),
	"fs_13_oilrig_flare_boom.glb": Vector2(1.45, 1.75),
	"fs_43_oil_derrick_crown.glb": Vector2(1.45, 1.70),
	"fs_44_oil_pedestal_crane.glb": Vector2(1.45, 1.70),
	"fs_45_oil_jacket_truss.glb": Vector2(1.55, 1.85),
	"fs_49_oil_catwalk_bridge.glb": Vector2(1.65, 1.95),
}

const DEFAULT_SCALE_RANGE := Vector2(1.30, 1.55)

# Pure RefCounted resource cache (zero orphan Node3D leaks on exit):
# model_file -> Array of { "mesh": Mesh, "xform": Transform3D, "shape": ConcavePolygonShape3D }
static var _part_cache: Dictionary = {}


static func populate_async(level: Node3D, theme: String, surface_h_fn: Callable,
		exclusions: Array = [], spawn_pos: Vector3 = Vector3.ZERO,
		target_count: int = 60, min_radius: float = 42.0, max_radius: float = 420.0,
		yield_cb: Callable = Callable()) -> Node3D:
	if level == null or not is_instance_valid(level):
		return null
	var existing := level.get_node_or_null("FreestyleThemedProps") as Node3D
	if existing != null:
		return existing

	var root := Node3D.new()
	root.name = "FreestyleThemedProps"
	level.add_child(root)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("freestyle_props_pbr60_v2_%s" % theme)

	var placed_xz: Array[Vector2] = []
	var spawn_xz := Vector2(spawn_pos.x, spawn_pos.z)
	var count := clampi(target_count, 50, 72)
	var placed := 0
	var bridges_placed := 0
	var colliders_added := 0
	var slice_start_us := Time.get_ticks_usec()

	if theme == "forest":
		var river_pool: Array = WATER_BRIDGE_POOLS["forest"]
		var z_crossings: Array[float] = [-360.0, -255.0, -145.0, -35.0, 85.0, 195.0, 305.0, 395.0]
		for bi in range(z_crossings.size()):
			var bz: float = z_crossings[bi]
			var bx: float = FrontlineTerrainScript.forest_river_x(bz)
			var p2 := Vector2(bx, bz)
			if p2.distance_to(spawn_xz) < 38.0:
				continue
			var dx_dz: float = (FrontlineTerrainScript.forest_river_x(bz + 12.0) - FrontlineTerrainScript.forest_river_x(bz - 12.0)) / 24.0
			var yaw: float = -atan(dx_dz)
			var model_file: String = river_pool[bi % river_pool.size()]
			var sc: float = _pick_scale(model_file, rng)
			var wy: float = FrontlineTerrainScript.FOREST_WATER_Y - 1.5
			var prop := _instantiate_prop(model_file, sc, true)
			if prop == null:
				continue
			prop.name = "FSBridge_%s_%02d" % [theme, bi + 1]
			prop.position = Vector3(bx, wy, bz)
			prop.rotation.y = yaw
			root.add_child(prop)
			colliders_added += _count_colliders(prop)
			placed_xz.append(p2)
			placed += 1
			bridges_placed += 1
			if yield_cb.is_valid() and Time.get_ticks_usec() - slice_start_us > 36000:
				await yield_cb.call(-1.0, "")
				if not is_instance_valid(root):
					return null
				slice_start_us = Time.get_ticks_usec()
	elif theme == "promzona":
		var canal_pool: Array = WATER_BRIDGE_POOLS["promzona"]
		var canal_xs: Array[float] = [-310.0, -210.0, -95.0, 95.0, 215.0, 320.0]
		for bi in range(canal_xs.size()):
			var bx: float = canal_xs[bi]
			var bz: float = _promzona_canal_z(bx)
			var p2 := Vector2(bx, bz)
			if p2.distance_to(spawn_xz) < 42.0:
				continue
			var dz_dx: float = (_promzona_canal_z(bx + 10.0) - _promzona_canal_z(bx - 10.0)) / 20.0
			var yaw: float = PI * 0.5 - atan(dz_dx)
			var model_file: String = canal_pool[bi % canal_pool.size()]
			var sc: float = _pick_scale(model_file, rng)
			var bank_y: float = maxf(
				float(surface_h_fn.call(bx, bz - 22.0)) if surface_h_fn.is_valid() else 0.0,
				float(surface_h_fn.call(bx, bz + 22.0)) if surface_h_fn.is_valid() else 0.0
			)
			var wy: float = bank_y - 1.2
			var prop := _instantiate_prop(model_file, sc, true)
			if prop == null:
				continue
			prop.name = "FSCanalBridge_%02d" % (bi + 1)
			prop.position = Vector3(bx, wy, bz)
			prop.rotation.y = yaw
			root.add_child(prop)
			colliders_added += _count_colliders(prop)
			placed_xz.append(p2)
			placed += 1
			bridges_placed += 1
			if yield_cb.is_valid() and Time.get_ticks_usec() - slice_start_us > 36000:
				await yield_cb.call(-1.0, "")
				if not is_instance_valid(root):
					return null
				slice_start_us = Time.get_ticks_usec()
		var nriv_xs: Array[float] = [-150.0, 55.0, 175.0]
		for bi in range(nriv_xs.size()):
			var bx: float = nriv_xs[bi]
			var bz: float = _promzona_north_river_z(bx)
			var p2 := Vector2(bx, bz)
			var dz_dx: float = (_promzona_north_river_z(bx + 10.0) - _promzona_north_river_z(bx - 10.0)) / 20.0
			var yaw: float = PI * 0.5 - atan(dz_dx)
			var model_file: String = canal_pool[(bi + 1) % canal_pool.size()]
			var sc: float = _pick_scale(model_file, rng)
			var bank_y: float = maxf(
				float(surface_h_fn.call(bx, bz - 20.0)) if surface_h_fn.is_valid() else 0.0,
				float(surface_h_fn.call(bx, bz + 20.0)) if surface_h_fn.is_valid() else 0.0
			)
			var prop := _instantiate_prop(model_file, sc, true)
			if prop == null:
				continue
			prop.name = "FSRiverBridge_%02d" % (bi + 1)
			prop.position = Vector3(bx, bank_y - 1.2, bz)
			prop.rotation.y = yaw
			root.add_child(prop)
			colliders_added += _count_colliders(prop)
			placed_xz.append(p2)
			placed += 1
			bridges_placed += 1
			if yield_cb.is_valid() and Time.get_ticks_usec() - slice_start_us > 36000:
				await yield_cb.call(-1.0, "")
				if not is_instance_valid(root):
					return null
				slice_start_us = Time.get_ticks_usec()

	var pool: Array = THEME_POOLS.get(theme, THEME_POOLS["promzona"])
	var min_spacing: float = 34.0
	for attempt in range(count * 20):
		if placed >= count:
			break
		var t_ring := float(placed) / float(count)
		var r := lerpf(min_radius, max_radius, pow(t_ring, 0.85)) + rng.randf_range(-32.0, 32.0)
		r = clampf(r, min_radius, max_radius)
		var ang := (float(attempt) * 2.399963) + rng.randf_range(-0.35, 0.35)
		var wx := spawn_xz.x + cos(ang) * r
		var wz := spawn_xz.y + sin(ang) * r
		var p2 := Vector2(wx, wz)
		if p2.distance_to(spawn_xz) < 40.0:
			continue
		if _is_excluded(wx, wz, exclusions):
			continue
		if _is_in_water_channel(theme, wx, wz):
			continue
		var too_close := false
		for prev in placed_xz:
			if prev.distance_to(p2) < min_spacing:
				too_close = true
				break
		if too_close:
			continue
		var wy := float(surface_h_fn.call(wx, wz)) if surface_h_fn.is_valid() else 0.0
		if theme == "forest" and FrontlineTerrainScript.forest_is_water(wx, wz, wy):
			continue
		if theme == "oilrig":
			wy = maxf(wy, 0.0)
		else:
			wy -= 0.45
		var model_file: String = pool[placed % pool.size()]
		var sc: float = _pick_scale(model_file, rng)
		var yaw: float
		if theme == "airport" or theme == "ruins":
			yaw = float(rng.randi_range(0, 3)) * (PI * 0.5)
		else:
			yaw = rng.randf_range(0.0, TAU)
		var prop := _instantiate_prop(model_file, sc, true)
		if prop == null:
			continue
		prop.name = "FSProp_%s_%02d" % [theme, placed + 1]
		if theme != "oilrig" and surface_h_fn.is_valid():
			wy = _grounded_prop_y(prop, wx, wz, yaw, surface_h_fn, wy)
		prop.position = Vector3(wx, wy, wz)
		prop.rotation.y = yaw
		root.add_child(prop)
		colliders_added += _count_colliders(prop)
		placed_xz.append(p2)
		placed += 1
		if yield_cb.is_valid() and Time.get_ticks_usec() - slice_start_us > 36000:
			await yield_cb.call(-1.0, "")
			if not is_instance_valid(root):
				return null
			slice_start_us = Time.get_ticks_usec()

	print("[FreestyleCourseProps] async theme=%s placed=%d (bridges=%d, land=%d, colliders=%d)" % [
		theme, placed, bridges_placed, placed - bridges_placed, colliders_added])
	return root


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

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("freestyle_props_pbr60_v2_%s" % theme)

	var placed_xz: Array[Vector2] = []
	var spawn_xz := Vector2(spawn_pos.x, spawn_pos.z)
	var count := clampi(target_count, 50, 72)
	var placed := 0
	var bridges_placed := 0
	var colliders_added := 0

	# -------------------------------------------------------------------------
	# PASS 1: Context-aware grand bridges spanning real rivers & canals!
	# -------------------------------------------------------------------------
	if theme == "forest":
		var river_pool: Array = WATER_BRIDGE_POOLS["forest"]
		# Well-spaced river crossings along LisLevel's winding river_water (z in -380..+380)
		var z_crossings: Array[float] = [-360.0, -255.0, -145.0, -35.0, 85.0, 195.0, 305.0, 395.0]
		for bi in range(z_crossings.size()):
			var bz: float = z_crossings[bi]
			var bx: float = FrontlineTerrainScript.forest_river_x(bz)
			var p2 := Vector2(bx, bz)
			if p2.distance_to(spawn_xz) < 38.0:
				continue
			# Compute river tangent dx/dz so bridge spans perpendicular across water
			var dx_dz: float = (FrontlineTerrainScript.forest_river_x(bz + 12.0) - FrontlineTerrainScript.forest_river_x(bz - 12.0)) / 24.0
			# Model spans along local X; rotating by -atan(dx_dz) aligns local X perpendicular to river flow
			var yaw: float = -atan(dx_dz)
			var model_file: String = river_pool[bi % river_pool.size()]
			var sc: float = _pick_scale(model_file, rng)
			# Ground piers firmly into riverbed / banks (1.5m below water surface y=-12)
			var wy: float = FrontlineTerrainScript.FOREST_WATER_Y - 1.5
			var prop := _instantiate_prop(model_file, sc, true)
			if prop == null:
				continue
			prop.name = "FSBridge_%s_%02d" % [theme, bi + 1]
			prop.position = Vector3(bx, wy, bz)
			prop.rotation.y = yaw
			root.add_child(prop)
			colliders_added += _count_colliders(prop)
			placed_xz.append(p2)
			placed += 1
			bridges_placed += 1

	elif theme == "promzona":
		var canal_pool: Array = WATER_BRIDGE_POOLS["promzona"]
		# Span across central canal (canal_z = 10 + 12*sin(x*0.012)) and northern river (-170 + 10*sin(x*0.015))
		var canal_xs: Array[float] = [-310.0, -210.0, -95.0, 95.0, 215.0, 320.0]
		for bi in range(canal_xs.size()):
			var bx: float = canal_xs[bi]
			var bz: float = _promzona_canal_z(bx)
			var p2 := Vector2(bx, bz)
			if p2.distance_to(spawn_xz) < 42.0:
				continue
			var dz_dx: float = (_promzona_canal_z(bx + 10.0) - _promzona_canal_z(bx - 10.0)) / 20.0
			# Canal runs along X; rotate bridge local X by PI/2 + atan(dz_dx) so it spans across Z!
			var yaw: float = PI * 0.5 - atan(dz_dx)
			var model_file: String = canal_pool[bi % canal_pool.size()]
			var sc: float = _pick_scale(model_file, rng)
			var bank_y: float = maxf(
				float(surface_h_fn.call(bx, bz - 22.0)) if surface_h_fn.is_valid() else 0.0,
				float(surface_h_fn.call(bx, bz + 22.0)) if surface_h_fn.is_valid() else 0.0
			)
			var wy: float = bank_y - 1.2
			var prop := _instantiate_prop(model_file, sc, true)
			if prop == null:
				continue
			prop.name = "FSCanalBridge_%02d" % (bi + 1)
			prop.position = Vector3(bx, wy, bz)
			prop.rotation.y = yaw
			root.add_child(prop)
			colliders_added += _count_colliders(prop)
			placed_xz.append(p2)
			placed += 1
			bridges_placed += 1

		# Also add 3 northern river industrial crossings
		var nriv_xs: Array[float] = [-150.0, 55.0, 175.0]
		for bi in range(nriv_xs.size()):
			var bx: float = nriv_xs[bi]
			var bz: float = _promzona_north_river_z(bx)
			var p2 := Vector2(bx, bz)
			var dz_dx: float = (_promzona_north_river_z(bx + 10.0) - _promzona_north_river_z(bx - 10.0)) / 20.0
			var yaw: float = PI * 0.5 - atan(dz_dx)
			var model_file: String = canal_pool[(bi + 1) % canal_pool.size()]
			var sc: float = _pick_scale(model_file, rng)
			var bank_y: float = maxf(
				float(surface_h_fn.call(bx, bz - 20.0)) if surface_h_fn.is_valid() else 0.0,
				float(surface_h_fn.call(bx, bz + 20.0)) if surface_h_fn.is_valid() else 0.0
			)
			var prop := _instantiate_prop(model_file, sc, true)
			if prop == null:
				continue
			prop.name = "FSRiverBridge_%02d" % (bi + 1)
			prop.position = Vector3(bx, bank_y - 1.2, bz)
			prop.rotation.y = yaw
			root.add_child(prop)
			colliders_added += _count_colliders(prop)
			placed_xz.append(p2)
			placed += 1
			bridges_placed += 1

	# -------------------------------------------------------------------------
	# PASS 2: Land / offshore themed freestyle structures with real-world scale
	# -------------------------------------------------------------------------
	var pool: Array = THEME_POOLS.get(theme, THEME_POOLS["promzona"])
	var min_spacing: float = 34.0 # wider spacing for larger real-world scale models

	for attempt in range(count * 20):
		if placed >= count:
			break
		var t_ring := float(placed) / float(count)
		var r := lerpf(min_radius, max_radius, pow(t_ring, 0.85)) + rng.randf_range(-32.0, 32.0)
		r = clampf(r, min_radius, max_radius)
		var ang := (float(attempt) * 2.399963) + rng.randf_range(-0.35, 0.35)
		var wx := spawn_xz.x + cos(ang) * r
		var wz := spawn_xz.y + sin(ang) * r
		var p2 := Vector2(wx, wz)

		if p2.distance_to(spawn_xz) < 40.0:
			continue
		if _is_excluded(wx, wz, exclusions):
			continue
		if _is_in_water_channel(theme, wx, wz):
			continue

		var too_close := false
		for prev in placed_xz:
			if prev.distance_to(p2) < min_spacing:
				too_close = true
				break
		if too_close:
			continue

		var wy := float(surface_h_fn.call(wx, wz)) if surface_h_fn.is_valid() else 0.0
		if theme == "forest" and FrontlineTerrainScript.forest_is_water(wx, wz, wy):
			continue
		if theme == "oilrig":
			wy = maxf(wy, 0.0)
		else:
			# Seat foundations 0.45m into sloped terrain so piers never float
			wy -= 0.45

		var model_file: String = pool[placed % pool.size()]
		var sc: float = _pick_scale(model_file, rng)
		var yaw: float
		if theme == "airport" or theme == "ruins":
			# Align urban/airport structures to clean 90-degree cardinal axes
			yaw = float(rng.randi_range(0, 3)) * (PI * 0.5)
		else:
			yaw = rng.randf_range(0.0, TAU)

		var prop := _instantiate_prop(model_file, sc, true)
		if prop == null:
			continue
		prop.name = "FSProp_%s_%02d" % [theme, placed + 1]
		if theme != "oilrig" and surface_h_fn.is_valid():
			wy = _grounded_prop_y(prop, wx, wz, yaw, surface_h_fn, wy)
		prop.position = Vector3(wx, wy, wz)
		prop.rotation.y = yaw
		root.add_child(prop)

		colliders_added += _count_colliders(prop)
		placed_xz.append(p2)
		placed += 1

	print("[FreestyleCourseProps] theme=%s placed=%d (bridges=%d, land=%d, colliders=%d)" % [
		theme, placed, bridges_placed, placed - bridges_placed, colliders_added
	])
	return root


static func _promzona_canal_z(x: float) -> float:
	return 10.0 + 12.0 * sin(x * 0.012)


static func _promzona_north_river_z(x: float) -> float:
	return -170.0 + 10.0 * sin(x * 0.015)


static func _is_in_water_channel(theme: String, x: float, z: float) -> bool:
	if theme == "forest":
		return absf(x - FrontlineTerrainScript.forest_river_x(z)) < 52.0
	if theme == "promzona":
		if absf(z - _promzona_canal_z(x)) < 32.0:
			return true
		if absf(z - _promzona_north_river_z(x)) < 28.0:
			return true
	return false


static func _pick_scale(model_file: String, rng: RandomNumberGenerator) -> float:
	var sr: Vector2 = MODEL_SCALE_RANGE.get(model_file, DEFAULT_SCALE_RANGE)
	return rng.randf_range(sr.x, sr.y)


static func _count_colliders(prop: Node3D) -> int:
	var col_body := prop.get_node_or_null("PropCol")
	return col_body.get_child_count() if col_body != null else 0


static func load_model_instance(model_file: String) -> Node3D:
	return _instantiate_prop(model_file, 1.0, false)


static func clear_cache() -> void:
	_part_cache.clear()


## Seat a decorative land prop using the scaled and rotated visual bounds,
## rather than assuming every imported model has its origin at ground level.
static func _grounded_prop_y(prop: Node3D, x: float, z: float, yaw: float,
		surface_h_fn: Callable, fallback_y: float) -> float:
	var visual := prop.get_node_or_null("Visual") as Node3D
	if visual == null:
		return fallback_y
	var yaw_xform := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	var bounds := AABB()
	var found := false
	for child in visual.get_children():
		var mesh_node := child as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var box: AABB = (yaw_xform * visual.transform * mesh_node.transform) * mesh_node.mesh.get_aabb()
		bounds = bounds.merge(box) if found else box
		found = true
	if not found:
		return fallback_y
	var low_ground := float(surface_h_fn.call(x, z))
	for dx in [bounds.position.x, bounds.end.x]:
		for dz in [bounds.position.z, bounds.end.z]:
			low_ground = minf(low_ground, float(surface_h_fn.call(x + float(dx), z + float(dz))))
	return low_ground - bounds.position.y - 0.10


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
		mi.visibility_range_end = 820.0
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

	var use_disk_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var disk_path := ""
	var disk_faces: Dictionary = {}
	var disk_dirty := false
	if use_disk_cache:
		disk_path = "user://terrain_cache/fs_faces_v1_%s_%d.bin" % [
			model_file.get_basename(),
			FileAccess.get_modified_time(res_path),
		]
		if FileAccess.file_exists(disk_path):
			var rf := FileAccess.open(disk_path, FileAccess.READ)
			if rf != null:
				if rf.get_buffer(4).get_string_from_ascii() == "FSF1":
					var cnt := rf.get_32()
					for _i in range(cnt):
						var idx_k := rf.get_32()
						var blen := rf.get_32()
						if blen > 0:
							disk_faces[idx_k] = rf.get_buffer(blen).to_vector3_array()
				rf.close()

	var parts: Array = []
	var dirty_box := [disk_dirty]
	_extract_parts(scene_root, Transform3D.IDENTITY, parts, disk_faces, use_disk_cache, dirty_box)
	scene_root.free()

	if use_disk_cache and bool(dirty_box[0]) and not disk_path.is_empty() and not disk_faces.is_empty():
		DirAccess.make_dir_recursive_absolute("user://terrain_cache")
		var wf := FileAccess.open(disk_path, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer("FSF1".to_ascii_buffer())
			wf.store_32(disk_faces.size())
			for k_v in disk_faces.keys():
				var raw: PackedByteArray = (disk_faces[k_v] as PackedVector3Array).to_byte_array()
				wf.store_32(int(k_v))
				wf.store_32(raw.size())
				wf.store_buffer(raw)
			wf.close()

	_part_cache[model_file] = parts
	return parts


static func _extract_parts(node: Node, parent_xform: Transform3D, parts: Array,
		disk_faces: Dictionary = {}, use_disk_cache: bool = false, dirty_box: Array = [false]) -> void:
	var cur_xform := parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			# Keep hollow two-sided trimesh collisions on all structural parts,
			# but skip tiny decorative beacons/glass so drones never snag on
			# invisible/micro details when flying through tight gaps!
			var nlow := mi.name.to_lower()
			var is_decor := ("emit_" in nlow) or ("glass_" in nlow) or (mi.mesh.get_aabb().size.length() < 0.12)
			var shape: Shape3D = null
			var part_idx := parts.size()
			if not is_decor:
				var faces: PackedVector3Array = disk_faces.get(part_idx, PackedVector3Array()) as PackedVector3Array
				if faces.is_empty():
					faces = mi.mesh.get_faces()
					if use_disk_cache and not faces.is_empty():
						disk_faces[part_idx] = faces
						dirty_box[0] = true
				if not faces.is_empty():
					var tri := ConcavePolygonShape3D.new()
					tri.backface_collision = true
					tri.set_faces(faces)
					shape = tri
			parts.append({
				"mesh": mi.mesh,
				"xform": cur_xform,
				"shape": shape,
			})

	for child in node.get_children():
		_extract_parts(child, cur_xform, parts, disk_faces, use_disk_cache, dirty_box)


static func _is_excluded(x: float, z: float, exclusions: Array) -> bool:
	for ex in exclusions:
		if ex is Array and ex.size() >= 4:
			if x >= float(ex[0]) - 12.0 and x <= float(ex[2]) + 12.0 \
					and z >= float(ex[1]) - 12.0 and z <= float(ex[3]) + 12.0:
				return true
		elif ex is Rect2:
			var r: Rect2 = (ex as Rect2).grow(10.0)
			if r.has_point(Vector2(x, z)):
				return true
		elif ex is Vector3:
			if Vector2(x, z).distance_to(Vector2((ex as Vector3).x, (ex as Vector3).z)) < 24.0:
				return true
		elif ex is Vector2:
			if Vector2(x, z).distance_to(ex as Vector2) < 24.0:
				return true
	return false
