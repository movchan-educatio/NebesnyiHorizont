extends Node

const HudLayoutManagerScript = preload("res://scripts/util/hud_layout_manager.gd")
const AsyncSceneLoaderScript = preload("res://scripts/util/async_scene_loader.gd")

const ARTIFACT_DIR := "C:/Users/USER_UA/.gemini/antigravity/brain/fbcdf8c0-e38a-4346-8358-030912c58920"
const SHOTS_DIR := "res://qa_shots/pass3"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS_DIR))
	var root := get_tree().root
	call_deferred("_detach_and_run", root)


func _detach_and_run(root: Window) -> void:
	var tree := get_tree()
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != root:
		reparent(root, false)
	var win := get_window()
	if win != null:
		win.size = Vector2i(1280, 590)
	await _run_shots()
	tree.quit(0)


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		push_error("[PASS3_SHOTS] null viewport image for " + filename)
		return
	if img.get_width() != 1280 or img.get_height() != 590:
		img.resize(1280, 590, Image.INTERPOLATE_LANCZOS)
	var local_abs := ProjectSettings.globalize_path(SHOTS_DIR + "/" + filename)
	img.save_png(local_abs)
	img.save_png(ARTIFACT_DIR + "/" + filename)
	print("[PASS3_SHOTS] saved %s (%dx%d)" % [filename, img.get_width(), img.get_height()])


func _prepare_flight(lvl: Node3D, cam_pos: Vector3, look_target: Vector3, speed: float = 14.0, throttle: float = 0.58) -> void:
	if lvl == null or not is_instance_valid(lvl):
		return
	var help := lvl.get_node_or_null("Help") as CanvasLayer
	if help != null:
		help.visible = false
	var cb := lvl.get("_chain_brief_layer") as CanvasLayer
	if cb != null:
		cb.visible = false
	lvl.set("_osd_visible", true)
	var drone := lvl.get_node_or_null("Drone") as RigidBody3D
	var fpv_cam := lvl.get_node_or_null("Drone/FPVCamera") as Camera3D
	if drone != null and fpv_cam != null:
		fpv_cam.current = true
		drone.freeze = false
		drone.global_position = cam_pos
		drone.look_at(look_target, Vector3.UP)
		drone.linear_velocity = (look_target - cam_pos).normalized() * speed
	var rc := lvl.get_node_or_null("RadioController")
	if rc != null:
		rc.set("armed", true)
		rc.set("test_throttle", throttle)
	if lvl.has_method("apply_hud_customization"):
		lvl.call("apply_hud_customization")


func _step_flight_and_settle(lvl: Node3D = null, cam_pos: Vector3 = Vector3.ZERO,
		look_target: Vector3 = Vector3.ZERO, speed: float = 14.0, settle_ms: int = 1350) -> void:
	var t_end := Time.get_ticks_msec() + settle_ms
	var frames := 0
	while (Time.get_ticks_msec() < t_end or frames < 24) and frames < 240:
		if lvl != null and is_instance_valid(lvl):
			var drone := lvl.get_node_or_null("Drone") as RigidBody3D
			if drone != null:
				var dt_s := float(frames) / 60.0
				var cur_p := cam_pos + (look_target - cam_pos).normalized() * (speed * minf(dt_s, 1.0) * 0.45)
				drone.global_position = cur_p
				drone.look_at(look_target, Vector3.UP)
				drone.linear_velocity = (look_target - cam_pos).normalized() * speed
		await get_tree().process_frame
		await get_tree().physics_frame
		frames += 1


