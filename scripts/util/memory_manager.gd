class_name MemoryManager
extends RefCounted

## Central Anti-OOM memory lifecycle coordinator for map switches,
## mission retries, and menu transitions.
## Uses ResourceLoader.has_cached() so we never force-load unused map scripts.

const MapRegistryScript := preload("res://scripts/util/map_registry.gd")

static var _active_map_id: String = ""
static var _switch_count: int = 0

const ALL_MAP_IDS: Array[String] = [
	"valley",
	"airport",
	"ruins",
	"oilrig",
	"lis_forest_freestyle",
]


static func _call_if_cached(res_path: String, method_name: String) -> void:
	if not ResourceLoader.has_cached(res_path):
		return
	var script_res := ResourceLoader.load(res_path)
	if script_res != null and script_res.has_method(method_name):
		script_res.call(method_name)


static func _purge_vram_restart_caches() -> void:
	_call_if_cached("res://scripts/util/material_upgrader.gd", "clear_caches")
	_call_if_cached("res://scripts/util/glb_material_utils.gd", "clear_caches")
	_call_if_cached("res://scripts/util/cc0_prop_library.gd", "clear_static_caches")
	_call_if_cached("res://scripts/util/prop_assets.gd", "clear_static_caches")
	_call_if_cached("res://scripts/util/pbr_map_graphics.gd", "clear_cache")
	_call_if_cached("res://scripts/util/mesh_lod_builder.gd", "clear_caches")


static func on_level_exit(_map_id: String = "", purge_vram_caches: bool = true) -> void:
	# Flush per-level VFX pools, static counters, and transient builder refs.
	for entry in [
		["res://combat/explosion.gd", "clear_level_pools"],
		["res://combat/payload.gd", "clear_level_pools"],
		["res://combat/tracer.gd", "clear_level_pools"],
		["res://combat/hit_fx.gd", "clear_level_pools"],
		["res://combat/destruction_fx.gd", "reset_level_counters"],
		["res://combat/destructible_building.gd", "reset_level_counters"],
		["res://combat/destructible_landmark.gd", "reset_level_counters"],
		["res://combat/weapon_fx.gd", "clear_level_pools"],
		["res://combat/sfx.gd", "reset_level_counters"],
		["res://combat/armor_hitbox.gd", "clear_static_caches"],
		["res://combat/battlefield_director.gd", "clear_static_caches"],
		["res://combat/relay_drone.gd", "clear_static_caches"],
		["res://scripts/level/thermal_vision_system.gd", "clear_static_caches"],
		["res://scripts/util/object_kit.gd", "clear_level_state"],
		["res://scripts/util/world_detail.gd", "clear_level_state"],
		["res://scripts/util/military_structures.gd", "clear_level_state"],
		["res://scripts/util/frontline_terrain.gd", "clear_level_state"],
	]:
		_call_if_cached(str(entry[0]), str(entry[1]))
	if purge_vram_caches:
		_purge_vram_restart_caches()


static func _purge_map_caches(map_id: String) -> void:
	match map_id:
		"valley":
			# Legacy BigLevel owns the shared sky/environment cache.
			_call_if_cached("res://sceneries/BigLevel.gd", "clear_shared_sky_cache")
		"airport":
			_call_if_cached("res://sceneries/AirportLevel.gd", "clear_static_caches")
		"ruins":
			_call_if_cached("res://sceneries/RuinsLevel.gd", "clear_static_caches")
		"oilrig":
			_call_if_cached("res://sceneries/OilRigLevel.gd", "clear_static_caches")
			_call_if_cached("res://maps/oil_rig/scripts/oilrig_aaa_visuals.gd", "clear_static_caches")
		"lis_forest_freestyle":
			_call_if_cached("res://sceneries/LisLevel.gd", "clear_static_caches")
			_call_if_cached("res://maps/lis_forest_freestyle/scripts/lis_aaa_visuals.gd", "clear_static_caches")
			_call_if_cached("res://maps/lis_forest_freestyle/scripts/setup_collisions.gd", "clear_static_caches")
			_call_if_cached("res://maps/lis_forest_freestyle/scripts/scatter_multimesh.gd", "clear_static_caches")
			_call_if_cached("res://maps/lis_forest_freestyle/scripts/lis_water_mask.gd", "clear_static_caches")
			_call_if_cached("res://maps/lis_forest_freestyle/scripts/lis_freestyle_rings.gd", "clear_static_caches")


