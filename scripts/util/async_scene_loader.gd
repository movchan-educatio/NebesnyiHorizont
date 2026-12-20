class_name AsyncSceneLoader
extends Node

## Smooth asynchronous level & menu streaming coordinator for iOS 60 FPS and Anti-OOM.
## - Pre-warms shared .gdshader files on main thread once to avoid Godot's
##   threaded cyclic preload errors.
## - Streams level .tscn and heavy per-map assets with use_sub_threads = false
##   in bounded batches, reporting live progress (10% -> 48%) before swap.
## - Integrates with MemoryManager so outgoing map caches are released cleanly
##   and temporary preload references are dropped immediately once built.

const LoadingScreenScript = preload("res://scripts/util/loading_screen.gd")
const MemoryManagerScript = preload("res://scripts/util/memory_manager.gd")

const CORE_SHADERS: Array[String] = [
	"res://Assets/water.gdshader",
	"res://Assets/grass_wind.gdshader",
	"res://Assets/tree_wind.gdshader",
	"res://Assets/bark_pbr.gdshader",
	"res://shaders/god_ray.gdshader",
	"res://shaders/light_shaft_additive.gdshader",
	"res://shaders/prop_detail.gdshader",
	"res://shaders/arch_weathering.gdshader",
	"res://shaders/cinematic_overlay.gdshader",
	"res://shaders/gopro_optics.gdshader",
	"res://shaders/downwash_ripple.gdshader",
	"res://shaders/shockwave_ring.gdshader",
	"res://shaders/prop_blur_disc.gdshader",
	"res://shaders/terrain_pbr.gdshader",
	"res://shaders/terrain_pbr_lite.gdshader",
	"res://shaders/terrain_flat.gdshader",
]

const MAP_SHADERS := {
	"ruins": [
		"res://shaders/ruins_wall_weathering.gdshader",
	],
	"airport": [
		"res://shaders/airport_surface_pbr.gdshader",
		"res://shaders/airport_heat_haze.gdshader",
	],
	"promzona_plavni": [
		"res://shaders/promzona_river_water.gdshader",
		"res://shaders/promzona_ground_mist.gdshader",
		"res://shaders/promzona_industrial_slab.gdshader",
	],
	"lis_forest_freestyle": [
		"res://maps/lis_forest_freestyle/shaders/lis_terrain.gdshader",
		"res://maps/lis_forest_freestyle/shaders/lis_river.gdshader",
		"res://shaders/lis_dirt_trail.gdshader",
	],
	"oilrig": [
		"res://maps/oil_rig/shaders/ocean_water.gdshader",
		"res://shaders/oilrig_steel_pbr.gdshader",
		"res://shaders/oilrig_beacon_dome.gdshader",
		"res://shaders/oilrig_beacon_glow.gdshader",
	],
}

const CORE_SCENES: Array[String] = [
	"res://sceneries/BigLevel.tscn",
	"res://drone/drones/Drone1.tscn",
	"res://combat/combat_hud.tscn",
	"res://fpv/fpv_overlay.tscn",
]

const READY_TIMEOUT_MS := 10000
const READY_HARD_CAP_MS := 45000
const STREAM_STALL_TIMEOUT_MS := 6000

static var _loaded_shader_paths: Dictionary = {}
static var _warm_shader_refs: Array = []
static var _core_scene_refs: Array = []
static var _core_scenes_pinned := false
static var _is_loading := false
static var _load_started_ms: int = 0
static var _last_load_metrics: Dictionary = {}


static func _pin_core_scenes() -> void:
	if _core_scenes_pinned:
		return
	_core_scenes_pinned = true
	for sp in CORE_SCENES:
		if ResourceLoader.exists(sp):
			var res := ResourceLoader.load(sp)
			if res != null:
				_core_scene_refs.append(res)


static func is_loading() -> bool:
	return _is_loading


static func get_last_load_metrics() -> Dictionary:
	return _last_load_metrics.duplicate(true)


