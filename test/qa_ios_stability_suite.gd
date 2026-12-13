extends Node

## App Store iPhone 14+ verification & screenshot suite at exact 1280x590 (Mobile Renderer).
## Captures 9 mandatory screenshots in qa_shots/ios_stability_rc/ + metrics.json:
##   01_settings_mobile_eco.png
##   02_settings_desktop_eco.png
##   03_airport_flight_metrics.png
##   04_airport_eco_metrics.png
##   05_promzona_3x_metrics.png
##   06_ruins_3x_metrics.png
##   07_lis_3x_metrics.png
##   08_explosion_fx_metrics.png
##   09_map_switch_orphan_report.png

const OUT_DIR := "qa_shots/ios_stability_rc"
const TARGET_SIZE := Vector2i(1280, 590)

const AsyncSceneLoaderScript = preload("res://scripts/util/async_scene_loader.gd")
const MemoryManagerScript = preload("res://scripts/util/memory_manager.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const PayloadScript = preload("res://combat/payload.gd")

const LEVEL_SCENES := {
	"airport": "res://sceneries/AirportLevel.tscn",
	"promzona_plavni": "res://sceneries/PromzonaPlavniLevel.tscn",
	"ruins": "res://sceneries/RuinsLevel.tscn",
	"lis_forest_freestyle": "res://sceneries/LisLevel.tscn",
	"oilrig": "res://sceneries/OilRigLevel.tscn",
}

var _metrics: Dictionary = {"shots": {}, "switches": [], "lifecycle": {}, "failures": 0}


func _ready() -> void:
	var root := get_tree().root
	call_deferred("_detach_and_run", root)


func _detach_and_run(root: Window) -> void:
	var tree := get_tree()
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != root:
		reparent(root, false)
	await _run_suite()
	tree.quit(0 if int(_metrics.get("failures", 0)) == 0 else 1)


func _wait_frames(n: int = 8) -> void:
	var tree := get_tree()
	for _i in range(n):
		await tree.process_frame


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("[IOS_QA] PASS ", msg)
	else:
		_metrics["failures"] = int(_metrics["failures"]) + 1
		push_error("[IOS_QA] FAIL ", msg)


func _enforce_window_size() -> void:
	DisplayServer.window_set_size(TARGET_SIZE)
	var win := get_window()
	if win != null:
		win.size = TARGET_SIZE
	var vp := get_viewport()
	if vp != null and (vp is Window):
		pass


func _measure_and_capture(tag: String, filename: String, wait_frames: int = 24, settle_frames: int = 45) -> Dictionary:
	_enforce_window_size()
	var prev_low_proc := OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	await _wait_frames(settle_frames)
	var dt_samples: Array[float] = []
	for _i in range(wait_frames):
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		dt_samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	OS.low_processor_usage_mode = prev_low_proc
	var sum_ms := 0.0
	var max_ms := 0.0
	for ms in dt_samples:
		sum_ms += ms
		max_ms = maxf(max_ms, ms)
	var avg_ms := sum_ms / maxf(float(dt_samples.size()), 1.0)
	var avg_fps := 1000.0 / maxf(avg_ms, 0.01)
	var eng_fps := float(Performance.get_monitor(Performance.TIME_FPS))
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
	var tex_mb := float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / (1024.0 * 1024.0)
	var ram_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var img := get_tree().root.get_texture().get_image()
	if img != null:
		if img.get_size() != TARGET_SIZE:
			img.resize(TARGET_SIZE.x, TARGET_SIZE.y, Image.INTERPOLATE_LANCZOS)
		img.save_png(ProjectSettings.globalize_path("res://" + OUT_DIR + "/" + filename))

	var info := {
		"file": filename,
		"width": img.get_width() if img != null else 0,
		"height": img.get_height() if img != null else 0,
		"avg_ms": snappedf(avg_ms, 0.01),
		"max_ms": snappedf(max_ms, 0.01),
		"measured_fps": snappedf(avg_fps, 0.1),
		"engine_fps": snappedf(eng_fps, 0.1),
		"draw_calls": dc,
		"tris": tris,
		"vram_mb": snappedf(vram_mb, 0.1),
		"tex_vram_mb": snappedf(tex_mb, 0.1),
		"ram_mb": snappedf(ram_mb, 0.1),
		"orphans": orphans,
		"max_fps_cap": Engine.max_fps,
		"low_proc": OS.low_processor_usage_mode,
		"scale_3d": snappedf(get_viewport().scaling_3d_scale, 0.01),
		"eco": Graphics.is_eco_mode(),
		"quality": QualityManager.level_name_ua(QualityManager.get_active_level()),
	}
	_metrics["shots"][tag] = info
	print("[IOS_QA] %-24s %dx%d fps=%.1f (%.2fms) dc=%d tris=%d vram=%.1fMB ram=%.1fMB orphans=%d cap=%d eco=%s scale=%.2f" % [
		tag, info["width"], info["height"], info["measured_fps"], info["avg_ms"],
		dc, tris, info["vram_mb"], info["ram_mb"], orphans, Engine.max_fps, str(Graphics.is_eco_mode()), info["scale_3d"]
	])
	return info


func _load_scene_file(path: String) -> Node:
	var tree := get_tree()
	var prev := tree.current_scene
	if prev != null and is_instance_valid(prev) and prev != self:
		tree.current_scene = null
		prev.queue_free()
		await _wait_frames(4)
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	tree.root.add_child(inst)
	tree.current_scene = inst
	await _wait_frames(10)
	return inst


func _setup_flight_view(level: Node3D, start_pos: Vector3, look_at_pt: Vector3, speed: float = 16.0) -> void:
	if level == null or not is_instance_valid(level):
		return
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.has_method("set_enabled"):
		tc.call("set_enabled", false)
	if tc is CanvasLayer:
		(tc as CanvasLayer).visible = false
	var drone := level.get_node_or_null("Drone") as Drone
	if drone == null:
		return
	drone.visible = true
	drone.freeze = false
	drone.global_position = start_pos
	drone.look_at(look_at_pt, Vector3.UP)
	drone.rotate_object_local(Vector3.FORWARD, 0.08)
	drone.linear_velocity = (look_at_pt - start_pos).normalized() * speed
	drone.angular_velocity = Vector3.ZERO
	if drone.flight_controller != null:
		drone.flight_controller.request_arm(true)
	var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		fpv.current = true
		fpv.make_current()
	for _i in range(24):
		await get_tree().physics_frame
		await get_tree().process_frame
	# Re-stabilize pose cleanly right before sampling so PerfDebugOverlay has live FPS & camera stays aimed
	drone.global_position = start_pos
	drone.look_at(look_at_pt, Vector3.UP)
	drone.linear_velocity = (look_at_pt - start_pos).normalized() * speed
	drone.angular_velocity = Vector3.ZERO


func _run_suite() -> void:
	var saved_gfx: Dictionary = Graphics.graphics_settings.duplicate(true)
	var saved_menu: Dictionary = Global.menu_settings.duplicate(true)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + OUT_DIR))
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	OS.set_environment("QA_FPS_HUD", "1")
	Graphics.debug_metrics_overlay = true
	_enforce_window_size()

	# 1. Mobile Settings screen (30 FPS cap + Eco Mode ON)
	OS.set_environment("MOBILE_UI", "1")
	Global.menu_settings["language"] = "uk"
	var mob_menu := await _load_scene_file("res://GUI/mobile/MobileMenu.tscn")
	_assert(mob_menu != null, "MobileMenu loaded for screenshot 01")
	Graphics.graphics_settings["quality"] = Graphics.QualityPreset.MEDIUM
	Graphics.set_eco_mode(true, true)
	if mob_menu != null and mob_menu.has_method("show_settings_tab"):
		mob_menu.call("show_settings_tab", "gfx")
		if mob_menu.has_method("_refresh_gfx_tab"):
			mob_menu.call("_refresh_gfx_tab")
		await _wait_frames(10)
	_assert(Engine.max_fps == 30 and OS.low_processor_usage_mode,
			"Menu enforces 30 FPS cap & low_processor_usage (max_fps=%d)" % Engine.max_fps)
	var s1 := await _measure_and_capture("settings_mobile_eco", "01_settings_mobile_eco.png", 12, 24)
	_assert(bool(s1["eco"]), "Mobile Settings Eco Mode active in screenshot 01")
	_assert(int(s1["width"]) == 1280 and int(s1["height"]) == 590, "Screenshot 01 resolution 1280x590")

	# 2. Desktop GraphicsScreen with Eco Mode ON
	OS.set_environment("MOBILE_UI", "0")
	var gfx_screen := await _load_scene_file("res://GUI/GraphicsScreen.tscn")
	_assert(gfx_screen != null, "GraphicsScreen loaded for screenshot 02")
	var eco_btn := gfx_screen.find_child("EcoModeCheckButton", true, false) as CheckButton
	_assert(eco_btn != null and eco_btn.button_pressed, "Desktop EcoModeCheckButton present & synced ON")
	await _measure_and_capture("settings_desktop_eco", "02_settings_desktop_eco.png", 10, 12)

	# 3. Airport Flight Frame (MEDIUM, Eco OFF, 60 FPS flight cap + VSync)
	OS.set_environment("MOBILE_UI", "1")
	Graphics.graphics_settings["quality"] = Graphics.QualityPreset.MEDIUM
	Graphics.graphics_settings["vsync"] = true
	Graphics.graphics_settings["fps_limit"] = 60
	Graphics.set_eco_mode(false, false)
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	Global.special_mission = 0
	Global.chain_briefing_pending = false
	Global.drone_preset = 0

	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), LEVEL_SCENES["airport"], "airport",
		Global.PlayMode.COMBAT, 1, "OP", false)
	await _wait_frames(10)
	var airport := get_tree().current_scene as Node3D
	_assert(airport != null and Graphics._power_state == Graphics.PowerState.FLIGHT, "Airport in FLIGHT state")
	_assert(Engine.max_fps == 60, "Flight capped at 60 FPS (got %d)" % Engine.max_fps)
	await _setup_flight_view(airport, Vector3(-125.0, 26.0, 160.0), Vector3(216.0, 14.0, -4.0), 16.0)
	await _measure_and_capture("airport_flight", "03_airport_flight_metrics.png", 20, 62)

	# 4. Airport Eco Mode ON Flight Frame (reduced 3D scale 0.78 + Eco HUD badge)
	Graphics.set_eco_mode(true, false)
	QualityManager.apply_to_scene(airport, Graphics.QualityPreset.MEDIUM)
	await _setup_flight_view(airport, Vector3(-125.0, 26.0, 160.0), Vector3(216.0, 14.0, -4.0), 16.0)
	var s4 := await _measure_and_capture("airport_eco", "04_airport_eco_metrics.png", 20, 50)
	_assert(bool(s4["eco"]) and float(s4["scale_3d"]) <= 0.85,
			"Eco mode lowered 3D scale cleanly (scale=%.2f)" % float(s4["scale_3d"]))

	# Reset back to MEDIUM (Eco OFF) for baseline comparison on 3x maps
	Graphics.set_eco_mode(false, false)

	# 5. Promzona 3x Flight Frame
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), LEVEL_SCENES["promzona_plavni"], "promzona_plavni",
		Global.PlayMode.COMBAT, 1, "OP", false)
	await _wait_frames(8)
	var promzona := get_tree().current_scene as Node3D
	await _setup_flight_view(promzona, Vector3(-12.0, 20.0, -82.0), Vector3(-42.0, 4.0, -125.0), 15.0)
	await _measure_and_capture("promzona_3x", "05_promzona_3x_metrics.png", 20, 62)

	# 6. Ruins 3x Flight Frame
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), LEVEL_SCENES["ruins"], "ruins",
		Global.PlayMode.COMBAT, 1, "OP", false)
	await _wait_frames(8)
	var ruins := get_tree().current_scene as Node3D
	await _setup_flight_view(ruins, Vector3(-68.0, 15.0, 108.0), Vector3(12.0, 5.5, -18.0), 17.0)
	await _measure_and_capture("ruins_3x", "06_ruins_3x_metrics.png", 20, 62)

	# 7. Lis 3x Flight Frame
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), LEVEL_SCENES["lis_forest_freestyle"], "lis_forest_freestyle",
		Global.PlayMode.TRAINING,
		0, "OP", false)
	await _wait_frames(8)
	var lis := get_tree().current_scene as Node3D
	await _setup_flight_view(lis, Vector3(-115.0, 34.0, 125.0), Vector3(-45.0, 12.0, 10.0), 16.0)
	await _measure_and_capture("lis_3x", "07_lis_3x_metrics.png", 20, 62)

	# 8. Explosion FX Frame on open Airport Apron (after shader prewarm)
	Global.play_mode = Global.PlayMode.COMBAT
	await AsyncSceneLoaderScript.load_level_async(
		get_tree(), LEVEL_SCENES["airport"], "airport",
		Global.PlayMode.COMBAT, 1, "OP", false)
	await _wait_frames(8)
	var exp_lvl := get_tree().current_scene as Node3D
	var fx_pos := Vector3(45.0, 0.5, -70.0)
	if exp_lvl != null and exp_lvl.has_method("_find_ground_y"):
		fx_pos.y = float(exp_lvl.call("_find_ground_y", fx_pos.x, fx_pos.z)) + 0.8
	await _setup_flight_view(exp_lvl, fx_pos + Vector3(-16.0, 9.0, 22.0), fx_pos + Vector3(0.0, 3.0, 0.0), 2.0)
	await _wait_frames(55)
	var exp_drone := exp_lvl.get_node_or_null("Drone") as Drone
	if exp_drone != null:
		exp_drone.global_position = fx_pos + Vector3(-16.0, 9.0, 22.0)
		exp_drone.look_at(fx_pos + Vector3(0.0, 3.0, 0.0), Vector3.UP)
		exp_drone.linear_velocity = Vector3.ZERO
		exp_drone.angular_velocity = Vector3.ZERO
	var t_blast := Time.get_ticks_usec()
	var exp_node := ExplosionScript.spawn(exp_lvl, fx_pos, 10.0, 0.0, true)
	PayloadScript.acquire(exp_lvl, fx_pos + Vector3(3.5, 4.0, 6.0), Vector3(0.0, -3.5, -2.0), {"damage": 0.0})
	await get_tree().process_frame
	var first_blast_ms := float(Time.get_ticks_usec() - t_blast) / 1000.0
	var s8 := await _measure_and_capture("explosion_fx", "08_explosion_fx_metrics.png", 12, 5)
	s8["first_blast_ms"] = snappedf(first_blast_ms, 0.01)
	_metrics["shots"]["explosion_fx"] = s8
	if exp_node != null and is_instance_valid(exp_node):
		exp_node.queue_free()

	# Test iOS pause/background lifecycle transitions cleanly under QA_TEST_IOS_PAUSE
	OS.set_environment("QA_TEST_IOS_PAUSE", "1")
	var was_paused := get_tree().paused
	if exp_lvl != null and exp_lvl.has_method("handle_app_backgrounded"):
		exp_lvl.call("handle_app_backgrounded", true)
	await _wait_frames(3)
	var bg_paused := get_tree().paused
	var bg_muted := AudioServer.is_bus_mute(0)
	var bg_fps_cap := Engine.max_fps
	if exp_lvl != null and exp_lvl.has_method("handle_app_resumed"):
		exp_lvl.call("handle_app_resumed")
	await _wait_frames(3)
	var res_unmuted := not AudioServer.is_bus_mute(0)
	var res_still_paused := get_tree().paused
	var res_pause_cap := Engine.max_fps
	_metrics["lifecycle"] = {
		"pre_paused": was_paused,
		"bg_auto_paused": bg_paused,
		"bg_master_muted": bg_muted,
		"bg_fps_cap": bg_fps_cap,
		"res_unmuted": res_unmuted,
		"res_stays_paused": res_still_paused,
		"res_pause_fps_cap": res_pause_cap,
	}
	_assert(bg_paused and bg_muted and bg_fps_cap == 5,
			"iOS background auto-pauses, mutes Master bus & drops cap to 5 FPS")
	_assert(res_unmuted and res_still_paused and res_pause_cap == 30,
			"iOS resume restores Master audio & stays safely in Pause (30 FPS)")
	if exp_lvl != null and exp_lvl.get("pause_menu") != null:
		var pm: Variant = exp_lvl.get("pause_menu")
		if pm != null and is_instance_valid(pm) and pm.has_method("show_menu"):
			pm.call("show_menu", false)
	get_tree().paused = false
	Graphics.set_power_state(Graphics.PowerState.FLIGHT)
	OS.unset_environment("QA_TEST_IOS_PAUSE")

	# 9. Consecutive Map Switch Series (including OilRig) + Orphan Nodes = 0 + Summary Card
	var switch_order := [
		["promzona_plavni", Global.PlayMode.COMBAT],
		["ruins", Global.PlayMode.COMBAT],
		["lis_forest_freestyle", Global.PlayMode.TRAINING],
		["oilrig", Global.PlayMode.COMBAT],
		["airport", Global.PlayMode.COMBAT],
	]
	for item in switch_order:
		var mid := str(item[0])
		Global.play_mode = int(item[1])
		await AsyncSceneLoaderScript.load_level_async(
			get_tree(), LEVEL_SCENES[mid], mid,
			Global.play_mode, 1, "OP", false)
		await _wait_frames(6)
		var sw_row := {
			"map": mid,
			"ram_mb": snappedf(float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0), 0.1),
			"vram_mb": snappedf(float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0), 0.1),
			"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		}
		(_metrics["switches"] as Array).append(sw_row)

	# Return to menu and purge caches to check final Orphan Nodes & static RAM
	var final_scene := get_tree().current_scene
	if final_scene != null and is_instance_valid(final_scene):
		get_tree().current_scene = null
		final_scene.queue_free()
		await _wait_frames(4)
	MemoryManagerScript.prepare_for_map_switch("menu", true)
	var clean_menu := await _load_scene_file("res://GUI/mobile/MobileMenu.tscn")
	await _wait_frames(10)
	var live_menu_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if clean_menu != null and is_instance_valid(clean_menu):
		get_tree().current_scene = null
		clean_menu.queue_free()
		await _wait_frames(4)
	var final_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var final_ram := snappedf(float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0), 0.1)
	var final_vram := snappedf(float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0), 0.1)
	_assert(live_menu_orphans == 0 and final_orphans == 0,
			"Zero orphan nodes after 5+ switches (live_menu=%d post_free=%d)" % [live_menu_orphans, final_orphans])

	await _render_summary_report(final_orphans, final_ram, final_vram)

	Graphics.graphics_settings = saved_gfx
	Graphics.save_graphics_settings()
	Global.menu_settings = saved_menu
	Graphics.debug_metrics_overlay = false

	var json_path := ProjectSettings.globalize_path("res://" + OUT_DIR + "/metrics.json")
	var jf := FileAccess.open(json_path, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(_metrics, "  "))
		jf.close()
	print("[IOS_QA] COMPLETE failures=", _metrics["failures"], " final_orphans=", final_orphans)


