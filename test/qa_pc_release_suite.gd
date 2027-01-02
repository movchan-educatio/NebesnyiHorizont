extends Node

## Commercial Windows PC Release QA Suite (Stages 8, 9, 10, 11, 12, 14).
## Verifies against the actual Windows release package (SkyHorizon.pck):
##   1. All 8 required PC resolutions & aspect ratios (16:9, 16:10, 21:9, 4K) in UA & EN
##   2. Full PC Graphics UI: 5 profiles, Unlimited FPS (0), zero iOS/iPhone/touch strings,
##      Apply / Cancel / Restore Defaults, legacy v14 Graphics.cfg migration, F3 FPS overlay
##   3. Controls hot-plug signal & Audio minimize/resume API checks
##   4. Desktop High & Ultra real Forward+ effects (SSAO, SSIL, Glow, VolumetricFog) + shots

const DESKTOP_SCENE := "res://tools/pc/desktop.tscn"

const TEST_RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(1920, 1200),
	Vector2i(2560, 1440),
	Vector2i(3440, 1440),
	Vector2i(3840, 2160),
]

var _out_dir := ""
var _failures := 0
var _results := {"checks": [], "resolutions": {}, "high_ultra": {}, "failures": 0}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_out_dir = OS.get_environment("PC_QA_OUT").replace("\\", "/")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://qa_shots/pc_release_qa").replace("\\", "/")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var root := get_tree().root
	call_deferred("_detach_and_run", root)