static func _prewarm_shared_shaders(map_id: String = "") -> void:
	var to_load: Array[String] = []
	for sp in CORE_SHADERS:
		if not _loaded_shader_paths.has(sp):
			to_load.append(sp)
	var mkey := map_id.strip_edges().to_lower()
	var map_list: Array = MAP_SHADERS.get(mkey, [])
	for mp in map_list:
		var mps := str(mp)
		if not _loaded_shader_paths.has(mps):
			to_load.append(mps)
	for spath in to_load:
		_loaded_shader_paths[spath] = true
		if ResourceLoader.exists(spath):
			var sh := ResourceLoader.load(spath)
			if sh != null:
				_warm_shader_refs.append(sh)


static func get_preload_manifest(map_id: String) -> PackedStringArray:
	var candidates: Array[String] = []
	match map_id.strip_edges().to_lower():
		"airport":
			candidates = [
				"res://maps/airport_new/models/ApronAndRunway.glb",
				"res://maps/airport_new/models/NewTerminal.glb",
				"res://maps/airport_new/models/ControlTower.glb",
				"res://maps/airport_new/models/DepartureOverpass.glb",
				"res://maps/airport_new/models/OldTerminalRuins.glb",
				"res://maps/airport_new/models/PHGantryCrane.glb",
				"res://maps/airport_new/models/Hangar.glb",
			]
		"ruins":
			candidates = [
				"res://maps/ruins/FPV_Ruins_Map.glb",
				"res://Assets/handcrafted/forge/industrial_07_unfinished_workshop_3f.glb",
				"res://Assets/handcrafted/forge/industrial_17_workshop_truss_roof.glb",
				"res://Assets/frontline/factory_hall.glb",
			]
		"oilrig":
			candidates = [
				"res://maps/oil_rig/oil_rig_map.tscn",
				"res://maps/oil_rig/assets/platform_core.glb",
				"res://maps/oil_rig/assets/helipad.glb",
				"res://maps/oil_rig/assets/derrick.glb",
				"res://maps/oil_rig/assets/crane.glb",
				"res://maps/oil_rig/assets/tanker.glb",
			]
		"lis_forest_freestyle":
			candidates = [
				"res://maps/lis_forest_freestyle/lis_freestyle_map.tscn",
				"res://maps/lis_forest_freestyle/meshes/freestyle_protos.glb",
				"res://maps/lis_forest_freestyle/meshes/structures.glb",
				"res://maps/lis_forest_freestyle/meshes/terrain.glb",
			]
		"promzona_plavni":
			candidates = [
				"res://Assets/frontline/factory_hall.glb",
				"res://Assets/frontline/industrial_hall.glb",
				"res://Assets/frontline/hospital.glb",
				"res://Assets/frontline/admin_building.glb",
			]
	var out := PackedStringArray()
	for p in candidates:
		if ResourceLoader.exists(p):
			out.append(p)
	return out


static func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


static func _suspend_outgoing_scene_3d(scene: Node) -> void:
	if scene == null or not is_instance_valid(scene):
		return
	for ch in scene.find_children("*", "SubViewport", true, false):
		var svp := ch as SubViewport
		if svp == null or not is_instance_valid(svp):
			continue
		svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for sub_ch in svp.get_children():
			if sub_ch is Node3D:
				(sub_ch as Node3D).visible = false


