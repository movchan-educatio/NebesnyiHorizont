extends Node

## Headless combat mission loading test (0% -> 100%) via AsyncSceneLoader.
## Measures per-map load durations and verifies level readiness, loading overlay
## dismissal, ReflectionProbe visibility, and OperatorLaunchController startup.

const AsyncSceneLoaderScript = preload("res://scripts/util/async_scene_loader.gd")

const MAPS := [
	{"id": "promzona_plavni", "scene": "res://sceneries/PromzonaPlavniLevel.tscn"},
	{"id": "airport", "scene": "res://sceneries/AirportLevel.tscn"},
	{"id": "ruins", "scene": "res://sceneries/RuinsLevel.tscn"},
	{"id": "lis_forest_freestyle", "scene": "res://sceneries/LisLevel.tscn"},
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
	var label := OS.get_environment("LOAD_TEST_TAG")
	if label.is_empty():
		label = "RUN"

	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("DRONE_NO_RECORD", "1")

	var only_map := OS.get_environment("LOAD_TEST_MAP").strip_edges().to_lower()
	var results: Array[Dictionary] = []

	for spec in MAPS:
		var map_id := str(spec["id"])
		var scene_path := str(spec["scene"])
		if not only_map.is_empty() and map_id != only_map:
			continue

		Global.play_mode = Global.PlayMode.COMBAT
		Global.combat_mission = 1
		Global.special_mission = 0
		Global.combat_training = false
		Global.drone_preset = 0
		Global.menu_settings["selected_map"] = map_id
		Global.menu_settings["selected_mode"] = Global.PlayMode.COMBAT
		Global.menu_settings["selected_mission"] = 1
		Global.menu_settings["selected_special"] = 0

		print("[TEST_MISSION_LOAD] === %s %s START ===" % [label, map_id])
		var t0 := Time.get_ticks_msec()
		await AsyncSceneLoaderScript.load_level_async(
				get_tree(), scene_path, map_id, Global.PlayMode.COMBAT, 1, "RECRUIT", false)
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
		var pct := float(cur.get("_load_progress_pct")) if (cur != null and "_load_progress_pct" in cur) else -1.0

		print("[TEST_MISSION_LOAD] SUMMARY tag=%s map=%s wall_ms=%d loader_ms=%d ready=%s pct=%.1f loader_idle=%s overlay_closed=%s op_active=%s probes=%d/%d (pending=%d)" % [
			label, map_id, wall_ms, int(metrics.get("duration_ms", -1)), str(ready_ok), pct,
			str(loader_idle), str(overlay_closed), str(op_active), probes_visible, probes_total, probes_pending
		])

		_check(ready_ok, "%s is_level_ready==true" % map_id)
		_check(loader_idle, "%s AsyncSceneLoader.is_loading()==false" % map_id)
		_check(overlay_closed, "%s GlobalLoadingOverlay closed" % map_id)
		_check(probes_pending == 0, "%s all target ReflectionProbes visible (pending=%d)" % [map_id, probes_pending])
		if map_id == "promzona_plavni":
			_check(op_active, "%s OperatorLaunchController active in combat" % map_id)

		results.append({
			"map": map_id,
			"wall_ms": wall_ms,
			"loader_ms": int(metrics.get("duration_ms", -1)),
			"probes_total": probes_total,
			"probes_visible": probes_visible,
		})

		if cur != null and is_instance_valid(cur) and cur != self:
			get_tree().current_scene = null
			cur.queue_free()
			for _i in range(4):
				await get_tree().process_frame

	print("[TEST_MISSION_LOAD] ALL_RESULTS_%s=%s" % [label, JSON.stringify(results)])

	if had_mob:
		OS.set_environment("MOBILE_UI", saved_mob)
	else:
		OS.unset_environment("MOBILE_UI")
	if had_no_rec:
		OS.set_environment("DRONE_NO_RECORD", saved_no_rec)
	else:
		OS.unset_environment("DRONE_NO_RECORD")
