extends Node

## Headless combat mission loading test (0% -> 100%) via AsyncSceneLoader.
## Measures per-map load durations and verifies level readiness, loading overlay
## dismissal, ReflectionProbe visibility, and OperatorLaunchController startup.

const AsyncSceneLoaderScript = preload("res://scripts/util/async_scene_loader.gd")
const LoadingScreenScript = preload("res://scripts/util/loading_screen.gd")
const ShaderPrewarmerScript = preload("res://scripts/util/shader_prewarmer.gd")

const MAPS := [
	{"id": "promzona_plavni", "scene": "res://sceneries/PromzonaPlavniLevel.tscn", "mode": "combat"},
	{"id": "promzona_plavni", "scene": "res://sceneries/PromzonaPlavniLevel.tscn", "mode": "tutorial"},
	{"id": "promzona_plavni", "scene": "res://sceneries/PromzonaPlavniLevel.tscn", "mode": "combat_training"},
	{"id": "airport", "scene": "res://sceneries/AirportLevel.tscn", "mode": "combat"},
	{"id": "airport", "scene": "res://sceneries/AirportLevel.tscn", "mode": "training"},
	{"id": "ruins", "scene": "res://sceneries/RuinsLevel.tscn", "mode": "combat"},
	{"id": "lis_forest_freestyle", "scene": "res://sceneries/LisLevel.tscn", "mode": "combat"},
	{"id": "lis_forest_freestyle", "scene": "res://sceneries/LisLevel.tscn", "mode": "training"},
	{"id": "oilrig", "scene": "res://sceneries/OilRigLevel.tscn", "mode": "training"},
]

var _failures := 0


func _ready() -> void:
	var root := get_tree().root
	call_deferred("_detach_and_run", root)