static func _ensure_active_flight_or_operator_camera(scene: Node, force_recovery: bool) -> void:
	if scene == null or not is_instance_valid(scene):
		return
	var stray_pw := scene.get_node_or_null("PrewarmCamera")
	if stray_pw != null and is_instance_valid(stray_pw):
		stray_pw.queue_free()
	if force_recovery:
		for ch in scene.find_children("*", "ReflectionProbe", true, false):
			var rp := ch as ReflectionProbe
			if rp != null and is_instance_valid(rp) and rp.has_meta("stagger_probe_target_visible"):
				rp.set_meta("stagger_probe_baked", true)
				rp.visible = bool(rp.get_meta("stagger_probe_target_visible", true))
		if "is_level_ready" in scene:
			scene.set("is_level_ready", true)
	var op := scene.get_node_or_null("OperatorLaunchController")
	if op != null and is_instance_valid(op) and op.has_method("is_active") and bool(op.call("is_active")):
		if op.has_method("get_operator_camera"):
			var op_cam := op.call("get_operator_camera") as Camera3D
			if op_cam != null and is_instance_valid(op_cam):
				op_cam.current = true
				return
	var drone := scene.get_node_or_null("Drone") as Node3D
	if drone != null and is_instance_valid(drone):
		drone.visible = true
	var fpv_cam := scene.get_node_or_null("Drone/FPVCamera") as Camera3D
	if fpv_cam != null and is_instance_valid(fpv_cam):
		fpv_cam.current = true
	if force_recovery and "_hud" in scene:
		var hud_node = scene.get("_hud")
		if hud_node is CanvasLayer and is_instance_valid(hud_node):
			(hud_node as CanvasLayer).visible = true