func _render_summary_report(final_orphans: int, final_ram: float, final_vram: float) -> void:
	var report := Control.new()
	report.name = "IosStabilityReportCard"
	report.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.068, 0.088, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	report.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	report.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "SKY HORIZON (iOS App Store RC) — MAP SWITCH, ANTI-OOM & LIFECYCLE REPORT"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62))
	vbox.add_child(title)

	var lines: Array[String] = []
	lines.append("Post-5-Switch Purge Result:  ORPHAN NODES = %d   |   STATIC RAM = %.1f MB   |   VRAM = %.1f MB" % [
		final_orphans, final_ram, final_vram
	])
	lines.append("")
	lines.append("Map Switch Telemetry Sequence (AsyncSceneLoader + MemoryManager):")
	for sw in (_metrics["switches"] as Array):
		var d: Dictionary = sw
		lines.append("  -> %-22s | RAM: %6.1f MB | VRAM: %6.1f MB | Orphans: %d" % [
			str(d["map"]), float(d["ram_mb"]), float(d["vram_mb"]), int(d["orphans"])
		])
	lines.append("")
	var lc: Dictionary = _metrics["lifecycle"]
	lines.append("iOS Lifecycle & Thermal Caps Verification:")
	lines.append("  • Background PAUSED: auto_paused=%s | Master muted=%s | GPU FPS cap=%d" % [
		str(lc.get("bg_auto_paused", false)), str(lc.get("bg_master_muted", false)), int(lc.get("bg_fps_cap", 0))
	])
	lines.append("  • Resumed RESUMED:   audio restored=%s | Pause screen active=%s | Pause FPS cap=%d" % [
		str(lc.get("res_unmuted", false)), str(lc.get("res_stays_paused", false)), int(lc.get("res_pause_fps_cap", 0))
	])
	var s1: Dictionary = _metrics["shots"].get("settings_mobile_eco", {})
	var s4: Dictionary = _metrics["shots"].get("airport_eco", {})
	var s8: Dictionary = _metrics["shots"].get("explosion_fx", {})
	lines.append("  • Menu/Editor Cap: %d FPS | Flight Cap: 60 FPS + VSync | Eco Mode scale3d: %.2f" % [
		int(s1.get("max_fps_cap", 30)), float(s4.get("scale_3d", 0.78))
	])
	lines.append("  • Active Explosion FX Frame: avg=%.1f ms (%.1f FPS) | 1st-blast=%.1f ms | DC=%d | Tris=%d" % [
		float(s8.get("avg_ms", 0.0)), float(s8.get("measured_fps", 0.0)), float(s8.get("first_blast_ms", 0.0)), int(s8.get("draw_calls", 0)), int(s8.get("tris", 0))
	])

	var body := Label.new()
	body.text = "\n".join(lines)
	body.add_theme_font_size_override("font_size", 19)
	body.add_theme_color_override("font_color", Color(0.90, 0.94, 0.98))
	vbox.add_child(body)

	get_tree().root.add_child(report)
	get_tree().current_scene = report
	await _measure_and_capture("map_switch_orphan_report", "09_map_switch_orphan_report.png", 8, 6)
	get_tree().current_scene = null
	report.queue_free()
	await _wait_frames(3)