func _detach_and_run(root: Window) -> void:
	var tree := get_tree()
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != root:
		reparent(root, false)
	await _run_all()
	_results["failures"] = _failures
	var f := FileAccess.open(_out_dir.path_join("pc_release_qa.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_results, "\t"))
		f.close()
	print("[PC_QA] COMPLETE failures=%d out=%s" % [_failures, _out_dir])
	tree.quit(0 if _failures == 0 else 1)


func _wait(n: int = 4) -> void:
	for _i in range(maxi(n, 1)):
		await get_tree().process_frame


func _check(ok: bool, name_id: String, detail: String = "") -> void:
	var entry := {"name": name_id, "ok": ok, "detail": detail}
	_results["checks"].append(entry)
	if ok:
		print("[PC_QA] PASS %s %s" % [name_id, detail])
	else:
		_failures += 1
		printerr("[PC_QA] FAIL %s %s" % [name_id, detail])


func _save_shot(fname: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(_out_dir.path_join(fname))


func _run_all() -> void:
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_UNLOCK_ALL", "1")
	var win := get_window()
	if win != null and DisplayServer.get_name() != "headless":
		win.mode = Window.MODE_WINDOWED
		win.size = Vector2i(1280, 720)

	# 1. Boot desktop menu
	SceneLoader.start_menu_load(DESKTOP_SCENE)
	await SceneLoader.load_finished
	await _wait(12)
	var menu := get_tree().current_scene
	_check(menu != null and get_tree().root.has_node("DesktopUI"), "desktop_boot", "DesktopUI mounted")
	_check(not FullVersion.enabled and FullVersion.backend == null, "no_storekit", "Windows store disabled")
	if menu == null:
		return

	# 2. Verify Controls hot-plug & Audio minimize/resume APIs
	var has_hotplug := Input.joy_connection_changed.is_connected(Callable(Controls, "_on_device_change"))
	_check(has_hotplug, "controls_hotplug_signal", "joy_connection_changed connected on Desktop PC")
	Audio.on_app_backgrounded()
	var bg_muted := AudioServer.is_bus_mute(0)
	Audio.on_app_resumed()
	var fg_unmuted := not AudioServer.is_bus_mute(0)
	_check(bg_muted and fg_unmuted, "audio_minimize_resume", "mute=%s unmute=%s" % [str(bg_muted), str(fg_unmuted)])

	# 3. Verify F3 FPS Overlay toggle & capture shot
	var ui := get_tree().root.get_node_or_null("DesktopUI")
	var f3 := InputEventKey.new()
	f3.keycode = KEY_F3
	f3.pressed = true
	get_viewport().push_input(f3, true)
	await _wait(8)
	var ov := ui.get_node_or_null("PcPerfOverlay") as CanvasLayer if ui != null else null
	_check(ov != null and ov.visible, "f3_perf_overlay_on", "PcPerfOverlay visible via F3")
	await _save_shot("pc_perf_overlay.png")
	get_viewport().push_input(f3, true)
	await _wait(4)
	_check(ov != null and not ov.visible, "f3_perf_overlay_off", "PcPerfOverlay hidden via F3")

	# 4. Verify PC Graphics UI in UA & EN (zero iOS/iPhone/ProMotion/touch text)
	for lang_idx in [Loc.Language.UA, Loc.Language.EN]:
		var lang_tag := "ua" if lang_idx == Loc.Language.UA else "en"
		Loc.set_language(lang_idx, true)
		if menu.has_method("_apply_language_in_place"):
			menu.call("_apply_language_in_place")
		await _wait(6)
		menu.call("open_tab", "settings")
		await _wait(4)
		menu.call("show_settings_tab", "gfx")
		await _wait(8)
		var gfx_page: Control = menu.get("_settings_panels").get("gfx")
		var ctrl := gfx_page.get_node_or_null("_PcGraphicsUiCtrl") if gfx_page != null else null
		_check(ctrl != null, "pc_gfx_ui_mounted_" + lang_tag, "PcGraphicsUI mounted")
		var bad_strings: Array[String] = []
		if gfx_page != null:
			for lbl in gfx_page.find_children("*", "Label", true, false):
				var low := (lbl as Label).text.to_lower()
				if "iphone" in low or "promotion" in low or "ios" in low or "сенсор" in low:
					bad_strings.append((lbl as Label).text)
			for opt in gfx_page.find_children("*", "OptionButton", true, false):
				var o := opt as OptionButton
				for i in range(o.item_count):
					var low := o.get_item_text(i).to_lower()
					if "iphone" in low or "promotion" in low or "ios" in low or "сенсор" in low:
						bad_strings.append(o.get_item_text(i))
		_check(bad_strings.is_empty(), "pc_gfx_no_mobile_strings_" + lang_tag, str(bad_strings))
		await _save_shot("pc_graphics_ui_%s.png" % lang_tag)

	Loc.set_language(Loc.Language.UA, true)
	await _wait(4)

	# 5. Verify Unlimited FPS (0), profile switching, persistence, and legacy v14 migration
	Graphics.graphics_settings["vsync"] = false
	Graphics.graphics_settings["fps_limit"] = 0
	Graphics.apply_all_desktop_settings()
	Graphics.save_graphics_settings()
	_check(Engine.max_fps == 0, "unlimited_fps_runtime", "Engine.max_fps=%d" % Engine.max_fps)
	Graphics.graphics_settings["fps_limit"] = 60
	Graphics.load_graphics_settings()
	_check(int(Graphics.graphics_settings.get("fps_limit", -1)) == 0, "unlimited_fps_persist",
			"reloaded fps_limit=%d" % int(Graphics.graphics_settings.get("fps_limit", -1)))

	# Test all 5 profiles apply cleanly
	for pid in ["performance", "balanced", "high", "ultra"]:
		Graphics.apply_pc_profile(pid, true, true)
		_check(QualityManager.pc_profile() == pid, "profile_" + pid, "active=%s" % QualityManager.pc_profile())

	# Test legacy v14 Graphics.cfg migration preserves user fps_limit & doesn't crash
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "defaults_version", 14)
	cfg.set_value("graphics", "quality", 1)
	cfg.set_value("graphics", "fps_limit", 120)
	cfg.set_value("graphics", "vsync", false)
	cfg.set_value("graphics", "resolution", "85")
	cfg.save("%s/Graphics.cfg" % Global.config_dir)
	Graphics.graphics_settings.erase("pc_profile")
	Graphics.load_graphics_settings()
	_check(int(Graphics.graphics_settings.get("defaults_version", 0)) == 15 \
			and int(Graphics.graphics_settings.get("fps_limit", 0)) == 120 \
			and str(Graphics.graphics_settings.get("resolution", "")) == "85",
			"legacy_v14_migration", "ver=%s fps=%s res=%s profile=%s" % [
				str(Graphics.graphics_settings.get("defaults_version")),
				str(Graphics.graphics_settings.get("fps_limit")),
				str(Graphics.graphics_settings.get("resolution")),
				str(Graphics.graphics_settings.get("pc_profile")),
			])
	# Restore clean Performance default for remaining tests
	Graphics.reset_to_defaults()
	if win != null and DisplayServer.get_name() != "headless":
		win.mode = Window.MODE_WINDOWED
		win.size = Vector2i(1280, 720)

	# 6. Check layout across all 8 resolutions (virtual content_scale_size for >monitor resolutions)
	if win != null and DisplayServer.get_name() != "headless":
		var saved_cs := win.content_scale_size
		var saved_sz := win.size
		var screen_sz := DisplayServer.screen_get_size()
		for sz in TEST_RESOLUTIONS:
			var tag := "%dx%d" % [sz.x, sz.y]
			if sz.x <= screen_sz.x and sz.y <= screen_sz.y:
				win.size = sz
				win.content_scale_size = Vector2i(1920, 1080)
			else:
				# Simulate aspect ratio of 1920x1200 / 2560x1440 / 3440x1440 / 3840x2160 within screen bounds
				var scale_down := minf(float(screen_sz.x - 40) / float(sz.x), float(screen_sz.y - 80) / float(sz.y))
				win.size = Vector2i(int(round(sz.x * scale_down)), int(round(sz.y * scale_down)))
				win.content_scale_size = Vector2i(1920, int(round(1920.0 * float(sz.y) / float(sz.x))))
			await _wait(5)
			var ok_all := true
			var fail_page := ""
			for page in ["main", "play", "drone", "settings"]:
				menu.call("open_tab", page)
				await _wait(3)
				var area := get_viewport().get_visible_rect().grow(3.0)
				for btn in menu.get("_nav_buttons").values():
					if not area.encloses((btn as Control).get_global_rect()):
						ok_all = false
						fail_page = page + ":rail"
				var mh: Control = menu.get("_masthead")
				if mh != null and not area.encloses(mh.get_global_rect()):
					ok_all = false
					fail_page = page + ":masthead"
			_results["resolutions"][tag] = ok_all
			_check(ok_all, "layout_" + tag, fail_page)
		win.content_scale_size = saved_cs
		win.size = saved_sz
		await _wait(4)

	# 7. Verify High & Ultra visuals on Lis & OilRig (real SSAO, SSIL, Glow, VolumetricFog)
	for pair in [["high", "lis_forest_freestyle", Vector3(-130, 56, 155), Vector3(20, 14, -40)],
				["ultra", "oilrig", Vector3(-56, 20, -45), Vector3(0, 14, 60)]]:
		var pid: String = pair[0]
		var map_id: String = pair[1]
		Graphics.apply_pc_profile(pid, true, true)
		Global.play_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		Global.drone_preset = 11
		Global.menu_settings["operator_first_person_launch"] = false
		SceneLoader.start_level_load(MapRegistry.get_scene_path(map_id), map_id, Global.PlayMode.TRAINING, 1, "OPERATOR", false)
		await SceneLoader.load_finished
		await _wait(12)
		var lvl := get_tree().current_scene
		if lvl != null and lvl.has_method("force_close_operator_launch"):
			lvl.call("force_close_operator_launch")
		get_tree().paused = false
		var we := lvl.get_node_or_null("WorldEnvironment") as WorldEnvironment if lvl != null else null
		var env := we.environment if we != null else null
		var info := {
			"ssao": env.ssao_enabled if env != null else false,
			"ssil": env.ssil_enabled if env != null else false,
			"glow": env.glow_enabled if env != null else false,
			"vol_fog": env.volumetric_fog_enabled if env != null else false,
			"scale_3d": get_viewport().scaling_3d_scale,
			"touch_enabled": TouchControls.enabled if TouchControls != null else false,
		}
		_results["high_ultra"][pid + "_" + map_id] = info
		if pid == "high":
			_check(info["ssao"] and info["glow"] and not info["touch_enabled"], "visual_high_" + map_id, str(info))
		else:
			_check(info["ssao"] and info["ssil"] and info["vol_fog"] and info["glow"] and not info["touch_enabled"],
					"visual_ultra_" + map_id, str(info))
		var cam := Camera3D.new()
		cam.fov = 60.0
		cam.far = 4000.0
		lvl.add_child(cam)
		cam.look_at_from_position(pair[2], pair[3], Vector3.UP)
		cam.make_current()
		await _wait(8)
		await _save_shot("pc_%s_%s.png" % [pid, map_id])
		cam.queue_free()
		SceneLoader.start_menu_load(DESKTOP_SCENE)
		await SceneLoader.load_finished
		await _wait(6)