func _detach_and_run(root: Window) -> void:
	var tree := get_tree()
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != root:
		reparent(root, false)
	await _run_all()
	print("[TEST_MISSION_LOAD] failures=%d RESULT=%s" % [_failures, "PASS" if _failures == 0 else "FAIL"])
	tree.quit(0 if _failures == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[TEST_MISSION_LOAD] PASS ", msg)
	else:
		_failures += 1
		push_error("[TEST_MISSION_LOAD] FAIL " + msg)


func _run_all() -> void:
	var had_mob := OS.has_environment("MOBILE_UI")
	var saved_mob := OS.get_environment("MOBILE_UI")
	var had_no_rec := OS.has_environment("DRONE_NO_RECORD")
	var saved_no_rec := OS.get_environment("DRONE_NO_RECORD")
	var had_sim_ios := OS.has_environment("QA_SIMULATE_IOS")
	var saved_sim_ios := OS.get_environment("QA_SIMULATE_IOS")
	var label := OS.get_environment("LOAD_TEST_TAG")
	if label.is_empty():
		label = "RUN"

	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_SIMULATE_IOS", "1")

	var only_map := OS.get_environment("LOAD_TEST_MAP").strip_edges().to_lower()
	var results: Array[Dictionary] = []

	for spec in MAPS:
		var map_id := str(spec["id"])
		var scene_path := str(spec["scene"])
		var mode_str := str(spec.get("mode", "combat"))
		var target_mode: int = Global.PlayMode.COMBAT
		var want_ct := false
		if mode_str == "training":
			target_mode = Global.PlayMode.TRAINING
		elif mode_str == "tutorial":
			target_mode = Global.PlayMode.TUTORIAL
		elif mode_str == "combat_training":
			target_mode = Global.PlayMode.TRAINING
			want_ct = true
		if not only_map.is_empty() and map_id != only_map:
			continue

		Global.play_mode = target_mode
		Global.combat_mission = 1
		Global.special_mission = 0
		Global.combat_training = want_ct
		Global.chain_briefing_pending = false
		Global.drone_preset = 1 if want_ct else 0
		Global.menu_settings["selected_map"] = map_id
		Global.menu_settings["selected_mode"] = target_mode
		Global.menu_settings["selected_mission"] = 1
		Global.menu_settings["selected_special"] = 0

		print("[TEST_MISSION_LOAD] === %s %s (%s) START ===" % [label, map_id, mode_str])
		var t0 := Time.get_ticks_msec()
		await AsyncSceneLoaderScript.load_level_async(
				get_tree(), scene_path, map_id, target_mode, 1, "RECRUIT", false)
		var wall_ms := Time.get_ticks_msec() - t0

		# Allow fade-out queue_free frames to drain.
		for _i in range(6):
			await get_tree().process_frame

		var cur := get_tree().current_scene
		var ready_ok: bool = cur != null and is_instance_valid(cur) \
				and ("is_level_ready" in cur) and bool(cur.get("is_level_ready") == true)
		var loader_idle: bool = not AsyncSceneLoaderScript.is_loading()
		var overlay := get_tree().root.get_node_or_null("GlobalLoadingOverlay")
		var overlay_closed: bool = (overlay == null or not is_instance_valid(overlay) or overlay.is_queued_for_deletion())
		var op_node := cur.get_node_or_null("OperatorLaunchController") if cur != null else null
		var op_active: bool = op_node != null and is_instance_valid(op_node) \
				and op_node.has_method("is_active") and bool(op_node.call("is_active"))
		var no_prewarm_cam: bool = cur != null and is_instance_valid(cur) and cur.get_node_or_null("PrewarmCamera") == null
		var drone_node := cur.get_node_or_null("Drone") as Node3D if cur != null else null
		var fpv_cam := cur.get_node_or_null("Drone/FPVCamera") as Camera3D if cur != null else null
		var op_cam: Camera3D = (op_node.call("get_operator_camera") as Camera3D) if (op_active and op_node.has_method("get_operator_camera")) else null
		var probes_total := 0
		var probes_visible := 0
		var probes_pending := 0
		if cur != null and is_instance_valid(cur):
			for p in cur.find_children("*", "ReflectionProbe", true, false):
				var rp := p as ReflectionProbe
				if rp == null:
					continue
				probes_total += 1
				var target_vis := bool(rp.get_meta("stagger_probe_target_visible", rp.visible))
				if rp.visible:
					probes_visible += 1
				if target_vis and not rp.visible:
					probes_pending += 1

		var metrics: Dictionary = AsyncSceneLoaderScript.get_last_load_metrics()
		var timed_out := bool(metrics.get("timed_out", true))
		var pct := float(cur.get("_load_progress_pct")) if (cur != null and "_load_progress_pct" in cur) else -1.0

		print("[TEST_MISSION_LOAD] SUMMARY tag=%s map=%s wall_ms=%d loader_ms=%d ready=%s timed_out=%s pct=%.1f loader_idle=%s overlay_closed=%s op_active=%s no_pw_cam=%s probes=%d/%d (pending=%d)" % [
			label, map_id, wall_ms, int(metrics.get("duration_ms", -1)), str(ready_ok), str(timed_out), pct,
			str(loader_idle), str(overlay_closed), str(op_active), str(no_prewarm_cam), probes_visible, probes_total, probes_pending
		])

		_check(ready_ok, "%s [%s] is_level_ready==true" % [map_id, mode_str])
		_check(not timed_out, "%s [%s] load did not time out" % [map_id, mode_str])
		_check(loader_idle, "%s [%s] AsyncSceneLoader.is_loading()==false" % [map_id, mode_str])
		_check(overlay_closed, "%s [%s] GlobalLoadingOverlay closed" % [map_id, mode_str])
		_check(no_prewarm_cam, "%s [%s] no stray PrewarmCamera" % [map_id, mode_str])
		_check(probes_pending == 0, "%s [%s] all target ReflectionProbes visible (pending=%d)" % [map_id, mode_str, probes_pending])
		_check(bool(metrics.get("unload_first", false)), "%s [%s] SceneLoader used unload_first staging" % [map_id, mode_str])
		if target_mode == Global.PlayMode.COMBAT:
			_check(op_active, "%s [%s] OperatorLaunchController active in combat" % [map_id, mode_str])
			_check(op_cam != null and is_instance_valid(op_cam) and op_cam.current,
					"%s [%s] OperatorCamera is current in combat" % [map_id, mode_str])
		else:
			_check(drone_node != null and drone_node.visible, "%s [%s] Drone visible in %s" % [map_id, mode_str, mode_str])
			_check(fpv_cam != null and fpv_cam.current, "%s [%s] FPVCamera is current in %s" % [map_id, mode_str, mode_str])

		results.append({
			"map": map_id,
			"mode": mode_str,
			"wall_ms": wall_ms,
			"loader_ms": int(metrics.get("duration_ms", -1)),
			"timed_out": timed_out,
			"probes_total": probes_total,
			"probes_visible": probes_visible,
		})

		if cur != null and is_instance_valid(cur) and cur != self:
			get_tree().current_scene = null
			cur.queue_free()
			for _i in range(4):
				await get_tree().process_frame

	# Verify DroneCatalog disables threaded prefetching under iOS simulation.
	if DroneCatalog != null:
		DroneCatalog.clear_model_cache()
		DroneCatalog.prefetch_all_models()
		DroneCatalog.poll_model_prefetch()
		_check(str(DroneCatalog.get("_model_prefetch_active")).is_empty(),
				"DroneCatalog has no active threaded prefetch on iOS")
		_check((DroneCatalog.get("_model_prefetch_queue") as Array).is_empty(),
				"DroneCatalog prefetch queue stays empty on iOS")
		_check((DroneCatalog.get("_model_scene_cache") as Dictionary).size() <= 2,
				"DroneCatalog model cache stays <= 2 on iOS")

	# Verify Menu -> Map -> Retry -> Menu -> Different Map round-trip via SceneLoader.
	if only_map.is_empty():
		print("[TEST_MISSION_LOAD] === ROUND-TRIP Menu -> Ruins -> Retry -> Menu -> OilRig ===")
		await AsyncSceneLoaderScript.load_menu_async(get_tree(), "res://GUI/mobile/MobileMenu.tscn")
		for _i in range(3):
			await get_tree().process_frame
		Global.play_mode = Global.PlayMode.COMBAT
		Global.combat_training = false
		await AsyncSceneLoaderScript.load_level_async(get_tree(), "res://sceneries/RuinsLevel.tscn", "ruins", Global.PlayMode.COMBAT, 1, "RECRUIT", false)
		var rt_ruins := get_tree().current_scene
		_check(rt_ruins != null and bool(rt_ruins.get("is_level_ready") == true), "Round-trip Ruins ready")
		await AsyncSceneLoaderScript.load_level_async(get_tree(), "res://sceneries/RuinsLevel.tscn", "ruins", Global.PlayMode.COMBAT, 1, "RECRUIT", true)
		var rt_retry := get_tree().current_scene
		_check(rt_retry != null and bool(rt_retry.get("is_level_ready") == true), "Round-trip Ruins retry ready")
		await AsyncSceneLoaderScript.load_menu_async(get_tree(), "res://GUI/mobile/MobileMenu.tscn")
		for _i in range(3):
			await get_tree().process_frame
		Global.play_mode = Global.PlayMode.TRAINING
		await AsyncSceneLoaderScript.load_level_async(get_tree(), "res://sceneries/OilRigLevel.tscn", "oilrig", Global.PlayMode.TRAINING, 1, "RECRUIT", false)
		var rt_oil := get_tree().current_scene
		_check(rt_oil != null and bool(rt_oil.get("is_level_ready") == true), "Round-trip OilRig ready")
		await AsyncSceneLoaderScript.load_menu_async(get_tree(), "res://GUI/mobile/MobileMenu.tscn")
		var rt_menu := get_tree().current_scene
		_check(rt_menu != null and not AsyncSceneLoaderScript.is_loading(), "Round-trip return to MobileMenu clean")
		if rt_menu != null and is_instance_valid(rt_menu) and rt_menu != self:
			get_tree().current_scene = null
			rt_menu.queue_free()
			for _i in range(4):
				await get_tree().process_frame

	# Verify map-scoped ShaderPrewarmer behavior under iOS simulation & zero pool creation.
	var ruins_specs := ShaderPrewarmerScript._shader_specs_for_map("ruins")
	_check(ruins_specs.size() == 5, "ShaderPrewarmer loads only shared+ruins shaders (got %d)" % ruins_specs.size())
	var had_vfx_pool := get_tree().root.get_node_or_null("_VfxPoolRoot") != null
	var pw_res: Dictionary = await ShaderPrewarmerScript.prewarm_budgeted(null, null, "ruins", 40.0)
	_check(int(pw_res.get("batches", -1)) == 0, "ShaderPrewarmer.prewarm_budgeted runs 0 GPU batches on iOS")
	var has_vfx_pool_after := get_tree().root.get_node_or_null("_VfxPoolRoot") != null
	_check(had_vfx_pool or not has_vfx_pool_after, "ShaderPrewarmer.prewarm_budgeted did not spawn _VfxPoolRoot on iOS")

	# Verify LoadingScreen.force_close immediately removes GlobalLoadingOverlay.
	var fake_ov := LoadingScreenScript.build(Global.PlayMode.COMBAT, 1, "ruins", "RECRUIT", true)
	var fake_layer := fake_ov.get("layer") as CanvasLayer
	if fake_layer != null:
		get_tree().root.add_child(fake_layer)
	LoadingScreenScript.force_close(get_tree())
	_check(get_tree().root.get_node_or_null("GlobalLoadingOverlay") == null,
			"LoadingScreen.force_close immediately removes GlobalLoadingOverlay")

	print("[TEST_MISSION_LOAD] ALL_RESULTS_%s=%s" % [label, JSON.stringify(results)])

	if had_sim_ios:
		OS.set_environment("QA_SIMULATE_IOS", saved_sim_ios)
	else:
		OS.unset_environment("QA_SIMULATE_IOS")
	if had_mob:
		OS.set_environment("MOBILE_UI", saved_mob)
	else:
		OS.unset_environment("MOBILE_UI")
	if had_no_rec:
		OS.set_environment("DRONE_NO_RECORD", saved_no_rec)
	else:
		OS.unset_environment("DRONE_NO_RECORD")