func _run_shots() -> void:
	var saved_settings: Dictionary = Global.menu_settings.duplicate(true)
	var saved_mode := int(Global.play_mode)
	var saved_mission := int(Global.combat_mission)
	var saved_special := int(Global.special_mission)
	var saved_briefing := bool(Global.chain_briefing_pending)
	var saved_preset := int(Global.drone_preset)
	var saved_props := bool(GameSettings.hud_config.get("fpv_props", true))

	OS.set_environment("DRONE_QUALITY", "low")
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("SHOW_FPS_OVERLAY", "1")
	OS.set_environment("IPHONE_SAFE_AREA", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	OS.set_environment("MOBILE_UI", "1")

	HudLayoutManagerScript.reset_all(false)
	HudLayoutManagerScript.set_safe_area_frame_enabled(true, false)
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 2
	Global.special_mission = 0
	Global.chain_briefing_pending = false
	Global.drone_preset = 0
	GameSettings.hud_config["fpv_props"] = true

	# ------------------------------------------------------------------
	# 1. HUD Editor opened from Main Menu + iPhone Safe Area ON
	# ------------------------------------------------------------------
	var mobile_ps := load("res://GUI/mobile/MobileMenu.tscn") as PackedScene
	get_tree().change_scene_to_packed(mobile_ps)
	await _wait_frames(8)
	TouchControls.open_layout_editor(true, Callable(), true)
	await _wait_frames(6)
	TouchControls.set("_layout_selected_id", "fire")
	var tb := TouchControls.get_layout_toolbar()
	if tb != null:
		tb.call("sync_state", "fire", false)
	var drawer := TouchControls.get("_drawer") as Control
	if drawer != null:
		drawer.queue_redraw()
	await _save_shot("01_hud_editor_main_menu_safe_area.png")
	TouchControls.call("_on_layout_done_pressed")
	await _wait_frames(3)

	# Re-assert Combat Mode after MobileMenu so live levels showcase full Combat HUD + Warhead.
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 2
	Global.special_mission = 0
	Global.chain_briefing_pending = false

	# ------------------------------------------------------------------
	# 2. HUD Editor opened from Pause Menu over Airport + Safe Area ON
	# ------------------------------------------------------------------
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), "res://sceneries/AirportLevel.tscn", "airport",
		Global.PlayMode.COMBAT, 2, "OP", false)
	var airport_sc := get_tree().current_scene as Node3D
	_prepare_flight(airport_sc, Vector3(-58.0, 26.0, -148.0), Vector3(115.0, 8.0, -35.0), 10.0, 0.56)
	await _step_flight_and_settle(airport_sc, Vector3(-58.0, 26.0, -148.0), Vector3(115.0, 8.0, -35.0), 10.0, 900)
	var pm := airport_sc.get("pause_menu") as Control
	if pm != null:
		get_tree().paused = true
		pm.call("show_menu", true)
		await _wait_frames(3)
		pm.call("_on_hud_layout_pressed")
		await _wait_frames(5)
		TouchControls.set("_layout_selected_id", "fpv_mission")
		var tb2 := TouchControls.get_layout_toolbar()
		if tb2 != null:
			tb2.call("sync_state", "fpv_mission", false)
		var dr2 := TouchControls.get("_drawer") as Control
		if dr2 != null:
			dr2.queue_redraw()
		await _save_shot("02_hud_editor_pause_menu_safe_area.png")

		# ------------------------------------------------------------------
		# 3. Custom moved/scaled HUD in live Airport FPV flight
		# ------------------------------------------------------------------
		HudLayoutManagerScript.switch_profile("profile_2", false)
		HudLayoutManagerScript.set_pos_norm("fpv_mission", Vector2(0.24, 0.34), false)
		HudLayoutManagerScript.set_element_scale("fpv_mission", 1.22, false)
		HudLayoutManagerScript.set_pos_norm("fpv_telem_right", Vector2(0.84, 0.14), false)
		HudLayoutManagerScript.set_element_scale("fpv_telem_right", 1.15, false)
		HudLayoutManagerScript.set_pos_norm("fire", Vector2(0.86, 0.56), false)
		HudLayoutManagerScript.set_element_scale("fire", 1.20, false)
		HudLayoutManagerScript.set_pos_norm("drop_right", Vector2(0.86, 0.78), false)
		HudLayoutManagerScript.set_element_scale("drop_right", 1.16, false)
		HudLayoutManagerScript.save_active_profile()
		TouchControls.call("_on_layout_done_pressed")
		await _wait_frames(3)
		pm.call("_on_resume_pressed")
		await _wait_frames(3)
	TouchControls.set_enabled(true)
	TouchControls.set("touch_mode", true)
	_prepare_flight(airport_sc, Vector3(-42.0, 26.0, -135.0), Vector3(115.0, 7.0, -25.0), 15.0, 0.58)
	await _step_flight_and_settle(airport_sc, Vector3(-42.0, 26.0, -135.0), Vector3(115.0, 7.0, -25.0), 15.0, 1300)
	await _save_shot("03_custom_hud_in_flight.png")

	# Reset back to clean default profile_1 for loading/gameplay shots
	HudLayoutManagerScript.switch_profile("profile_1", false)
	HudLayoutManagerScript.reset_all(true)

	# ------------------------------------------------------------------
	# 4. Async Loading Screen captured mid-stream
	# ------------------------------------------------------------------
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	AsyncSceneLoaderScript.load_level_async(
		get_tree(), "res://sceneries/PromzonaPlavniLevel.tscn", "promzona_plavni",
		Global.PlayMode.COMBAT, 1, "OP", false)
	var captured_loading := false
	var spin_guard := 0
	while AsyncSceneLoaderScript.is_loading() and spin_guard < 360:
		await get_tree().process_frame
		spin_guard += 1
		var overlay := get_tree().root.get_node_or_null("GlobalLoadingOverlay")
		if overlay != null and not captured_loading and spin_guard >= 8:
			var bar := overlay.find_child("ProgressBar", true, false)
			if bar == null:
				var anim_node := overlay.find_child("LoadingRoot", true, false)
				if anim_node != null and spin_guard >= 12:
					await _save_shot("04_async_loading_screen.png")
					captured_loading = true
			elif float(bar.get("value")) >= 18.0 or spin_guard >= 14:
				await _save_shot("04_async_loading_screen.png")
				captured_loading = true
	if not captured_loading:
		await _save_shot("04_async_loading_screen.png")
	while AsyncSceneLoaderScript.is_loading():
		await get_tree().process_frame
	await _wait_frames(5)

	# ------------------------------------------------------------------
	# 6. Promzona + Plavni 3x Gameplay + FPS/ms/DC/MB telemetry
	# ------------------------------------------------------------------
	var prom_sc := get_tree().current_scene as Node3D
	TouchControls.set_enabled(true)
	TouchControls.set("touch_mode", true)
	_prepare_flight(prom_sc, Vector3(-118.0, 30.0, 52.0), Vector3(-25.0, 5.0, -70.0), 16.0, 0.56)
	await _step_flight_and_settle(prom_sc, Vector3(-118.0, 30.0, 52.0), Vector3(-25.0, 5.0, -70.0), 16.0, 1400)
	await _save_shot("06_gameplay_promzona_3x_fps.png")

	# ------------------------------------------------------------------
	# 5. New Airport Gameplay + FPS/ms/DC/MB telemetry (default HUD)
	# ------------------------------------------------------------------
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 2
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), "res://sceneries/AirportLevel.tscn", "airport",
		Global.PlayMode.COMBAT, 2, "OP", false)
	var apt2 := get_tree().current_scene as Node3D
	TouchControls.set_enabled(true)
	TouchControls.set("touch_mode", true)
	_prepare_flight(apt2, Vector3(-58.0, 26.0, -148.0), Vector3(120.0, 6.0, -45.0), 16.0, 0.58)
	await _step_flight_and_settle(apt2, Vector3(-58.0, 26.0, -148.0), Vector3(120.0, 6.0, -45.0), 16.0, 1400)
	await _save_shot("05_gameplay_airport_fps.png")

	# ------------------------------------------------------------------
	# 7. Ruins 3x Gameplay + FPS/ms/DC/MB telemetry
	# ------------------------------------------------------------------
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), "res://sceneries/RuinsLevel.tscn", "ruins",
		Global.PlayMode.COMBAT, 1, "OP", false)
	var ruins_sc := get_tree().current_scene as Node3D
	TouchControls.set_enabled(true)
	TouchControls.set("touch_mode", true)
	_prepare_flight(ruins_sc, Vector3(-395.0, 36.0, -390.0), Vector3(-160.0, 8.0, -180.0), 15.0, 0.56)
	await _step_flight_and_settle(ruins_sc, Vector3(-395.0, 36.0, -390.0), Vector3(-160.0, 8.0, -180.0), 15.0, 1400)
	await _save_shot("07_gameplay_ruins_3x_fps.png")

	# ------------------------------------------------------------------
	# 8. OilRig 3x Archipelago Gameplay + FPS/ms/DC/MB telemetry
	# ------------------------------------------------------------------
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), "res://sceneries/OilRigLevel.tscn", "oilrig",
		Global.PlayMode.COMBAT, 1, "OP", false)
	var rig_sc := get_tree().current_scene as Node3D
	TouchControls.set_enabled(true)
	TouchControls.set("touch_mode", true)
	_prepare_flight(rig_sc, Vector3(-320.0, 125.0, 330.0), Vector3(220.0, 18.0, -220.0), 16.0, 0.56)
	await _step_flight_and_settle(rig_sc, Vector3(-320.0, 125.0, 330.0), Vector3(220.0, 18.0, -220.0), 16.0, 1400)
	await _save_shot("08_gameplay_oilrig_3x_fps.png")

	# Restore clean prefs
	Global.menu_settings = saved_settings
	Global.play_mode = saved_mode
	Global.combat_mission = saved_mission
	Global.special_mission = saved_special
	Global.chain_briefing_pending = saved_briefing
	Global.drone_preset = saved_preset
	GameSettings.hud_config["fpv_props"] = saved_props
	Global.save_menu_settings()

	print("[PASS3_SHOTS] ALL 8 SCREENSHOTS CAPTURED")