static func _purge_shared_caches(include_diorama: bool = true) -> void:
	_call_if_cached("res://scripts/util/material_upgrader.gd", "clear_caches")
	_call_if_cached("res://scripts/util/glb_material_utils.gd", "clear_caches")
	_call_if_cached("res://scripts/util/cc0_prop_library.gd", "clear_static_caches")
	_call_if_cached("res://scripts/util/prop_assets.gd", "clear_static_caches")
	_call_if_cached("res://scripts/util/freestyle_course_props.gd", "clear_cache")
	_call_if_cached("res://scripts/util/visual_enhancer.gd", "clear_caches")
	_call_if_cached("res://scripts/util/pbr_map_graphics.gd", "clear_cache")
	_call_if_cached("res://scripts/util/mesh_lod_builder.gd", "clear_caches")
	_call_if_cached("res://sceneries/BigLevel.gd", "clear_shared_sky_cache")
	if include_diorama:
		_call_if_cached("res://scripts/util/MenuDioramaStage.gd", "clear_caches")
		_call_if_cached("res://scripts/util/operator_launch_controller.gd", "clear_static_caches")
		_call_if_cached("res://combat/vehicle.gd", "clear_static_caches")
		_call_if_cached("res://combat/detailed_soldier_rig.gd", "clear_static_caches")
		if ResourceLoader.has_cached("res://workshop/scripts/drone_customization.gd"):
			var ws_cust := ResourceLoader.load("res://workshop/scripts/drone_customization.gd")
			if ws_cust != null and ws_cust.has_method("release_workshop_ui_caches"):
				ws_cust.call("release_workshop_ui_caches", true)


static func release_flight_visuals() -> void:
	_call_if_cached("res://scripts/util/quality_manager.gd", "clear_sky_cache")
	_call_if_cached("res://scripts/util/freestyle_course.gd", "clear_visual_cache")


static func prepare_for_map_switch(next_map_id: String, force_purge_all: bool = false) -> void:
	var canonical_next := next_map_id if (next_map_id.is_empty() or next_map_id == "menu") else MapRegistryScript.normalize_id(next_map_id)
	var same_map_reload := (not force_purge_all) and (not canonical_next.is_empty()) and (canonical_next == _active_map_id)
	on_level_exit(_active_map_id, not same_map_reload)
	var entering_flight := not canonical_next.is_empty() and canonical_next != "menu"
	if entering_flight:
		_call_if_cached("res://scripts/util/MenuDioramaStage.gd", "clear_caches")
		var ml := Engine.get_main_loop()
		if ml is SceneTree:
			var dc := (ml as SceneTree).root.get_node_or_null("DroneCatalog")
			if dc != null and dc.has_method("trim_model_cache"):
				dc.call("trim_model_cache", 2)
	if force_purge_all:
		if canonical_next == "menu" and (OS.has_feature("mobile") or OS.get_environment("MOBILE_UI") == "1" or OS.get_environment("QA_SIMULATE_IOS") == "1"):
			release_flight_visuals()
		for m in ALL_MAP_IDS:
			_purge_map_caches(m)
		_purge_shared_caches(true)
	elif not _active_map_id.is_empty() and not same_map_reload:
		# Full cross-map Anti-OOM purge. On same-map retries we retain immutable
		# geometry/texture caches so restarts complete cleanly without rebuilding.
		_purge_map_caches(_active_map_id)
		_purge_shared_caches(false)
	_active_map_id = canonical_next
	_switch_count += 1


static func set_active_map_id(map_id: String) -> void:
	_active_map_id = map_id if (map_id.is_empty() or map_id == "menu") else MapRegistryScript.normalize_id(map_id)


static func get_active_map_id() -> String:
	return _active_map_id


static func get_switch_count() -> int:
	return _switch_count


static func get_memory_snapshot() -> Dictionary:
	return {
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"active_map": _active_map_id,
		"switch_count": _switch_count,
	}