static func load_level_async(tree: SceneTree, scene_path: String, map_id: String,
		mode: int, mission_id: int, difficulty: String = "",
		_is_retry: bool = false) -> void:
	if tree == null or tree.root == null:
		return
	if _is_loading:
		if Time.get_ticks_msec() - _load_started_ms > READY_HARD_CAP_MS:
			push_warning("[AsyncSceneLoader] stale _is_loading lock detected — resetting")
			_is_loading = false
		else:
			return
	_is_loading = true
	_load_started_ms = Time.get_ticks_msec()
	# Never block process_frame / physics_frame awaits on a stale paused tree.
	tree.paused = false
	var t_start_ms := Time.get_ticks_msec()
	var t_stage_ms := t_start_ms
	var progress_frames := 0

	var ml_root := tree.root
	var audio_node := ml_root.get_node_or_null("Audio")
	if audio_node != null and audio_node.has_method("prepare_for_map_load"):
		audio_node.call("prepare_for_map_load")
	var dc_node := ml_root.get_node_or_null("DroneCatalog")
	if dc_node != null and dc_node.has_method("flush_prefetch"):
		dc_node.call("flush_prefetch")

	var overlay := ml_root.get_node_or_null("GlobalLoadingOverlay") as CanvasLayer
	if overlay == null or not is_instance_valid(overlay):
		var built := LoadingScreenScript.build(mode, mission_id, map_id, difficulty, true)
		overlay = built.get("layer") as CanvasLayer
		if overlay != null:
			ml_root.add_child(overlay)
	if overlay != null and is_instance_valid(overlay):
		overlay.set_meta("managed_by_async_loader", true)

	LoadingScreenScript.set_progress(tree, 5.0,
			_tx("ОЧИЩЕННЯ ПАМ'ЯТІ ПЕРЕД СТАРТОМ…", "PURGING PREVIOUS MAP CACHES…"))
	progress_frames += 1
	await tree.process_frame
	_suspend_outgoing_scene_3d(tree.current_scene)

	MemoryManagerScript.prepare_for_map_switch(map_id, false)
	var purge_ms := Time.get_ticks_msec() - t_stage_ms
	t_stage_ms = Time.get_ticks_msec()
	LoadingScreenScript.set_progress(tree, 9.0,
			_tx("КОМПІЛЯЦІЯ БАЗОВИХ ШЕЙДЕРІВ…", "PREWARMING SHARED SHADERS…"))
	progress_frames += 1
	await tree.process_frame

	_prewarm_shared_shaders(map_id)
	var shaders_ms := Time.get_ticks_msec() - t_stage_ms
	t_stage_ms = Time.get_ticks_msec()

	var queue: Array[String] = []
	for p in get_preload_manifest(map_id):
		if not queue.has(p) and p != scene_path:
			queue.append(p)

	var total_items := maxi(1, queue.size() + 1)
	var held_refs: Array = []
	var target_scene_packed: PackedScene = null
	# Keep in-flight count low on cold boot so iOS threaded loader never races
	# scene_path against heavy GLB imports (which caused 1st-try combat load failures).
	const MAX_IN_FLIGHT := 2

	var next_idx := 0
	var completed := 0
	var in_flight: Array[String] = []
	var guard_frames := 0
	var last_manifest_progress_ms := Time.get_ticks_msec()
	while (next_idx < queue.size() or not in_flight.is_empty()) and guard_frames < 1800:
		if not in_flight.is_empty() and Time.get_ticks_msec() - last_manifest_progress_ms >= STREAM_STALL_TIMEOUT_MS:
			push_warning("[AsyncSceneLoader] manifest stream stalled map=%s — falling back to sync load" % map_id)
			for sp_rem in in_flight:
				var sync_fb := ResourceLoader.load(sp_rem)
				if sync_fb != null:
					held_refs.append(sync_fb)
					if sp_rem == scene_path and sync_fb is PackedScene:
						target_scene_packed = sync_fb as PackedScene
				completed += 1
			in_flight.clear()
			last_manifest_progress_ms = Time.get_ticks_msec()
			continue
		# Top up sliding window so background loader stays saturated without waiting on slow items
		while next_idx < queue.size() and in_flight.size() < MAX_IN_FLIGHT:
			var req_path := queue[next_idx]
			next_idx += 1
			if ResourceLoader.has_cached(req_path):
				var cached := ResourceLoader.load(req_path)
				if cached != null:
					held_refs.append(cached)
					if req_path == scene_path and cached is PackedScene:
						target_scene_packed = cached as PackedScene
				completed += 1
				last_manifest_progress_ms = Time.get_ticks_msec()
				continue
			var err := ResourceLoader.load_threaded_request(req_path, "", false)
			if err == OK:
				in_flight.append(req_path)
			else:
				var fallback := ResourceLoader.load(req_path)
				if fallback != null:
					held_refs.append(fallback)
					if req_path == scene_path and fallback is PackedScene:
						target_scene_packed = fallback as PackedScene
				completed += 1
				last_manifest_progress_ms = Time.get_ticks_msec()

		var still_loading: Array[String] = []
		var partial := 0.0
		for p in in_flight:
			var prog_arr: Array = []
			var st := ResourceLoader.load_threaded_get_status(p, prog_arr)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				still_loading.append(p)
				partial += float(prog_arr[0]) if not prog_arr.is_empty() else 0.25
			elif st == ResourceLoader.THREAD_LOAD_LOADED:
				var res := ResourceLoader.load_threaded_get(p)
				if res != null:
					held_refs.append(res)
					if p == scene_path and res is PackedScene:
						target_scene_packed = res as PackedScene
				completed += 1
				last_manifest_progress_ms = Time.get_ticks_msec()
			else:
				var sync_res := ResourceLoader.load(p)
				if sync_res != null:
					held_refs.append(sync_res)
					if p == scene_path and sync_res is PackedScene:
						target_scene_packed = sync_res as PackedScene
				completed += 1
				last_manifest_progress_ms = Time.get_ticks_msec()

		in_flight = still_loading
		var pct := 12.0 + clampf((float(completed) + partial) / float(total_items), 0.0, 1.0) * 36.0
		LoadingScreenScript.set_progress(tree, pct,
				_tx("АСИНХРОННИЙ СТРІМІНГ РЕСУРСІВ КАРТИ…", "STREAMING MAP ASSETS ASYNCHRONOUSLY…"))
		progress_frames += 1
		if not in_flight.is_empty() or next_idx < queue.size():
			await tree.process_frame
		guard_frames += 1

	var manifest_ms := Time.get_ticks_msec() - t_stage_ms
	t_stage_ms = Time.get_ticks_msec()
	LoadingScreenScript.set_progress(tree, 48.0,
			_tx("ЗАВАНТАЖЕННЯ СЦЕНИ МІСІЇ…", "LOADING MISSION SCENE…"))
	progress_frames += 1
	await tree.process_frame

	# Load the target level scene cleanly AFTER map GLBs finish streaming so
	# ResourceLoader never hits cold-cache threaded contention on the 1st sortie.
	if ResourceLoader.has_cached(scene_path):
		var cached_scn := ResourceLoader.load(scene_path)
		if cached_scn is PackedScene:
			target_scene_packed = cached_scn as PackedScene
	else:
		var scn_err := ResourceLoader.load_threaded_request(scene_path, "PackedScene", false)
		if scn_err == OK:
			var scn_guard := 0
			var scn_deadline_ms := Time.get_ticks_msec() + STREAM_STALL_TIMEOUT_MS
			while scn_guard < 900 and Time.get_ticks_msec() < scn_deadline_ms:
				var st_scn := ResourceLoader.load_threaded_get_status(scene_path)
				if st_scn == ResourceLoader.THREAD_LOAD_LOADED:
					var res_scn := ResourceLoader.load_threaded_get(scene_path)
					if res_scn is PackedScene:
						target_scene_packed = res_scn as PackedScene
					break
				elif st_scn != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					break
				await tree.process_frame
				scn_guard += 1
		if target_scene_packed == null:
			var sync_scn := ResourceLoader.load(scene_path)
			if sync_scn is PackedScene:
				target_scene_packed = sync_scn as PackedScene

	var scene_pack_ms := Time.get_ticks_msec() - t_stage_ms
	_pin_core_scenes()
	t_stage_ms = Time.get_ticks_msec()
	LoadingScreenScript.set_progress(tree, 50.0,
			_tx("ІНІЦІАЛІЗАЦІЯ СЦЕНИ ТА ГЕОМЕТРІЇ…", "INSTANTIATING LEVEL SCENE…"))
	progress_frames += 1
	await tree.process_frame

	var prev_scene := tree.current_scene
	var swap_err := ERR_CANT_OPEN
	if target_scene_packed != null:
		swap_err = tree.change_scene_to_packed(target_scene_packed)
	if swap_err != OK:
		swap_err = tree.change_scene_to_file(scene_path)

	# Wait for the new scene to become active (generous budget for 1st cold load).
	var swap_wait := 0
	while swap_wait < 300 and (tree.current_scene == null or tree.current_scene == prev_scene):
		await tree.process_frame
		swap_wait += 1

	# Guaranteed fallback if packed swap stalled on cold boot.
	if tree.current_scene == null or tree.current_scene == prev_scene:
		tree.change_scene_to_file(scene_path)
		var retry_wait := 0
		while retry_wait < 180 and (tree.current_scene == null or tree.current_scene == prev_scene):
			await tree.process_frame
			retry_wait += 1
	if tree.current_scene == prev_scene and prev_scene != null and is_instance_valid(prev_scene):
		if "_handing_off_loading" in prev_scene:
			prev_scene.set("_handing_off_loading", false)

	var scene_swap_ms := Time.get_ticks_msec() - t_stage_ms
	t_stage_ms = Time.get_ticks_msec()
	var new_scene := tree.current_scene
	var timed_out := false
	if new_scene != null and is_instance_valid(new_scene):
		var ready_deadline_ms := Time.get_ticks_msec() + READY_TIMEOUT_MS
		var hard_deadline_ms := Time.get_ticks_msec() + READY_HARD_CAP_MS
		var last_seen_pct := float(new_scene.get("_load_progress_pct")) if "_load_progress_pct" in new_scene else -1.0
		var ready_wait := 0
		while is_instance_valid(new_scene) \
				and ("is_level_ready" in new_scene) and not (new_scene.get("is_level_ready") == true):
			var now_ms := Time.get_ticks_msec()
			var cur_pct := float(new_scene.get("_load_progress_pct")) if "_load_progress_pct" in new_scene else -1.0
			if cur_pct > last_seen_pct + 0.05:
				last_seen_pct = cur_pct
				ready_deadline_ms = mini(now_ms + READY_TIMEOUT_MS, hard_deadline_ms)
			if now_ms >= ready_deadline_ms or now_ms >= hard_deadline_ms:
				timed_out = true
				push_warning("[AsyncSceneLoader] level_ready timeout map=%s after stall=%dms (total=%dms) at %.1f%% — forcing finalization" % [
					map_id, READY_TIMEOUT_MS, now_ms - t_stage_ms, cur_pct])
				break
			await tree.process_frame
			ready_wait += 1
			if ready_wait % 4 == 0:
				progress_frames += 1
	var level_ready_ms := Time.get_ticks_msec() - t_stage_ms

	# Anti-OOM: drop strong preload refs once scene objects hold what they need.
	held_refs.clear()
	target_scene_packed = null

	_ensure_active_flight_or_operator_camera(new_scene, timed_out)
	if not timed_out:
		LoadingScreenScript.set_progress(tree, 100.0,
				_tx("СИСТЕМИ ГОТОВІ · ЗАПУСК ПОЛЬОТУ", "SYSTEMS READY · LAUNCHING SORTIE"))
		progress_frames += 1
		await tree.process_frame

	if audio_node != null and is_instance_valid(audio_node) and audio_node.has_method("finish_map_load"):
		audio_node.call("finish_map_load", 0.0 if timed_out else 0.35)
	if timed_out:
		LoadingScreenScript.force_close(tree)
	else:
		LoadingScreenScript.fade_out_and_free(tree, 0.12)

	var total_ms := Time.get_ticks_msec() - t_start_ms
	print("[LOAD_TIMING] AsyncSceneLoader map=%s total=%dms purge=%dms shaders=%dms manifest=%dms pack=%dms swap=%dms ready=%dms timeout=%s" % [
		map_id, total_ms, purge_ms, shaders_ms, manifest_ms, scene_pack_ms, scene_swap_ms, level_ready_ms, str(timed_out)])
	_last_load_metrics = {
		"map_id": map_id,
		"duration_ms": total_ms,
		"purge_ms": purge_ms,
		"shaders_ms": shaders_ms,
		"manifest_ms": manifest_ms,
		"scene_pack_ms": scene_pack_ms,
		"scene_swap_ms": scene_swap_ms,
		"level_ready_ms": level_ready_ms,
		"timed_out": timed_out,
		"progress_frames": progress_frames,
		"level_ready": new_scene != null and is_instance_valid(new_scene) \
				and ((new_scene.get("is_level_ready") == true) if "is_level_ready" in new_scene else true),
	}
	_is_loading = false


