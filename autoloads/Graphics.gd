extends Node


const QualityManagerScript = preload("res://scripts/util/quality_manager.gd")

signal quality_changed(level: int)
signal eco_mode_changed(enabled: bool)
signal power_state_changed(state: int)
signal shadows_updated
signal fisheye_mode_changed
signal fisheye_resolution_changed
signal fisheye_msaa_changed
signal fpv_video_mode_changed(mode: int)
signal perf_overlay_changed(enabled: bool)


enum QualityPreset {LOW, MEDIUM, HIGH}
enum PcProfile {PERFORMANCE, BALANCED, HIGH, ULTRA, CUSTOM}
const PC_PROFILE_IDS := ["performance", "balanced", "high", "ultra", "custom"]
enum PowerState {FLIGHT, MENU, PAUSE, HUD_EDITOR, BACKGROUND}
enum FpvVideoMode {ANALOG_58, DIGITAL_O3, THERMAL_WHITE_HOT, THERMAL_BLACK_HOT}
enum WindowMode {FULLSCREEN, FULLSCREEN_WINDOW, WINDOW, BORDERLESS_WINDOW}
enum GameMSAA {OFF, X2, X4, X8, X16}
enum GameAF {OFF, X2, X4, X8, X16}
enum Shadows {OFF, LOW, MEDIUM, HIGH, ULTRA}
enum FisheyeMode {OFF, FULL, FAST}
enum FisheyeResolution {FISHEYE_2160P, FISHEYE_1440P, FISHEYE_1080P,
		FISHEYE_720P, FISHEYE_480P, FISHEYE_240P}
enum FisheyeMSAA {OFF, X2, X4, X8, X16, SAME_AS_GAME}


var graphics_settings_path := "%s/Graphics.cfg" % Global.config_dir

var graphics_settings := {"quality": QualityPreset.LOW,
		"window_mode": WindowMode.FULLSCREEN,
		"defaults_version": 15,
		"resolution": "100",
		"msaa": GameMSAA.OFF,
		"af": GameAF.X2,
		"shadows": Shadows.LOW,
		"fisheye_mode": FisheyeMode.OFF,
		"fisheye_resolution": FisheyeResolution.FISHEYE_720P,
		"fisheye_msaa": FisheyeMSAA.OFF,
		"vsync": true,
		"fps_limit": 60,
		"eco_mode": false,
		"fpv_video_mode": FpvVideoMode.DIGITAL_O3,
		"pc_profile": "balanced",
		"pc_profile_manual": false,
		"display_screen": -1,
		"window_resolution": "",
		"ui_scale": 1.0,
		"dynamic_resolution": false,
		"upscaling_mode": "bilinear",
		"aa_mode": "off",
		"texture_quality": 2,
		"shadow_distance": 0.0,
		"view_distance": 1.0,
		"lod_detail": 0.0,
		"vegetation_density": 1.0,
		"grass_quality": 2,
		"water_quality": 2,
		"reflections": 1,
		"ssao": false,
		"ssil": false,
		"fog": true,
		"volumetric_fog": false,
		"glow": false,
		"particles": 1,
		"motion_blur": 0.0,
		"fpv_optics": true,
		"perf_overlay": false}
var fisheye_resolution := 720
## Active FPV downlink look. Kept in Graphics so every level and the pause
## menu agree on it, and so the composite shader can be switched live.
var fpv_video_mode: int = FpvVideoMode.DIGITAL_O3
## FPV downlink effects are opt-in: the clean camera is the default for new
## pilots and every fresh session.
var fpv_effects_enabled := false
var debug_metrics_overlay := false

var _power_state: int = PowerState.MENU
var _pre_bg_power_state: int = PowerState.MENU
var _saved_flight_scale: float = -1.0
var _app_backgrounded := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("QA_MOBILE_SESSION") == "1" and (OS.has_feature("ios") or OS.get_environment("QA_SIMULATE_IOS") == "1"):
		add_child(preload("res://scripts/util/mobile_session_log.gd").new())
	var tree := get_tree()
	if tree != null and not tree.node_added.is_connected(_on_tree_node_added):
		tree.node_added.connect(_on_tree_node_added)
	if tree != null and tree.current_scene != null:
		call_deferred("_apply_runtime", tree.current_scene)


func _on_tree_node_added(node: Node) -> void:
	if node == null or not is_inside_tree():
		return
	var tree := get_tree()
	if tree != null and node == tree.current_scene:
		call_deferred("_apply_runtime", node)


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null and tree.node_added.is_connected(_on_tree_node_added):
		tree.node_added.disconnect(_on_tree_node_added)


func _is_weak_gpu() -> bool:
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	return adapter.contains("intel") and (adapter.contains("uhd") or adapter.contains("hd graphics"))


## Older Intel HD (not UHD) starts on LOW; UHD can run MEDIUM at 0.8 scale
## with real shadows and still hold 60+ FPS at 720p.
func _is_very_weak_gpu() -> bool:
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	return adapter.contains("intel") and adapter.contains("hd graphics") \
			and not adapter.contains("uhd")


func _is_dedicated_gpu() -> bool:
	if _is_mobile_platform():
		return false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	return adapter.contains("nvidia") or adapter.contains("geforce") \
			or adapter.contains("rtx") or adapter.contains("gtx") \
			or adapter.contains("quadro") or adapter.contains("radeon rx") \
			or adapter.contains("intel(r) arc") or adapter.contains("apple m")


func _is_high_end_gpu() -> bool:
	if not _is_dedicated_gpu():
		return false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	for tok in ["rtx 307", "rtx 308", "rtx 309", "rtx 40", "rtx 50", "rx 68", "rx 69", "rx 78", "rx 79", "rx 90", "apple m3", "apple m4"]:
		if adapter.contains(tok):
			return true
	return false


func _is_modern_igpu() -> bool:
	if _is_mobile_platform() or _is_dedicated_gpu():
		return false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	return adapter.contains("iris") or adapter.contains("radeon(tm) 780m") \
			or adapter.contains("radeon(tm) 680m") or adapter.contains("radeon(tm) 890m") \
			or adapter.contains("vega") or adapter.contains("arc(tm) graphics")


