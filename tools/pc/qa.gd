extends Node

const MOBILE := "res://GUI/mobile/MobileMenu.tscn"
const DESKTOP := "res://tools/pc/desktop.tscn"
const Loc := preload("res://scripts/util/localization_manager.gd")
const Presets := preload("res://workshop/resources/drone_preset_definition.gd")
var folder := OS.get_environment("PARITY_OUTPUT")
var mobile := OS.has_environment("MOBILE_UI")
var failed := 0
var started := 0
var packaged := bool(ProjectSettings.get_setting("application/config/desktop_courses", false))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if folder.is_empty() or not OS.get_user_data_dir().simplify_path().begins_with(folder.simplify_path() + "/"):
		printerr("Isolated APPDATA required ", OS.get_user_data_dir(), " ", folder)
		get_tree().quit(2)
		return
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		printerr("CHECK FAILED ", label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _sample(id: String, frames := 40) -> void:
	await RenderingServer.frame_post_draw
	var elapsed := Time.get_ticks_msec() - started
	await get_tree().create_timer(0.4).timeout
	var times := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var total := 0.0
	for t in times:
		total += t
	var row := {"screen": id, "frames": frames, "fps": 1000.0 * frames / total,
		"scale": get_viewport().scaling_3d_scale,
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"p95": times[ceili(0.95 * frames) - 1], "p99": times[ceili(0.99 * frames) - 1],
		"static_mb": OS.get_static_memory_usage() / 1048576.0, "open_ms": elapsed}
	print("SAMPLE ", JSON.stringify(row))
	var image := get_viewport().get_texture().get_image()
	if "--checks" not in OS.get_cmdline_user_args():
		_check(image.get_size() == Vector2i(1280, 720), "viewport " + id)
	_check(image.save_png(folder.path_join(id + ".png")) == OK, id)
	started = Time.get_ticks_msec()


func _run() -> void:
	var tree := get_tree()
	print("PROCESS ", OS.get_process_id())
	if folder.get_file() in ["pc", "checks", "pc_maps"] and mobile:
		printerr("Wrong platform profile")
		tree.quit(2)
		return
	tree.current_scene = null
	Loc.set_language(0, false)
	started = Time.get_ticks_msec()
	tree.change_scene_to_file(MOBILE if mobile else DESKTOP)
	await tree.scene_changed
	var menu := tree.current_scene
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	if not mobile:
		Graphics.graphics_settings.window_mode = Graphics.WindowMode.WINDOW
		Graphics.save_graphics_settings()
	print("CATALOG ", DroneCatalog.count(), " designs ", Presets.get_all_presets().size())
	if "--checks" in OS.get_cmdline_user_args():
		await _checks(menu)
		if packaged:
			_courses()
		print("CHECKS failures=", failed)
		tree.quit(1 if failed else 0)
		return
	if "--maps" in OS.get_cmdline_user_args() or "--loading" in OS.get_cmdline_user_args():
		# Wait for deferred desktop UI registration before the first transition.
		await _frames(3)
		await _maps()
		print("MAPS failures=", failed)
		tree.quit(1 if failed else 0)
		return
	if not mobile:
		_check(get_tree().root.has_node("DesktopUI") or menu.name == "SkyHorizon", "desktop entry")
	await _sample("home", 100)
	for page in ["play", "drone", "styles", "controls", "rates", "settings"]:
		menu.call("open_tab", page)
		_check(menu.get("_current") == page, page)
		await _sample(page)
		if page == "play":
			for id in MapRegistry.ACTIVE_MAP_IDS:
				menu.call("_select_map", id)
				_check(menu.get("_selected_map") == id, id)
			menu.call("_open_mobile_records")
			await _sample("records")
			menu.get("_briefing_modal").hide()
	for tab in ["hud", "gfx", "sys"]:
		menu.call("show_settings_tab", tab)
		await _sample(tab)
	menu.call("_on_toggle_language")
	await _frames(3)
	_check(MenuUI.is_english(), "English")
	menu.call("show_play")
	await _sample("play_en")
	menu.call("_on_toggle_language")
	await _frames(3)
	_check(not MenuUI.is_english(), "Ukrainian")
	started = Time.get_ticks_msec()
	menu.call("show_drone")
	await _sample("drone_repeat")
	menu.call("_open_drone_workshop", 11)
	await SceneLoader.load_finished
	var studio := tree.current_scene
	_check(studio.has_method("_on_design_preset_selected"), "studio")
	_check(WorkshopTheme.is_volt_style(), "Volt studio")
	await _sample("factory", 100)
	var preview: SubViewport = studio.get("_preview").get("_sub_viewport")
	print("STUDIO size=", preview.size, " scale=", preview.scaling_3d_scale, " msaa=", preview.msaa_3d)
	studio.call("_on_category_selected", "presets")
	if packaged:
		_check(not studio.get("_thumb_renderer").is_busy(), "gallery served by packaged portraits")
	studio.call("_on_design_preset_selected", "violet_storm")
	studio.call("set_drawers_open", true, true)
	_check(studio.get("_active_preset_id") == "violet_storm", "design")
	await _sample("violet_storm")
	studio.call("set_exploded_view", true, true)
	await _sample("assembly")
	studio.call("_on_back_pressed")
	await _frames(5)
	if SceneLoader.is_loading():
		await SceneLoader.load_finished
	_check(tree.current_scene.has_method("show_main"), "return")
	if not mobile:
		_check(tree.current_scene.has_method("_toggle_window"), "desktop return")
	await _sample("home_repeat")
	print("PARITY failures=", failed)
	tree.quit(1 if failed else 0)


const VIEWS := {
	"ruins": [Vector3(115, 60, 135), Vector3(0, 5, 0)],
	"airport": [Vector3(-100, 65, 140), Vector3(0, 5, 0)],
	"lis_forest_freestyle": [Vector3(-135, 68, 172), Vector3(38, 14, -52)],
	"oilrig": [Vector3(-60, 510, 1120), Vector3(-450, 240, 450)]
}


func _maps() -> void:
	var tree := get_tree()
	for id in MapRegistry.ACTIVE_MAP_IDS:
		if "--lis" in OS.get_cmdline_user_args() and id != "lis_forest_freestyle":
			continue
		for repeat in [false, true]:
			seed(1001)
			Global.play_mode = Global.PlayMode.TRAINING
			Global.combat_training = false
			Global.special_mission = 0
			Global.drone_preset = 10
			if packaged:
				Global.difficulty = Global.Difficulty.OPERATOR
				GameSettings.hud_config["speed"] = true
			Global.menu_settings["selected_map"] = id
			started = Time.get_ticks_msec()
			if not SceneLoader.start_level_load(MapRegistry.get_scene_path(id), id,
					Global.play_mode, 1, Global.get_difficulty_name(), repeat):
				_check(false, "load " + id)
				return
			if id == "ruins" and not repeat:
				await RenderingServer.frame_post_draw
				_check(get_viewport().get_texture().get_image().save_png(folder.path_join("loading.png")) == OK, "loading")
				var overlay := tree.root.get_node("GlobalLoadingOverlay")
				var title_found := false
				for label in overlay.find_children("*", "Label", true, false):
					if label.get_theme_font("font") == VoltTheme.font_display():
						title_found = true
				_check(title_found, "Volt loading title")
				if "--loading" in OS.get_cmdline_user_args():
					return
			await SceneLoader.load_finished
			var level := tree.current_scene
			var metrics := SceneLoader.get_last_load_metrics()
			_check(metrics.get("level_ready", false) and not metrics.get("timed_out", true), id)
			if level.scene_file_path != MapRegistry.get_scene_path(id):
				_check(false, "wrong scene")
				return
			await _frames(10)
			if packaged:
				var counts: Vector2i = level.call("_hud_training_counts")
				_check(counts.y == FreestyleCourse.MOBILE_LINES[id][1].size(), id + " gates")
				_check(GameSettings.hud_config.speed, "custom HUD")
				if id == "lis_forest_freestyle":
					var map := level.get_node("MapRoot/LisFreestyleMap")
					_check(map.get_script() == preload("res://tools/pc/forest.gd"), "forest optimization")
					_check(map.bodies_created >= 344, "Lis collisions")
			var hidden := []
			for layer in level.find_children("*", "CanvasLayer", true, false):
				if layer.visible:
					hidden.append(layer)
					layer.hide()
			TouchControls.set_enabled(false)
			var camera := Camera3D.new()
			camera.fov = 60
			camera.far = 6000
			level.add_child(camera)
			camera.look_at_from_position(VIEWS[id][0], VIEWS[id][1])
			camera.make_current()
			await _sample(id + ("_repeat" if repeat else ""), 100)
			_check(camera.current, id + " camera")
			if not repeat:
				await _neutral(level, id)
			for layer in hidden:
				if is_instance_valid(layer):
					layer.show()
			if packaged and repeat and id == "oilrig":
				OS.unset_environment("DRONE_NO_RECORD")
				var order: Array = level.get("_rig_ordered_indices")
				_check(order == FreestyleCourse.MOBILE_LINES[id][1], "OilRig order")
				for gate in order:
					level.call("_on_oilrig_gate_entered", level.get_node("Drone"), gate)
					if gate == order.front():
						level.set("_rig_lap_start", Time.get_ticks_msec() / 1000.0 - 60.0)
				var record := Global.get_training_record(id)
				_check(record.get("finishes", 0) == 1 and record.get("total", 0) == 23, "OilRig lap")
				OS.set_environment("DRONE_NO_RECORD", "1")
			if id == "ruins" and repeat:
				tree.paused = true
				level.get("pause_menu").show_menu(true)
				await _sample("pause")
				if not mobile:
					var pause: Control = level.get("pause_menu")
					pause.call("_on_options_pressed")
					await _frames(4)
					_check(pause.get("mobile_menu").has_method("_toggle_window"), "embedded desktop")
					pause.get("mobile_menu").call("_on_back")
					await _frames(4)
					_check(pause.visible, "resume pause")
				level.get("pause_menu").show_menu(false)
				tree.paused = false
				if packaged:
					var rings: Array = level.get("_training_rings")
					var drone := level.get_node("Drone")
					level.call("_on_ring_entered", drone, rings.back())
					_check(level.get("_rings_passed") == 0, "reject skipped gates")
					for ring in rings:
						level.set("_mission_time", float(level.get("_rings_passed") + 1) * 3.0)
						level.call("_on_ring_entered", drone, ring)
					await _frames(3)
					_check(level.get("_rings_passed") == 22 and level.find_child("ArcadeSummary", true, false) != null, "finish")
				else:
					level.call("_show_results", "ФРІСТАЙЛ")
				await _sample("results")
		tree.paused = false
		tree.current_scene.call("_on_menu_pressed")
		await SceneLoader.load_finished
		_check(tree.current_scene.has_method("show_main"), id + " return")
		if not mobile:
			_check(tree.current_scene.has_method("_toggle_window"), id + " desktop adapter")
		await _frames(8)


func _neutral(level: Node, id: String) -> void:
	# QA only. Match direct sunlight and camera without touching map resources.
	var lights := {}
	for sun in level.find_children("*", "DirectionalLight3D", true, false):
		if sun.is_visible_in_tree():
			lights[sun] = [sun.global_rotation, sun.light_color, sun.light_energy]
			sun.global_rotation_degrees = Vector3(-48, -32, 0)
			sun.light_color = Color.WHITE
			sun.light_energy = 1.0
	var vp := get_viewport()
	var mask := vp.canvas_cull_mask
	vp.canvas_cull_mask = 0
	await _frames(5)
	await RenderingServer.frame_post_draw
	print("NEUTRAL ", id, " lights=", lights.size(), " camera=", vp.get_camera_3d().global_position)
	_check(vp.get_texture().get_image().save_png(folder.path_join(id + "_neutral.png")) == OK, id)
	vp.canvas_cull_mask = mask
	for sun in lights:
		sun.global_rotation = lights[sun][0]
		sun.light_color = lights[sun][1]
		sun.light_energy = lights[sun][2]


func _inject(event: InputEvent) -> void:
	event.set("pressed", true)
	get_viewport().push_input(event, true)
	await _frames(2)
	var up := event.duplicate() as InputEvent
	up.set("pressed", false)
	get_viewport().push_input(up, true)
	await _frames(2)


func _checks(menu: Node) -> void:
	await _frames(8)
	_check(not FullVersion.enabled and FullVersion.backend == null, "Windows store disabled")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	await _inject(tab)
	_check(get_viewport().gui_get_focus_owner() != null, "keyboard focus")
	var key := InputEventKey.new()
	key.keycode = KEY_F2
	await _inject(key)
	_check(menu.get("_current") == "play", "F2")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_RIGHT_SHOULDER
	await _inject(pad)
	_check(menu.get("_current") == "drone", "RB")
	pad.button_index = JOY_BUTTON_B
	await _inject(pad)
	_check(menu.get("_current") == "main", "B")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = menu.get("_nav_buttons").settings.get_global_rect().get_center()
	await _inject(click)
	_check(menu.get("_current") == "settings", "mouse")
	key.keycode = KEY_ESCAPE
	await _inject(key)
	_check(menu.get("_current") == "main", "Esc")
	for modal in ["MobileLegalModal", "MobileBtGuideModal", "MobileElrsGuideModal"]:
		match modal:
			"MobileLegalModal": menu.call("_open_legal_modal")
			"MobileBtGuideModal": menu.call("_open_bt_guide_modal")
			"MobileElrsGuideModal": menu.call("_open_elrs_guide_modal")
		await _frames(3)
		_check(menu.has_node(modal), "open " + modal)
		await _inject(key)
		_check(not menu.has_node(modal), "close " + modal)
	if DisplayServer.get_name() != "headless":
		for size in [Vector2i(1024, 768), Vector2i(1680, 720), Vector2i(1920, 1080)]:
			get_window().size = size
			await _frames(5)
			for page in ["main", "play", "drone", "settings"]:
				menu.call("open_tab", page)
				await _frames(5)
				var id := "%dx%d_%s" % [size.x, size.y, page]
				var area := get_viewport().get_visible_rect().grow(2)
				for button in menu.get("_nav_buttons").values():
					_check(area.encloses(button.get_global_rect()), id + " rail")
				_check(area.encloses(menu.get("_masthead").get_global_rect()), id + " header")
				await _sample(id, 5)
	Audio.audio_settings.master_volume = 0.37
	Audio.save_audio_settings()
	Audio.audio_settings.master_volume = 0.5
	Audio.load_audio_settings()
	_check(is_equal_approx(Audio.audio_settings.master_volume, 0.37), "volume")
	Graphics.graphics_settings.fps_limit = 45
	Graphics.graphics_settings.window_mode = Graphics.WindowMode.WINDOW
	Graphics.save_graphics_settings()
	Graphics.graphics_settings.fps_limit = 60
	Graphics.load_graphics_settings()
	_check(int(Graphics.graphics_settings.fps_limit) == 45, "FPS limit")
	Loc.set_language(Loc.Language.EN, true)
	GameSettings.hud_config.language = "ua"
	GameSettings.load_hud_config()
	_check(GameSettings.hud_config.language == "en", "language")
	var count := 0
	for index in DroneCatalog.menu_display_order():
		_check(DroneCatalog.is_preset_available(index), "model %d" % index)
		for design in Presets.get_all_presets():
			var cfg := Presets.build_configuration(design.id, index)
			_check(cfg != null, "%d / %s" % [index, design.id])
			if cfg != null:
				count += 1
		for design in ["violet_storm", "factory"]:
			var cfg := Presets.build_configuration(design, index)
			_check(DroneCustomization.save_active_config(index, cfg) == OK, "save %d" % index)
			DroneCustomization.reload_from_disk()
			var loaded := DroneCustomization.get_active_config(index)
			_check(loaded.is_factory() == (design == "factory"), "factory %d" % index)
			if design != "factory":
				_check(loaded.finish_id == cfg.finish_id and loaded.scheme_colors == cfg.scheme_colors, "colors %d" % index)
	print("CONFIGURATIONS ", count)


func _courses() -> void:
	# Only runs after the isolated APPDATA check in _ready.
	OS.unset_environment("DRONE_NO_RECORD")
	Global.difficulty = Global.Difficulty.RECRUIT
	for id in MapRegistry.ACTIVE_MAP_IDS:
		for tier in 3:
			Global.difficulty = tier
			var expected: Array = [] if tier == 2 else FreestyleCourse.MOBILE_LINES[id][tier]
			_check(FreestyleCourse.mobile_line(id) == expected, "route %s/%d" % [id, tier])
	Global.difficulty = Global.Difficulty.RECRUIT
	Global.record_training_result("ruins", 15.0, 13, 14, true)
	_check(Global.course_finishes() == 0, "partial lap")
	for lap in range(1, 11):
		var record := Global.record_training_result("ruins", 60.0 - lap, 14, 14, true)
		_check(record.milestone_bonus == Global.COURSE_BONUSES.get(lap, 0), "bonus %d" % lap)
		_check(Global.course_finishes() == lap, "finish count")
	_check(Global.get_training_record("ruins").best_time == 50.0, "recruit record")
	Global.difficulty = Global.Difficulty.OPERATOR
	_check(Global.get_training_record("ruins").best_time == 0.0, "separate operator record")
	_check(Global.get_training_record("ruins").finishes == 10, "shared finishes")
	OS.set_environment("DRONE_NO_RECORD", "1")
