extends Node

const HudLayoutManagerScript = preload("res://scripts/util/hud_layout_manager.gd")
const AsyncSceneLoaderScript = preload("res://scripts/util/async_scene_loader.gd")
const MemoryManagerScript = preload("res://scripts/util/memory_manager.gd")

const LEVEL_SCENES := {
	"airport": "res://sceneries/AirportLevel.tscn",
	"promzona_plavni": "res://sceneries/PromzonaPlavniLevel.tscn",
	"lis_forest_freestyle": "res://sceneries/LisLevel.tscn",
	"ruins": "res://sceneries/RuinsLevel.tscn",
	"oilrig": "res://sceneries/OilRigLevel.tscn",
}

var _failures := 0


func _ready() -> void:
	# Detach this test runner onto root so change_scene_to_packed() does not free it!
	var root := get_tree().root
	call_deferred("_detach_and_run", root)


func _detach_and_run(root: Window) -> void:
	var tree := get_tree()
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != root:
		reparent(root, false)
	await _run_all()
	print("[PASS3_AUDIT] TOTAL_FAILURES=%d" % _failures)
	tree.quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[PASS3_AUDIT] PASS %s" % label)
	else:
		_failures += 1
		push_error("[PASS3_AUDIT] FAIL %s" % label)


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _run_all() -> void:
	var saved_settings: Dictionary = Global.menu_settings.duplicate(true)
	var saved_mode := int(Global.play_mode)
	var saved_combat := int(Global.combat_mission)
	var saved_special := int(Global.special_mission)
	var saved_briefing := bool(Global.chain_briefing_pending)

	var vp := Vector2(1280.0, 590.0)
	get_window().size = Vector2i(1280, 590)
	await _wait_frames(3)

	# Force LOW/mobile quality & clean starting state
	var had_q := OS.has_environment("DRONE_QUALITY")
	var saved_q := OS.get_environment("DRONE_QUALITY")
	OS.set_environment("DRONE_QUALITY", "low")
	HudLayoutManagerScript.reset_all(false)
	HudLayoutManagerScript.set_safe_area_frame_enabled(true, false)

	# ------------------------------------------------------------------ 1. Safe Area & Profiles
	var safe := HudLayoutManagerScript.get_safe_insets(vp)
	_check(safe.x >= 75.0 and safe.z >= 50.0 and safe.w >= 28.0 and safe.y >= 10.0,
			"iPhone Safe Area insets computed at 1280x590 (L=%.0f T=%.0f R=%.0f B=%.0f)" % [safe.x, safe.y, safe.z, safe.w])

	# Verify unified default OSD rects fit strictly inside safe rect
	for osd_id in ["fpv_telem_left", "fpv_mission", "fpv_telem_right", "fpv_top_banner",
			"fpv_combat_stats", "fpv_wind", "fpv_radio", "fpv_flight_mode", "fpv_rpm"]:
		var spec := HudLayoutManagerScript.get_default_osd_spec(osd_id, vp, safe)
		var r := spec.get("rect", Rect2()) as Rect2
		var inside := r.position.x >= safe.x - 0.5 and r.position.y >= safe.y - 0.5 \
				and r.end.x <= vp.x - safe.z + 0.5 and r.end.y <= vp.y - safe.w + 0.5
		_check(inside, "Default OSD '%s' fits inside iPhone Safe Area: %s" % [osd_id, str(r)])

	# ------------------------------------------------------------------ 2. Main Menu + Options Entry Points + HUD Editor
	var mobile_ps := load("res://GUI/mobile/MobileMenu.tscn") as PackedScene
	_check(mobile_ps != null, "MobileMenu.tscn loaded")
	get_tree().change_scene_to_packed(mobile_ps)
	await _wait_frames(5)
	var mob_menu := get_tree().current_scene
	_check(mob_menu != null, "MobileMenu active")
	var home_hud_btn := mob_menu.find_child("HomeHudEditorButton", true, false) as Button
	_check(home_hud_btn != null, "MobileMenu Home screen exposes HomeHudEditorButton")

	var opts_ps := load("res://GUI/OptionsMenu.tscn") as PackedScene
	var opts_inst := opts_ps.instantiate()
	add_child(opts_inst)
	await _wait_frames(2)
	_check(opts_inst.find_child("OptionsHudEditorButton", true, false) != null,
			"OptionsMenu exposes OptionsHudEditorButton")
	opts_inst.queue_free()
	await _wait_frames(2)

	var main_ps := load("res://GUI/MainMenu.tscn") as PackedScene
	var main_inst := main_ps.instantiate()
	add_child(main_inst)
	await _wait_frames(2)
	_check(main_inst.find_child("MainMenuHudEditorButton", true, false) != null,
			"Desktop MainMenu exposes MainMenuHudEditorButton")
	main_inst.queue_free()
	await _wait_frames(2)

	# Open HUD editor from MobileMenu
	TouchControls.open_layout_editor(true, Callable(), true)
	await _wait_frames(4)
	_check(TouchControls.is_layout_editing(), "HUD editor opened from MainMenu")
	var tb := TouchControls.get_layout_toolbar()
	_check(tb != null and tb.visible, "HudEditorToolbar visible")
	var tb_rect := tb.get_global_rect()
	var top_banner_ctrl := TouchControls.find_child("Mock_fpv_top_banner", true, false) as Control
	if top_banner_ctrl != null:
		var tbr := Rect2(top_banner_ctrl.position, top_banner_ctrl.size * top_banner_ctrl.scale.x)
		_check(not tb_rect.intersects(tbr), "Toolbar does not cover fpv_top_banner at open")

	# Verify Fire and DropRight buttons do not overlap and are inside safe area
	var fire_btn := TouchControls.find_child("TouchFireButton", true, false) as Control
	var drop_r_btn := TouchControls.get("_drop_button_right") as Control
	var drop_btn := TouchControls.get("_drop_button") as Control
	var arm_btn := TouchControls.get("_arm_button") as Control
	var drone_btn := TouchControls.get("_drone_button") as Control
	_check(fire_btn != null and fire_btn.visible, "Touch fire button forced visible inside editor")
	_check(drop_r_btn != null and drop_r_btn.visible, "Touch warhead button forced visible inside editor")
	_check(drone_btn != null and drone_btn.visible, "Touch craft button forced visible inside editor")
	if fire_btn != null and drop_r_btn != null:
		_check(not fire_btn.get_global_rect().intersects(drop_r_btn.get_global_rect()),
				"Fire button and right warhead button do not overlap")
	var live_vp := get_viewport().get_visible_rect().size
	var live_safe := HudLayoutManagerScript.get_safe_insets(live_vp)
	for btn_pair in [["arm", arm_btn], ["drop", drop_btn], ["drop_right", drop_r_btn], ["fire", fire_btn], ["drone", drone_btn]]:
		var bctrl := btn_pair[1] as Control
		if bctrl != null and bctrl.visible:
			var gr := bctrl.get_global_rect()
			var ok_sa := gr.position.x >= live_safe.x - 1.0 and gr.position.y >= live_safe.y - 1.0 \
					and gr.end.x <= live_vp.x - live_safe.z + 1.0 and gr.end.y <= live_vp.y - live_safe.w + 1.0
			_check(ok_sa, "Editor control '%s' stays inside iPhone Safe Area: %s" % [btn_pair[0], str(gr)])

	# Test profile switching + scaling + saving + reload + reset
	HudLayoutManagerScript.switch_profile("profile_2", false)
	HudLayoutManagerScript.set_pos_norm("fpv_mission", Vector2(0.18, 0.25), false)
	HudLayoutManagerScript.set_element_scale("fpv_mission", 1.25, false)
	HudLayoutManagerScript.set_element_scale("fire", 1.15, false)
	HudLayoutManagerScript.save_active_profile()
	_check(HudLayoutManagerScript.get_active_profile() == "profile_2", "Active profile switched to profile_2")
	_check(absf(HudLayoutManagerScript.get_element_scale("fpv_mission") - 1.25) < 0.01, "Profile 2 scale saved")

	HudLayoutManagerScript.switch_profile("profile_1", false)
	_check(absf(HudLayoutManagerScript.get_element_scale("fpv_mission") - 1.0) < 0.01, "Profile 1 preserved untouched")
	HudLayoutManagerScript.switch_profile("profile_2", true)
	Global.load_menu_settings()
	HudLayoutManagerScript.ensure_store()
	_check(HudLayoutManagerScript.get_active_profile() == "profile_2" \
			and absf(HudLayoutManagerScript.get_element_scale("fpv_mission") - 1.25) < 0.01,
			"Saved profile_2 survived Global.load_menu_settings() reload")

	TouchControls.call("_on_layout_done_pressed")
	await _wait_frames(3)
	_check(not TouchControls.is_layout_editing(), "HUD editor closed cleanly")

	# Reset back to default on profile_1 for clean baseline checks
	HudLayoutManagerScript.switch_profile("profile_1", false)
	HudLayoutManagerScript.reset_all(true)

	# ------------------------------------------------------------------ 3. Async Loading of ALL 5 Maps
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	Global.special_mission = 0
	Global.drone_preset = 0
	var mem_samples: Array[Dictionary] = []

	for map_id in ["airport", "ruins", "oilrig", "lis_forest_freestyle", "promzona_plavni"]:
		await AsyncSceneLoaderScript.load_level_async(
			get_tree(), LEVEL_SCENES[map_id], map_id,
			Global.play_mode, Global.combat_mission, "OP", false)
		await _wait_frames(4)
		var metrics := AsyncSceneLoaderScript.get_last_load_metrics()
		var sc := get_tree().current_scene
		_check(sc != null and (sc.get("is_level_ready") == true),
				"Async load ready for '%s' (ms=%d frames=%d)" % [
					map_id, int(metrics.get("duration_ms", 0)), int(metrics.get("progress_frames", 0))])
		_check(int(metrics.get("progress_frames", 0)) >= 4,
				"Async load yielded >= 4 UI frames for '%s'" % map_id)
		_check(MemoryManagerScript.get_active_map_id() == map_id,
				"MemoryManager tracks active map '%s'" % map_id)

		# Verify outgoing map caches were evicted when switching
		if map_id == "ruins":
			var apt := ResourceLoader.load("res://sceneries/AirportLevel.gd")
			_check((apt.get("_cached_hm_grid") as Array).is_empty(),
					"Airport static heightmap cache purged after switching to Ruins")
		elif map_id == "oilrig":
			var rui := ResourceLoader.load("res://sceneries/RuinsLevel.gd")
			_check((rui.get("_ruins_tex_cache") as Dictionary).is_empty(),
					"Ruins static texture cache purged after switching to OilRig")
		elif map_id == "lis_forest_freestyle":
			var rig := ResourceLoader.load("res://sceneries/OilRigLevel.gd")
			_check((rig.get("_rig_steel_faces_cache") as Array).is_empty(),
					"OilRig static steel trimesh cache purged after switching to Lis")
		mem_samples.append(MemoryManagerScript.get_memory_snapshot())

	# ------------------------------------------------------------------ 4. Pause Menu HUD Editor + Flight Props/Warhead + Anti-OOM Retries
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), LEVEL_SCENES["airport"], "airport",
		Global.PlayMode.COMBAT, 1, "OP", false)
	await _wait_frames(4)
	var airport_sc := get_tree().current_scene
	var drone := airport_sc.get_node_or_null("Drone")
	_check(drone != null, "Airport Drone present")
	if drone != null:
		var pivots: Array = []
		if drone.has_meta("prop_pivots"):
			pivots = drone.get_meta("prop_pivots", [])
		else:
			for ch in drone.get_children():
				if ch.has_meta("prop_pivots"):
					pivots = ch.get_meta("prop_pivots", [])
					break
		_check(pivots.size() >= 4, "Airport FPV propellers preserved (%d)" % pivots.size())
		var wh := drone.get_node_or_null("WarheadVisual")
		if wh == null:
			wh = drone.find_child("*Warhead*", true, false)
		_check(wh != null, "FPV Warhead attachment preserved on Airport combat drone")

	# PauseMenu -> open HUD editor -> move & save -> close back to PauseMenu -> resume
	var pm := airport_sc.get("pause_menu") as Control
	_check(pm != null, "PauseMenu exists in AirportLevel")
	if pm != null:
		get_tree().paused = true
		pm.call("show_menu", true)
		await _wait_frames(2)
		pm.call("_on_hud_layout_pressed")
		await _wait_frames(3)
		_check(TouchControls.is_layout_editing() and get_tree().paused,
				"HUD editor opens from PauseMenu while game is paused")
		HudLayoutManagerScript.set_pos_norm("fpv_mission", Vector2(0.19, 0.28), false)
		HudLayoutManagerScript.set_element_scale("fpv_mission", 1.18, true)
		TouchControls.call("_on_layout_done_pressed")
		await _wait_frames(2)
		_check(not TouchControls.is_layout_editing() and pm.visible,
				"Closing PauseMenu HUD editor restores PauseMenu cleanly")
		pm.call("_on_resume_pressed")
		await _wait_frames(2)
		_check(not get_tree().paused, "Resumed flight after PauseMenu HUD edit")
		HudLayoutManagerScript.reset_all(true)

	# 3 consecutive retries on Airport + return to menu -> anti-OOM leak check
	var pre_retry_snap := MemoryManagerScript.get_memory_snapshot()
	for retry_i in range(3):
		await AsyncSceneLoaderScript.load_level_async(
			get_tree(), LEVEL_SCENES["airport"], "airport",
			Global.PlayMode.COMBAT, 1, "OP", true)
		await _wait_frames(3)
	await _wait_frames(3)
	var post_retry_snap := MemoryManagerScript.get_memory_snapshot()
	var retry_growth_mb := float(post_retry_snap["static_mb"]) - float(pre_retry_snap["static_mb"])
	print("[PASS3_AUDIT] RAM pre_retry=%.1f MB -> post_3x_retry=%.1f MB (delta=%+.1f MB)" % [
		float(pre_retry_snap["static_mb"]), float(post_retry_snap["static_mb"]), retry_growth_mb])
	_check(retry_growth_mb < 35.0, "Static RAM bounded across 3 retries (delta=%.1f MB)" % retry_growth_mb)

	# Return to menu via AsyncSceneLoader.load_menu_async -> full purge check
	await AsyncSceneLoaderScript.load_menu_async(get_tree(), "res://GUI/mobile/MobileMenu.tscn")
	await _wait_frames(6)
	var apt_after := ResourceLoader.load("res://sceneries/AirportLevel.gd")
	var exp_scr := ResourceLoader.load("res://combat/explosion.gd")
	var trc_scr := ResourceLoader.load("res://combat/tracer.gd")
	var hit_scr := ResourceLoader.load("res://combat/hit_fx.gd")
	_check((apt_after.get("_cached_hm_grid") as Array).is_empty(),
			"Airport heightmap cache purged on return to menu")
	_check((exp_scr.get("_explosion_pool") as Array).is_empty(),
			"Explosion pool empty after level exit")
	_check((trc_scr.get("_pool") as Array).is_empty(),
			"AATracer pool empty after level exit")
	_check((hit_scr.get("_pool") as Dictionary).is_empty(),
			"HitFx pool empty after level exit")
	_check(MilitaryStructures.spawned_positions.is_empty(),
			"MilitaryStructures registry cleared after level exit")
	var menu_snap := MemoryManagerScript.get_memory_snapshot()
	print("[PASS3_AUDIT] Menu after full purge: static=%.1f MB orphans=%d" % [
		float(menu_snap["static_mb"]), int(menu_snap["orphan_nodes"])])
	if int(menu_snap["orphan_nodes"]) > 0:
		print_orphan_nodes()
	_check(int(menu_snap["orphan_nodes"]) == 0,
			"Zero orphan nodes after full menu purge (orphans=%d)" % int(menu_snap["orphan_nodes"]))
	_check(float(QualityManager.get_value("target_fps", 60.0)) == 60.0,
			"QualityManager target FPS configured")
	if had_q:
		OS.set_environment("DRONE_QUALITY", saved_q)
	else:
		OS.unset_environment("DRONE_QUALITY")
	Global.menu_settings = saved_settings
	Global.play_mode = saved_mode
	Global.combat_mission = saved_combat
	Global.special_mission = saved_special
	Global.chain_briefing_pending = saved_briefing
	Global.save_menu_settings()