func recommended_pc_profile() -> String:
	if _is_high_end_gpu():
		return "ultra"
	if _is_dedicated_gpu():
		return "high"
	if _is_modern_igpu():
		return "balanced"
	return "performance"


func _pc_profile_defaults(profile_id: String) -> Dictionary:
	var pid := profile_id.strip_edges().to_lower()
	var is_igpu := not _is_dedicated_gpu() and not _is_mobile_platform()
	match pid:
		"performance":
			return {
				"pc_profile": "performance",
				"quality": QualityPreset.LOW,
				"resolution": "75",
				"dynamic_resolution": true,
				"upscaling_mode": "bilinear",
				"aa_mode": "off",
				"msaa": GameMSAA.OFF,
				"af": GameAF.X4,
				"shadows": Shadows.LOW,
				"texture_quality": 1,
				"shadow_distance": 75.0,
				"view_distance": 0.85,
				"lod_detail": 1.65,
				"vegetation_density": 0.72,
				"grass_quality": 1,
				"water_quality": 0,
				"reflections": 1,
				"ssao": false,
				"ssil": false,
				"fog": true,
				"volumetric_fog": false,
				"glow": false,
				"particles": 0,
				"motion_blur": 0.0,
				"fpv_optics": false,
			}
		"balanced":
			return {
				"pc_profile": "balanced",
				"quality": QualityPreset.MEDIUM,
				"resolution": "85" if is_igpu else "90",
				"dynamic_resolution": is_igpu,
				"upscaling_mode": "bilinear" if is_igpu else "fsr1",
				"aa_mode": "fxaa",
				"msaa": GameMSAA.OFF,
				"af": GameAF.X4 if is_igpu else GameAF.X8,
				"shadows": Shadows.MEDIUM,
				"texture_quality": 2,
				"shadow_distance": 120.0 if is_igpu else 160.0,
				"view_distance": 1.0,
				"lod_detail": 1.15 if is_igpu else 0.95,
				"vegetation_density": 0.90 if is_igpu else 1.0,
				"grass_quality": 2,
				"water_quality": 1 if is_igpu else 2,
				"reflections": 1 if is_igpu else 2,
				"ssao": not is_igpu,
				"ssil": false,
				"fog": true,
				"volumetric_fog": false,
				"glow": not is_igpu,
				"particles": 1,
				"motion_blur": 0.0,
				"fpv_optics": true,
			}
		"high":
			return {
				"pc_profile": "high",
				"quality": QualityPreset.HIGH,
				"resolution": "100",
				"dynamic_resolution": false,
				"upscaling_mode": "fsr1",
				"aa_mode": "fxaa",
				"msaa": GameMSAA.OFF,
				"af": GameAF.X8,
				"shadows": Shadows.HIGH,
				"texture_quality": 2,
				"shadow_distance": 220.0,
				"view_distance": 1.1,
				"lod_detail": 0.75,
				"vegetation_density": 1.05,
				"grass_quality": 3,
				"water_quality": 2,
				"reflections": 2,
				"ssao": true,
				"ssil": false,
				"fog": true,
				"volumetric_fog": false,
				"glow": true,
				"particles": 2,
				"motion_blur": 0.0,
				"fpv_optics": true,
			}
		"ultra":
			return {
				"pc_profile": "ultra",
				"quality": QualityPreset.HIGH,
				"resolution": "100",
				"dynamic_resolution": false,
				"upscaling_mode": "fsr1",
				"aa_mode": "msaa_2x",
				"msaa": GameMSAA.X2,
				"af": GameAF.X16,
				"shadows": Shadows.ULTRA,
				"texture_quality": 3,
				"shadow_distance": 300.0,
				"view_distance": 1.25,
				"lod_detail": 0.55,
				"vegetation_density": 1.15,
				"grass_quality": 3,
				"water_quality": 2,
				"reflections": 2,
				"ssao": true,
				"ssil": true,
				"fog": true,
				"volumetric_fog": true,
				"glow": true,
				"particles": 2,
				"motion_blur": 0.0,
				"fpv_optics": true,
			}
		_:
			return {"pc_profile": "custom"}


func get_pc_profile_defaults(profile_id: String) -> Dictionary:
	return _pc_profile_defaults(profile_id)


func apply_pc_profile(profile_id: String, mark_manual: bool = true, apply_now: bool = true) -> void:
	var pid := profile_id.strip_edges().to_lower()
	if not (pid in PC_PROFILE_IDS):
		pid = recommended_pc_profile()
	if pid != "custom":
		var vals := _pc_profile_defaults(pid)
		for k in vals.keys():
			graphics_settings[k] = vals[k]
	else:
		graphics_settings["pc_profile"] = "custom"
	if mark_manual:
		graphics_settings["pc_profile_manual"] = true
	if apply_now:
		update_msaa()
		update_af()
		update_shadows()
		update_vsync()
		update_fps_limit()
		update_quality()


func _is_mobile_platform() -> bool:
	return OS.get_name() == "iOS" or OS.get_name() == "Android" \
			or OS.has_feature("ios") or OS.has_feature("android") \
			or OS.has_feature("mobile") or OS.has_environment("MOBILE_UI")


func _mobile_refresh_cap(requested: int) -> int:
	if not _is_mobile_platform() and not is_eco_mode():
		return requested
	var refresh := DisplayServer.screen_get_refresh_rate()
	if refresh < 30.0:
		refresh = 60.0
	# Hard-cap flight on iOS/mobile (even 120 Hz ProMotion panels) and Eco mode to 60 FPS
	# to prevent sustained thermal throttling.
	var thermal_cap := mini(60, int(round(refresh)))
	if requested <= 0:
		return thermal_cap
	return mini(requested, thermal_cap)


func is_eco_mode() -> bool:
	return bool(graphics_settings.get("eco_mode", false)) or OS.get_environment("DRONE_ECO_MODE") == "1"