static func load_menu_async(tree: SceneTree, menu_scene_path: String) -> void:
	if tree == null or tree.root == null:
		return
	if _is_loading:
		if Time.get_ticks_msec() - _load_started_ms > READY_HARD_CAP_MS:
			push_warning("[AsyncSceneLoader] stale _is_loading lock detected in load_menu_async — resetting")
			_is_loading = false
		else:
			return
	_is_loading = true
	_load_started_ms = Time.get_ticks_msec()
	tree.paused = false
	var audio_node := tree.root.get_node_or_null("Audio")
	if audio_node != null and audio_node.has_method("stop_radio"):
		audio_node.call("stop_radio")
	MemoryManagerScript.prepare_for_map_switch("menu", true)
	await tree.process_frame
	ResourceLoader.load_threaded_request(menu_scene_path, "", false)
	var packed: PackedScene = null
	var guard := 0
	while guard < 600:
		var st := ResourceLoader.load_threaded_get_status(menu_scene_path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var res := ResourceLoader.load_threaded_get(menu_scene_path)
			if res is PackedScene:
				packed = res as PackedScene
			break
		elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break
		await tree.process_frame
		guard += 1
	if packed != null:
		tree.change_scene_to_packed(packed)
	else:
		tree.change_scene_to_file(menu_scene_path)
	await tree.process_frame
	_is_loading = false