func get_power_state() -> int:
	return _power_state


func _is_flight_scene(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if node.has_method("get_customizable_hud_elements") or node.has_method("_spawn_combat_mission"):
		return true
	var sp := String(node.scene_file_path)
	return sp.contains("sceneries/") or sp.contains("maps/")


func set_power_state(state: int) -> void:
	var prev_state := _power_state
	_power_state = state
	var headless := DisplayServer.get_name() == "headless"
	var vp := get_viewport()
	match state:
		PowerState.FLIGHT:
			OS.low_processor_usage_mode = false
			if not headless:
				RenderingServer.render_loop_enabled = true
			update_vsync()
			update_fps_limit()
			var restore_scale := _saved_flight_scale
			_saved_flight_scale = -1.0
			if vp != null:
				if restore_scale > 0.24:
					if absf(vp.scaling_3d_scale - restore_scale) > 0.002:
						vp.scaling_3d_scale = restore_scale
					var cur_sc := get_tree().current_scene if get_tree() != null else null
					var gov := cur_sc.get_node_or_null("PerformanceGovernor") if cur_sc != null else null
					if gov != null and gov.has_method("notify_resume_from_pause"):
						gov.call("notify_resume_from_pause", restore_scale)
				elif prev_state == PowerState.MENU or prev_state == PowerState.BACKGROUND:
					QualityManagerScript.apply_viewport(vp)
		PowerState.MENU:
			var eco_menu := is_eco_mode()
			OS.low_processor_usage_mode = eco_menu
			if eco_menu:
				OS.low_processor_usage_mode_sleep_usec = 33333
			if not headless:
				RenderingServer.render_loop_enabled = true
			update_fps_limit()
			_saved_flight_scale = -1.0
		PowerState.PAUSE:
			var throttle_pause := _is_mobile_platform() or is_eco_mode()
			OS.low_processor_usage_mode = throttle_pause
			if throttle_pause:
				OS.low_processor_usage_mode_sleep_usec = 33333
				Engine.max_fps = 30
			else:
				update_fps_limit()
			if not headless:
				RenderingServer.render_loop_enabled = true
			if vp != null:
				if _saved_flight_scale < 0.0:
					_saved_flight_scale = vp.scaling_3d_scale
				if throttle_pause:
					vp.scaling_3d_scale = minf(vp.scaling_3d_scale, 0.55)
		PowerState.HUD_EDITOR:
			var eco_hud := is_eco_mode()
			OS.low_processor_usage_mode = eco_hud
			if eco_hud:
				OS.low_processor_usage_mode_sleep_usec = 33333
				Engine.max_fps = 30
			else:
				update_fps_limit()
			if not headless:
				RenderingServer.render_loop_enabled = true
			if vp != null:
				if _saved_flight_scale < 0.0:
					_saved_flight_scale = vp.scaling_3d_scale
				if _is_mobile_platform() or eco_hud:
					vp.scaling_3d_scale = minf(vp.scaling_3d_scale, 0.60 if eco_hud else 0.80)
		PowerState.BACKGROUND:
			OS.low_processor_usage_mode = true
			OS.low_processor_usage_mode_sleep_usec = 100000
			Engine.max_fps = 5
			if not headless and _is_mobile_platform():
				RenderingServer.render_loop_enabled = false
	if prev_state != state:
		emit_signal("power_state_changed", state)


func on_app_backgrounded(is_paused_notif: bool = true) -> void:
	if _app_backgrounded:
		return
	_app_backgrounded = true
	_pre_bg_power_state = _power_state
	set_power_state(PowerState.BACKGROUND)
	if not is_paused_notif and DisplayServer.get_name() != "headless":
		RenderingServer.render_loop_enabled = true


func on_app_resumed() -> void:
	if not _app_backgrounded:
		return
	_app_backgrounded = false
	if DisplayServer.get_name() != "headless":
		RenderingServer.render_loop_enabled = true
	var tree := get_tree()
	var cur := tree.current_scene if tree != null else null
	if _is_flight_scene(cur):
		if tree != null and tree.paused:
			set_power_state(PowerState.PAUSE)
		else:
			set_power_state(PowerState.FLIGHT)
	elif _pre_bg_power_state != PowerState.BACKGROUND:
		set_power_state(_pre_bg_power_state)
	else:
		set_power_state(PowerState.MENU)


func apply_all_desktop_settings() -> void:
	update_window_mode()
	update_ui_scale()
	update_msaa()
	update_af()
	update_shadows()
	update_vsync()
	update_fps_limit()
	update_quality()
	update_resolution()
	emit_signal("perf_overlay_changed", bool(graphics_settings.get("perf_overlay", false)))


func _is_true_mobile_or_qa_pause() -> bool:
	return OS.has_feature("ios") or OS.get_name() == "iOS" \
			or OS.has_feature("mobile") or OS.get_environment("QA_TEST_IOS_PAUSE") == "1"


func _notification(what: int) -> void:
	if _is_true_mobile_or_qa_pause():
		if what == NOTIFICATION_APPLICATION_PAUSED:
			on_app_backgrounded(true)
		elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			on_app_backgrounded(false)
		elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
			on_app_resumed()
		return
	# Desktop Windows: throttle gently ONLY when the window is truly minimized;
	# ordinary Alt+Tab / multi-monitor focus loss keeps full rendering active.
	if DisplayServer.get_name() == "headless":
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		var win := get_window()
		if win != null and win.mode == Window.MODE_MINIMIZED:
			on_app_backgrounded(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _app_backgrounded:
		on_app_resumed()


func load_graphics_settings() -> String:
	graphics_settings_path = "%s/Graphics.cfg" % Global.config_dir
	var config := ConfigFile.new()
	var text := ""
	var err := config.load(graphics_settings_path)
	if err == OK:
		var has_quality := config.has_section_key("graphics", "quality")
		for key in graphics_settings.keys():
			if config.has_section_key("graphics", key):
				graphics_settings[key] = config.get_value("graphics", key)
		if not has_quality:
			graphics_settings["quality"] = QualityPreset.LOW
			graphics_settings["msaa"] = GameMSAA.OFF
			graphics_settings["af"] = GameAF.X2
			graphics_settings["shadows"] = Shadows.LOW
			graphics_settings["fisheye_mode"] = FisheyeMode.OFF
			graphics_settings["vsync"] = true
			graphics_settings["fps_limit"] = 60
			graphics_settings["eco_mode"] = false
			save_graphics_settings()
		# Version 3 defaults: fullscreen, native resolution, 60 FPS cap.
		var defaults_version: int = int(config.get_value("graphics", "defaults_version", 0))
		if defaults_version < 3:
			graphics_settings["window_mode"] = WindowMode.FULLSCREEN
			graphics_settings["resolution"] = "100"
			graphics_settings["msaa"] = GameMSAA.OFF
			graphics_settings["af"] = GameAF.X2
			graphics_settings["shadows"] = Shadows.LOW
			graphics_settings["fisheye_mode"] = FisheyeMode.OFF
			graphics_settings["fisheye_msaa"] = FisheyeMSAA.OFF
			graphics_settings["fpv_video_mode"] = FpvVideoMode.DIGITAL_O3
			graphics_settings["vsync"] = false
			graphics_settings["fps_limit"] = 60
		# Version 6: the seven-preset list collapsed to LOW / MEDIUM / HIGH.
		# Old UFDS (3) maps to HIGH; the 120/SMOOTH/LOWSPEC profiles map to LOW.
		if defaults_version < 6:
			var q := int(graphics_settings.get("quality", QualityPreset.LOW))
			if q > QualityPreset.HIGH:
				q = QualityPreset.HIGH if q == 3 else QualityPreset.LOW
			graphics_settings["quality"] = q
			if _is_weak_gpu() and q == QualityPreset.HIGH:
				graphics_settings["quality"] = QualityPreset.LOW
				graphics_settings["msaa"] = GameMSAA.OFF
				graphics_settings["fps_limit"] = 60
			graphics_settings["defaults_version"] = 6
			save_graphics_settings()
		# v7: cap mobile rendering to the physical display refresh.
		if _is_mobile_platform() and defaults_version < 7:
			graphics_settings["fps_limit"] = _mobile_refresh_cap(
					int(graphics_settings.get("fps_limit", 60)))
			graphics_settings["defaults_version"] = 7
			save_graphics_settings()
		# v8: Low quality is the new global default preset across desktop & mobile
		# to minimize CPU/GPU frame load unless the user switches presets afterward.
		if defaults_version < 8:
			graphics_settings["quality"] = QualityPreset.LOW
			graphics_settings["msaa"] = GameMSAA.OFF
			graphics_settings["af"] = GameAF.X2
			graphics_settings["shadows"] = Shadows.LOW
			graphics_settings["defaults_version"] = 8
			save_graphics_settings()
		# v11: Desktop dedicated GPUs default to HIGH, Intel UHD/Iris to MEDIUM,
		# very weak Intel HD and mobile to LOW. Simulated MOBILE_UI runs on desktop
		# must not overwrite the saved desktop Graphics.cfg preset.
		if defaults_version < 11:
			var sim_mobile := OS.has_environment("MOBILE_UI") and not (OS.get_name() == "iOS" or OS.has_feature("mobile"))
			if _is_dedicated_gpu() and not _is_mobile_platform():
				graphics_settings["quality"] = QualityPreset.HIGH
				graphics_settings["af"] = GameAF.X8
				graphics_settings["shadows"] = Shadows.HIGH
				graphics_settings["msaa"] = GameMSAA.OFF
			elif not _is_mobile_platform() and not _is_very_weak_gpu():
				graphics_settings["quality"] = QualityPreset.MEDIUM
				graphics_settings["af"] = GameAF.X4
				graphics_settings["shadows"] = Shadows.MEDIUM
				graphics_settings["msaa"] = GameMSAA.OFF
			else:
				graphics_settings["quality"] = QualityPreset.LOW
				graphics_settings["af"] = GameAF.X2
				graphics_settings["shadows"] = Shadows.LOW
				graphics_settings["msaa"] = GameMSAA.OFF
			graphics_settings["fps_limit"] = _mobile_refresh_cap(60) if _is_mobile_platform() else 60
			if not sim_mobile:
				graphics_settings["defaults_version"] = 11
				save_graphics_settings()
		# v12: Hard 60 FPS cap + VSync ON for smooth anti-thermal frame pacing + eco_mode field.
		if defaults_version < 12:
			var sim_mobile12 := OS.has_environment("MOBILE_UI") and not (OS.get_name() == "iOS" or OS.has_feature("mobile"))
			graphics_settings["vsync"] = true
			graphics_settings["fps_limit"] = _mobile_refresh_cap(60) if _is_mobile_platform() else 60
			graphics_settings["eco_mode"] = bool(graphics_settings.get("eco_mode", false))
			if not sim_mobile12:
				graphics_settings["defaults_version"] = 12
				save_graphics_settings()
		# v13: Apple Silicon Metal (iOS) defaults to MEDIUM PC-level preset with AF X8,
		# 2048 soft shadows, HDR glow, and adaptive 60 FPS 3D scaling.
		if defaults_version < 13:
			var sim_mobile13 := OS.has_environment("MOBILE_UI") and not (OS.get_name() == "iOS" or OS.has_feature("mobile"))
			if _is_mobile_platform() and not sim_mobile13:
				graphics_settings["quality"] = QualityPreset.MEDIUM
				graphics_settings["af"] = GameAF.X8
				graphics_settings["shadows"] = Shadows.MEDIUM
			if not sim_mobile13:
				graphics_settings["defaults_version"] = 13
				save_graphics_settings()
		# v14 (Godot 4.8 mobile renderer): ensure iOS never stays stuck on a saved
		# pre-4.8 HIGH preset ([ВИС] -> 10-18 FPS) and align mobile shadows/AF to
		# the 1024 atlas + AF X4 budget.
		if defaults_version < 14:
			var sim_mobile14 := OS.has_environment("MOBILE_UI") and not (
					OS.get_name() in ["iOS", "Android"] or OS.has_feature("ios") or OS.has_feature("mobile"))
			if _is_mobile_platform() and not sim_mobile14:
				if int(graphics_settings.get("quality", QualityPreset.MEDIUM)) >= QualityPreset.HIGH:
					graphics_settings["quality"] = QualityPreset.MEDIUM
				graphics_settings["msaa"] = GameMSAA.OFF
				graphics_settings["af"] = GameAF.X4 if int(graphics_settings.get("quality", QualityPreset.MEDIUM)) >= QualityPreset.MEDIUM else GameAF.X2
				graphics_settings["shadows"] = Shadows.LOW
				graphics_settings["fps_limit"] = _mobile_refresh_cap(60)
			if not sim_mobile14:
				graphics_settings["defaults_version"] = 14
				save_graphics_settings()
		# v15 (Windows PC Edition profiles): seed extended desktop profile keys
		# from saved legacy quality preset without overwriting manual choices or mobile configs.
		if defaults_version < 15:
			var sim_mobile15 := OS.has_environment("MOBILE_UI") and not (
					OS.get_name() in ["iOS", "Android"] or OS.has_feature("ios") or OS.has_feature("mobile"))
			if not _is_mobile_platform() and not sim_mobile15:
				if not config.has_section_key("graphics", "pc_profile"):
					var legacy_q := clampi(int(graphics_settings.get("quality", QualityPreset.MEDIUM)), 0, QualityPreset.HIGH)
					var mapped := "performance" if legacy_q == QualityPreset.LOW else ("high" if legacy_q == QualityPreset.HIGH else "balanced")
					if not bool(graphics_settings.get("pc_profile_manual", false)) and _is_weak_gpu():
						mapped = recommended_pc_profile()
					var prev_vsync := bool(graphics_settings.get("vsync", true))
					var prev_fps := int(graphics_settings.get("fps_limit", 60))
					var prev_res := str(graphics_settings.get("resolution", "100"))
					apply_pc_profile(mapped, false, false)
					graphics_settings["vsync"] = prev_vsync
					graphics_settings["fps_limit"] = prev_fps
					if prev_res != "100":
						graphics_settings["resolution"] = prev_res
				graphics_settings["defaults_version"] = 15
				save_graphics_settings()
		update_window_mode()
		update_ui_scale()
		update_msaa()
		update_af()
		update_shadows()
		update_fisheye_mode()
		update_fisheye_resolution()
		update_fisheye_msaa()
		update_vsync()
		update_fps_limit()
		update_quality()
		update_resolution()
		update_fpv_video_mode()
	elif err == ERR_PARSE_ERROR:
		Global.log_error(err, "Parse error while loading graphics configuration file.")
		text = "Failed to read graphics configuration file."
		text = "%s\nThe default settings will be loaded." % text
	elif err != ERR_FILE_NOT_FOUND:
		Global.log_error(err, "Could not open graphics config file.")
		text = "Could not open graphics configuration file."
		text = "%s\nThe defaut settings will be loaded." % err
	else:
		# Fresh install: Desktop uses hardware-recommended PC profile; iOS Metal starts MEDIUM.
		var sim_mobile := OS.has_environment("MOBILE_UI") and not (
				OS.get_name() in ["iOS", "Android"] or OS.has_feature("ios") or OS.has_feature("mobile"))
		graphics_settings["defaults_version"] = 15
		if _is_mobile_platform():
			var mid_tier := not _is_very_weak_gpu()
			graphics_settings["quality"] = QualityPreset.MEDIUM if mid_tier else QualityPreset.LOW
			graphics_settings["msaa"] = GameMSAA.OFF
			graphics_settings["af"] = GameAF.X4 if mid_tier else GameAF.X2
			graphics_settings["shadows"] = Shadows.LOW
			graphics_settings["vsync"] = true
			graphics_settings["fps_limit"] = _mobile_refresh_cap(60)
			graphics_settings["eco_mode"] = false
		else:
			apply_pc_profile(recommended_pc_profile(), false, false)
			graphics_settings["vsync"] = true
			graphics_settings["fps_limit"] = 60
			graphics_settings["eco_mode"] = false
		update_ui_scale()
		update_msaa()
		update_af()
		update_shadows()
		update_vsync()
		update_fps_limit()
		update_quality()
		if not sim_mobile:
			save_graphics_settings()
	return text


func save_graphics_settings() -> void:
	graphics_settings_path = "%s/Graphics.cfg" % Global.config_dir
	if not DirAccess.dir_exists_absolute(Global.config_dir):
		DirAccess.make_dir_recursive_absolute(Global.config_dir)
	var config := ConfigFile.new()
	var err := config.load(graphics_settings_path)
	if err == OK or err == ERR_FILE_NOT_FOUND or err == ERR_PARSE_ERROR:
		for key in graphics_settings.keys():
			config.set_value("graphics", key, graphics_settings[key])
		err = config.save(graphics_settings_path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		Global.log_error(err, "Error while saving graphics settings.")


func update_window_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	if win == null:
		return
	var req_screen := int(graphics_settings.get("display_screen", -1))
	var screen_cnt := DisplayServer.get_screen_count()
	if req_screen >= 0 and req_screen < screen_cnt and win.current_screen != req_screen:
		win.current_screen = req_screen
	var cur_screen := win.current_screen
	var screen_sz := DisplayServer.screen_get_size(cur_screen)
	var mode: int = int(graphics_settings.get("window_mode", WindowMode.FULLSCREEN))
	var target_res := _parse_window_resolution(str(graphics_settings.get("window_resolution", "")))
	if mode == WindowMode.FULLSCREEN:
		win.borderless = false
		win.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		win.size = target_res if (target_res.x >= 640 and target_res.y >= 360) else screen_sz
		win.unresizable = false
	elif mode == WindowMode.FULLSCREEN_WINDOW or mode == WindowMode.BORDERLESS_WINDOW:
		win.mode = Window.MODE_WINDOWED
		win.borderless = true
		win.unresizable = false
		if mode == WindowMode.FULLSCREEN_WINDOW or target_res.x < 640:
			win.position = DisplayServer.screen_get_position(cur_screen)
			win.size = screen_sz
		else:
			var clamped := Vector2i(mini(target_res.x, screen_sz.x), mini(target_res.y, screen_sz.y))
			win.size = clamped
			win.move_to_center()
	else:
		win.mode = Window.MODE_WINDOWED
		win.borderless = false
		win.unresizable = false
		if target_res.x >= 640 and target_res.y >= 360:
			var clamped := Vector2i(mini(target_res.x, screen_sz.x), mini(target_res.y, screen_sz.y))
			win.size = clamped
			win.move_to_center()
		elif win.size.x > screen_sz.x or win.size.y > screen_sz.y:
			win.size = screen_sz


func _parse_window_resolution(raw: String) -> Vector2i:
	var s := raw.strip_edges().to_lower()
	if not s.contains("x"):
		return Vector2i.ZERO
	var parts := s.split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


func update_ui_scale() -> void:
	if _is_mobile_platform() or DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	if win == null:
		return
	var sc := clampf(float(graphics_settings.get("ui_scale", 1.0)), 0.85, 1.25)
	win.content_scale_factor = sc


func update_resolution() -> void:
	var resolution_multiplier := clampf(float(graphics_settings.get("resolution", "100")) / 100.0, 0.5, 1.0)
	if not _is_mobile_platform():
		var vp := get_viewport()
		if vp != null and DisplayServer.get_name() != "headless":
			QualityManagerScript.apply_viewport(vp)
		return
	var screen_resolution := DisplayServer.screen_get_size()
	var mode: int = graphics_settings["window_mode"]
	if mode == WindowMode.FULLSCREEN or mode == WindowMode.FULLSCREEN_WINDOW:
		get_window().size = DisplayServer.screen_get_size()
	else:
		get_window().size = screen_resolution * resolution_multiplier
		get_window().move_to_center()
	get_viewport().size = screen_resolution * resolution_multiplier


func update_msaa() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var max_level := 0 if (_is_mobile_platform() or is_eco_mode()) else 2
	var level := clampi(int(graphics_settings.get("msaa", 0)), 0, max_level)
	if not _is_mobile_platform() and not is_eco_mode():
		var aa := str(graphics_settings.get("aa_mode", "off")).to_lower()
		match aa:
			"msaa_2x":
				level = 1
			"msaa_4x":
				level = 2
			"off", "fxaa":
				level = 0
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if (aa == "fxaa" and not OS.has_environment("QA_NO_FXAA")) \
				else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.msaa_3d = level as Viewport.MSAA
	vp.msaa_2d = Viewport.MSAA_DISABLED
	if graphics_settings["fisheye_msaa"] == FisheyeMSAA.SAME_AS_GAME:
		update_fisheye_msaa()


func update_af() -> void:
	ProjectSettings.set_setting("rendering/quality/filters/anisotropic_filter_level", \
			int(pow(2, graphics_settings["af"])))


func update_shadows(viewport: Viewport = null) -> void:
	if not viewport:
		viewport = get_viewport()
	# Positional shadows are the spot/omni shadows inside the hero halls and
	# around fires, not the sun.  A 4096 atlas was overkill there: the hall has
	# at most five shadow-casting spots, and at 1024/2048 they still get a
	# quadrant each.  Halving the atlas saves bandwidth on the UHD target and
	# makes the soft shadows slightly softer, which reads naturally indoors.
	match graphics_settings["shadows"]:
		Shadows.OFF:
			viewport.positional_shadow_atlas_size = 1024
			viewport.positional_shadow_atlas_quad_0 = 0
			viewport.positional_shadow_atlas_quad_1 = 0
			viewport.positional_shadow_atlas_quad_2 = 0
			viewport.positional_shadow_atlas_quad_3 = 0
		Shadows.LOW:
			viewport.positional_shadow_atlas_size = 1024
			viewport.positional_shadow_atlas_quad_0 = 1
			viewport.positional_shadow_atlas_quad_1 = 2
			viewport.positional_shadow_atlas_quad_2 = 3
			viewport.positional_shadow_atlas_quad_3 = 4
		Shadows.MEDIUM:
			viewport.positional_shadow_atlas_size = 2048
			viewport.positional_shadow_atlas_quad_0 = 2
			viewport.positional_shadow_atlas_quad_1 = 3
			viewport.positional_shadow_atlas_quad_2 = 4
			viewport.positional_shadow_atlas_quad_3 = 5
		Shadows.HIGH:
			viewport.positional_shadow_atlas_size = 2048
			viewport.positional_shadow_atlas_quad_0 = 3
			viewport.positional_shadow_atlas_quad_1 = 4
			viewport.positional_shadow_atlas_quad_2 = 5
			viewport.positional_shadow_atlas_quad_3 = 6
		Shadows.ULTRA:
			viewport.positional_shadow_atlas_size = 4096
			viewport.positional_shadow_atlas_quad_0 = 3
			viewport.positional_shadow_atlas_quad_1 = 4
			viewport.positional_shadow_atlas_quad_2 = 5
			viewport.positional_shadow_atlas_quad_3 = 6
	if _is_mobile_platform():
		viewport.positional_shadow_atlas_size = mini(viewport.positional_shadow_atlas_size, 1024)
	emit_signal("shadows_updated")


func update_fisheye_mode() -> void:
	emit_signal("fisheye_mode_changed")


func update_fisheye_resolution(resolution_string: String = "") -> void:
	var new_resolution: int
	match resolution_string:
		"2160p":
			new_resolution = FisheyeResolution.FISHEYE_2160P
		"1440p":
			new_resolution = FisheyeResolution.FISHEYE_1440P
		"1080p":
			new_resolution = FisheyeResolution.FISHEYE_1080P
		"720p":
			new_resolution = FisheyeResolution.FISHEYE_720P
		"480p":
			new_resolution = FisheyeResolution.FISHEYE_480P
		"240p":
			new_resolution = FisheyeResolution.FISHEYE_240P
		"":
			new_resolution = graphics_settings["fisheye_resolution"]
	graphics_settings["fisheye_resolution"] = new_resolution
	match graphics_settings["fisheye_resolution"]:
		FisheyeResolution.FISHEYE_2160P:
			fisheye_resolution = 2160
		FisheyeResolution.FISHEYE_1440P:
			fisheye_resolution = 1440
		FisheyeResolution.FISHEYE_1080P:
			fisheye_resolution = 1080
		FisheyeResolution.FISHEYE_720P:
			fisheye_resolution = 720
		FisheyeResolution.FISHEYE_480P:
			fisheye_resolution = 480
		FisheyeResolution.FISHEYE_240P:
			fisheye_resolution = 240
	emit_signal("fisheye_resolution_changed")


func update_fisheye_msaa() -> void:
	emit_signal("fisheye_msaa_changed")


func update_vsync() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var enabled: bool = bool(graphics_settings.get("vsync", true))
	DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED)
	update_fps_limit()


func update_fps_limit() -> void:
	var limit := int(graphics_settings.get("fps_limit", 60))
	var eco := is_eco_mode()
	var mobile := _is_mobile_platform()
	if eco:
		limit = 45
	elif limit <= 0 and mobile:
		limit = 60
	if _power_state == PowerState.PAUSE and (mobile or eco):
		Engine.max_fps = 30
	elif (_power_state == PowerState.MENU or _power_state == PowerState.HUD_EDITOR) and eco:
		Engine.max_fps = 30
	elif _power_state == PowerState.BACKGROUND:
		Engine.max_fps = 5
	elif mobile or eco:
		Engine.max_fps = _mobile_refresh_cap(limit)
	else:
		# Desktop non-Eco: when VSync is ON and fps_limit matches the monitor's
		# refresh rate (within 2.5 Hz), let Vulkan hardware VSync pace VBlanks
		# directly (Engine.max_fps = 0) to eliminate beat-frequency 33 ms drops.
		var vsync_on := bool(graphics_settings.get("vsync", true))
		var refresh := DisplayServer.screen_get_refresh_rate()
		if refresh < 30.0:
			refresh = 60.0
		if limit <= 0:
			Engine.max_fps = 0
		elif vsync_on and absf(float(limit) - refresh) <= 2.5:
			Engine.max_fps = 0
		else:
			Engine.max_fps = limit


func update_quality() -> void:
	var lvl := clampi(int(graphics_settings.get("quality", QualityPreset.LOW)), 0,
			QualityPreset.HIGH)
	graphics_settings["quality"] = lvl
	var current_scene := get_tree().current_scene
	if current_scene != null:
		QualityManagerScript.apply_to_scene(current_scene, lvl)
	call_deferred("_apply_runtime", current_scene)
	emit_signal("quality_changed", lvl)


func _apply_runtime(scene: Node = null) -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	var lvl := clampi(int(graphics_settings.get("quality", QualityPreset.LOW)), 0,
			QualityPreset.HIGH)
	if vp != null and DisplayServer.get_name() != "headless":
		if vp.msaa_2d != Viewport.MSAA_DISABLED:
			vp.msaa_2d = Viewport.MSAA_DISABLED
		if _is_mobile_platform() and vp.msaa_3d != Viewport.MSAA_DISABLED:
			vp.msaa_3d = Viewport.MSAA_DISABLED
	var target_scene := scene if scene != null and is_instance_valid(scene) else get_tree().current_scene
	if target_scene != null and is_instance_valid(target_scene):
		_apply_runtime_environment(target_scene, lvl)
		if _app_backgrounded:
			set_power_state(PowerState.BACKGROUND)
		elif _is_flight_scene(target_scene):
			var tc := get_node_or_null("/root/TouchControls")
			if tc != null and tc.has_method("is_layout_editing") and bool(tc.call("is_layout_editing")):
				set_power_state(PowerState.HUD_EDITOR)
			elif get_tree().paused:
				set_power_state(PowerState.PAUSE)
			else:
				set_power_state(PowerState.FLIGHT)
		else:
			var tc2 := get_node_or_null("/root/TouchControls")
			if tc2 != null and tc2.has_method("is_layout_editing") and bool(tc2.call("is_layout_editing")):
				set_power_state(PowerState.HUD_EDITOR)
			else:
				set_power_state(PowerState.MENU)


func _apply_runtime_environment(root: Node, _lvl: int) -> void:
	var allow_volumetric := (not QualityManagerScript.is_mobile_renderer()) \
			and (not is_eco_mode()) \
			and bool(QualityManagerScript.params().get("volumetric_fog", false))
	if allow_volumetric:
		return
	var envs: Array[Environment] = []
	for n in root.find_children("*", "WorldEnvironment", true, false):
		var we := n as WorldEnvironment
		if we == null or we.environment == null:
			continue
		if we.has_meta("studio_env") or we.get_parent() is SubViewport:
			continue
		envs.append(we.environment)
	for n in root.find_children("*", "Camera3D", true, false):
		var cam := n as Camera3D
		if cam != null and cam.environment != null and not (cam.get_parent() is SubViewport):
			envs.append(cam.environment)
	var vp := root.get_viewport()
	if vp != null and vp.world_3d != null and vp.world_3d.environment != null:
		envs.append(vp.world_3d.environment)
	for env in envs:
		if env.volumetric_fog_enabled:
			env.volumetric_fog_enabled = false


func set_perf_overlay(enabled: bool, persist: bool = true) -> void:
	graphics_settings["perf_overlay"] = enabled
	emit_signal("perf_overlay_changed", enabled)
	if persist:
		save_graphics_settings()


func set_eco_mode(enabled: bool, persist: bool = true) -> void:
	graphics_settings["eco_mode"] = enabled
	if enabled:
		graphics_settings["msaa"] = GameMSAA.OFF
		graphics_settings["vsync"] = true
		graphics_settings["fps_limit"] = 45
	elif int(graphics_settings.get("fps_limit", 60)) == 45:
		graphics_settings["fps_limit"] = 60
	update_msaa()
	update_shadows()
	update_vsync()
	update_fps_limit()
	update_quality()
	emit_signal("eco_mode_changed", enabled)
	if persist:
		save_graphics_settings()


func reset_to_defaults() -> void:
	graphics_settings["defaults_version"] = 15
	graphics_settings["window_mode"] = WindowMode.FULLSCREEN
	graphics_settings["display_screen"] = -1
	graphics_settings["window_resolution"] = ""
	graphics_settings["ui_scale"] = 1.0
	graphics_settings["fisheye_mode"] = FisheyeMode.OFF
	graphics_settings["fisheye_resolution"] = FisheyeResolution.FISHEYE_720P
	graphics_settings["fisheye_msaa"] = FisheyeMSAA.OFF
	graphics_settings["vsync"] = true
	graphics_settings["fps_limit"] = _mobile_refresh_cap(60) if _is_mobile_platform() else 60
	graphics_settings["eco_mode"] = false
	graphics_settings["fpv_video_mode"] = FpvVideoMode.DIGITAL_O3
	graphics_settings["perf_overlay"] = false
	graphics_settings["pc_profile_manual"] = false
	if _is_mobile_platform():
		var mid_tier := not _is_very_weak_gpu()
		graphics_settings["quality"] = QualityPreset.MEDIUM if mid_tier else QualityPreset.LOW
		graphics_settings["resolution"] = "100"
		graphics_settings["msaa"] = GameMSAA.OFF
		graphics_settings["af"] = GameAF.X4 if mid_tier else GameAF.X2
		graphics_settings["shadows"] = Shadows.LOW
	else:
		apply_pc_profile(recommended_pc_profile(), false, false)
	update_window_mode()
	update_ui_scale()
	update_msaa()
	update_af()
	update_shadows()
	update_fisheye_mode()
	update_fisheye_resolution()
	update_fisheye_msaa()
	update_vsync()
	update_fps_limit()
	update_quality()
	update_fpv_video_mode()
	emit_signal("eco_mode_changed", false)
	emit_signal("perf_overlay_changed", false)
	save_graphics_settings()


func apply_quality_preset(level: int) -> void:
	var lvl := clampi(level, 0, QualityPreset.HIGH)
	graphics_settings["quality"] = lvl
	var eco := is_eco_mode()
	if not _is_mobile_platform():
		var mapped := "performance" if lvl == QualityPreset.LOW else ("high" if lvl == QualityPreset.HIGH else "balanced")
		apply_pc_profile(mapped, true, false)
		if eco:
			graphics_settings["msaa"] = GameMSAA.OFF
			graphics_settings["aa_mode"] = "off"
			graphics_settings["shadows"] = Shadows.LOW
			graphics_settings["fps_limit"] = 45
	else:
		match lvl:
			QualityPreset.LOW:
				graphics_settings["msaa"] = GameMSAA.OFF
				graphics_settings["af"] = GameAF.X2
				graphics_settings["shadows"] = Shadows.LOW
				graphics_settings["vsync"] = true
				graphics_settings["fps_limit"] = 45 if eco else 60
			QualityPreset.MEDIUM:
				graphics_settings["msaa"] = GameMSAA.OFF
				graphics_settings["af"] = GameAF.X2 if eco else GameAF.X4
				graphics_settings["shadows"] = Shadows.LOW
				graphics_settings["vsync"] = true
				graphics_settings["fps_limit"] = 45 if eco else 60
			QualityPreset.HIGH:
				graphics_settings["msaa"] = GameMSAA.OFF
				graphics_settings["af"] = GameAF.X2 if eco else GameAF.X4
				graphics_settings["shadows"] = Shadows.LOW if eco else Shadows.MEDIUM
				graphics_settings["vsync"] = true
				graphics_settings["fps_limit"] = 45 if eco else 60
	update_msaa()
	update_af()
	update_shadows()
	update_vsync()
	update_fps_limit()
	update_quality()


func update_fpv_video_mode() -> void:
	fpv_video_mode = clampi(int(graphics_settings.get("fpv_video_mode", FpvVideoMode.DIGITAL_O3)), 0, 3)
	graphics_settings["fpv_video_mode"] = fpv_video_mode
	emit_signal("fpv_video_mode_changed", fpv_video_mode)


func set_fpv_video_mode(mode: int) -> void:
	fpv_video_mode = clampi(mode, 0, 3)
	graphics_settings["fpv_video_mode"] = fpv_video_mode
	save_graphics_settings()
	update_fpv_video_mode()


func cycle_fpv_video_mode() -> int:
	set_fpv_video_mode((fpv_video_mode + 1) % 4)
	return fpv_video_mode


func fpv_video_mode_name(mode: int = -1) -> String:
	var m := fpv_video_mode if mode < 0 else mode
	match m:
		FpvVideoMode.DIGITAL_O3:
			return "DIGITAL HD"
		FpvVideoMode.THERMAL_WHITE_HOT:
			return "THERMAL WHITE-HOT"
		FpvVideoMode.THERMAL_BLACK_HOT:
			return "THERMAL BLACK-HOT"
		_:
			return "ANALOG 5.8 GHz"


func get_fisheye_resolution(resolution_setting: int) -> int:
	var resolution: int
	match resolution_setting:
		FisheyeResolution.FISHEYE_2160P:
			resolution = 2160
		FisheyeResolution.FISHEYE_1440P:
			resolution = 1440
		FisheyeResolution.FISHEYE_1080P:
			resolution = 1080
		FisheyeResolution.FISHEYE_720P:
			resolution = 720
		FisheyeResolution.FISHEYE_480P:
			resolution = 480
		FisheyeResolution.FISHEYE_240P:
			resolution = 240
	return resolution
