extends Node

## Installed only by the Windows scene. Never patch a PackedScene or a
## resource in the loader cache. Route new menu instances before _ready.
const MENUS := ["res://GUI/MainMenu.tscn", "res://GUI/StartScreen.tscn",
	"res://GUI/mobile/MobileMenu.tscn"]
const STUDIO := "res://workshop/scenes/drone_workshop.tscn"
const Volt := preload("res://GUI/mobile/VoltTheme.gd")
const Icons := preload("res://GUI/ui/MenuIcons.gd")
const Forest := preload("res://tools/pc/forest.gd")
const PcPerf := preload("res://tools/pc/perf.gd")
const PcPerfOverlayScript := preload("res://tools/pc/pc_perf_overlay.gd")
var _ring := StyleBoxFlat.new()
var _pause: Control
var _perf_overlay: CanvasLayer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.set_icon(load("res://Assets/ios_icons/app_store_1024x1024.png").get_image())
	_ring.draw_center = false
	_ring.border_color = Volt.STONE
	_ring.set_border_width_all(3)
	_ring.set_corner_radius_all(12)
	PcPerf.disable_pc_touch_controls()
	get_tree().set_auto_accept_quit(false)
	get_tree().root.child_entered_tree.connect(_route)
	get_tree().node_added.connect(_watch_control)
	SceneLoader.load_finished.connect(_loaded)
	if Graphics != null and not Graphics.quality_changed.is_connected(_on_quality_changed):
		Graphics.quality_changed.connect(_on_quality_changed)
	if Graphics != null and Graphics.has_signal("perf_overlay_changed") \
			and not Graphics.perf_overlay_changed.is_connected(_on_perf_overlay_changed):
		Graphics.perf_overlay_changed.connect(_on_perf_overlay_changed)
	_perf_overlay = PcPerfOverlayScript.new()
	_perf_overlay.name = "PcPerfOverlay"
	add_child(_perf_overlay)
	sync_perf_overlay()
	var scene := get_tree().current_scene
	if scene != null:
		for control in scene.find_children("*", "Control", true, false):
			_watch_control(control)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_desktop()


func quit_desktop() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var scene := tree.current_scene
	if is_instance_valid(scene) and scene.has_method("_flush_pending_menu_saves"):
		scene.call("_flush_pending_menu_saves")
	if is_instance_valid(_pause):
		var pmob: Variant = _pause.get("mobile_menu")
		if pmob != null and is_instance_valid(pmob) and pmob.has_method("_flush_pending_menu_saves"):
			pmob.call("_flush_pending_menu_saves")
	PcPerf.flush_all_settings()
	tree.paused = false
	tree.quit()


func sync_perf_overlay() -> void:
	if _perf_overlay != null and is_instance_valid(_perf_overlay) and _perf_overlay.has_method("sync_from_settings"):
		_perf_overlay.call("sync_from_settings")


func _on_perf_overlay_changed(_enabled: bool) -> void:
	sync_perf_overlay()


func _on_quality_changed(_lvl: int) -> void:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return
	if scene.scene_file_path == STUDIO:
		var preview: Node = scene.get("_preview")
		if preview != null:
			PcPerf.tune_workshop_preview.call_deferred(preview)
	elif "pause_menu" in scene:
		PcPerf.tune_flight_level.call_deferred(scene)


func _route(node: Node) -> void:
	if not node.scene_file_path.is_empty() and node.scene_file_path != MapRegistry.get_scene_path("lis_forest_freestyle"):
		Forest.restart_shapes.clear()
	if node is Control and node.scene_file_path in MENUS:
		node.set_script(load("res://tools/pc/desktop.gd"))
	elif node.scene_file_path == STUDIO:
		# Use WorkshopTheme's own style selector without changing OS features.
		var key := "workshop_force_volt_preview"
		var previous: Variant = Global.menu_settings.get(key)
		Global.menu_settings[key] = true
		node.tree_exited.connect(func():
			if previous == null:
				Global.menu_settings.erase(key)
			else:
				Global.menu_settings[key] = previous, CONNECT_ONE_SHOT)
	elif node.name == "GlobalLoadingOverlay":
		_style_loading(node)


func _watch_control(node: Node) -> void:
	if node is SubViewport and node.get_parent() is WorkshopPreview:
		# The studio camera animates on the render clock.
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		PcPerf.tune_workshop_preview.call_deferred(node.get_parent())
		return
	if node is WorkshopThumbnailRenderer and node.name == "WorkshopThumbnailRenderer":
		node.set_script(preload("res://tools/pc/gallery.gd"))
		return
	if node is Node3D and node.name == "LisFreestyleMap" and node.scene_file_path == "res://maps/lis_forest_freestyle/lis_freestyle_map.tscn":
		var deferred: bool = node.defer_auto_build
		node.set_script(Forest)
		node.defer_auto_build = deferred
		return
	if not (node is BaseButton or node is Slider or node is ScrollContainer):
		return
	var root := node.get_parent()
	while root != null:
		if root is Control and (root.has_method("show_settings_tab") or root.scene_file_path == STUDIO):
			if node is ScrollContainer:
				node.follow_focus = true
			else:
				node.focus_mode = Control.FOCUS_ALL
				node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				node.add_theme_stylebox_override("focus", _ring)
			return
		root = root.get_parent()


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or SceneLoader.is_loading():
		return
	if event is InputEventKey and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_F3 and _perf_overlay != null and is_instance_valid(_perf_overlay) and _perf_overlay.has_method("toggle"):
			_perf_overlay.call("toggle")
			get_viewport().set_input_as_handled()
			return
		elif kc == KEY_F11:
			var cur_sc := get_tree().current_scene
			if cur_sc != null and not cur_sc.has_method("_toggle_window"):
				var fs := get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
				Graphics.graphics_settings["window_mode"] = Graphics.WindowMode.WINDOW if fs else Graphics.WindowMode.FULLSCREEN
				Graphics.update_window_mode()
				if fs:
					get_window().size = Vector2i(DisplayServer.screen_get_size() * 0.8)
					get_window().move_to_center()
				Graphics.save_graphics_settings()
				get_viewport().set_input_as_handled()
				return
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return
	var studio := scene.scene_file_path == STUDIO
	if studio and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B:
		scene.call("_handle_back_action")
		get_viewport().set_input_as_handled()
		return
	if get_viewport().gui_get_focus_owner() != null:
		return
	if not (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")
			or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")
			or event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev")):
		return
	var target: Control
	if studio or scene.has_method("show_settings_tab"):
		target = scene
	elif is_instance_valid(_pause) and is_instance_valid(_pause.get("mobile_menu")):
		target = _pause.get("mobile_menu")
	if target == null or not target.is_visible_in_tree():
		return
	for button in target.find_children("*", "BaseButton", true, false):
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode == Control.FOCUS_ALL:
			button.grab_focus()
			get_viewport().set_input_as_handled()
			return


func _loaded(id: String, ok: bool) -> void:
	if id == "menu":
		return
	var level := get_tree().current_scene
	if level == null or not "pause_menu" in level:
		return
	if "is_level_ready" in level and not (level.get("is_level_ready") == true) \
			and level.has_signal("level_ready"):
		level.connect("level_ready", PcPerf.tune_flight_level.bind(level, id), CONNECT_ONE_SHOT)
	else:
		PcPerf.tune_flight_level(level, id)
	if not ok:
		return
	_pause = level.get("pause_menu")
	if _pause != null:
		_style_pause(_pause)
		_pause.get_parent().child_entered_tree.connect(_route)
	var results := level.get("_results") as Control
	if results != null:
		var canvas := CanvasLayer.new()
		canvas.name = "DesktopResults"
		canvas.layer = 120
		canvas.process_mode = Node.PROCESS_MODE_ALWAYS
		level.add_child(canvas)
		results.reparent(canvas, false)
		results.visibility_changed.connect(_debrief.bind(level, results))


func _debrief(level: Node, results: Control) -> void:
	if not results.is_visible_in_tree():
		return
	# The results now have an independent canvas, so flight labels can
	# no longer show through the dimmer.
	level.call("_hide_mobile_gameplay_hud")
	if ProjectSettings.get_setting("application/config/desktop_courses", false):
		# The release uses the original record dictionary including bonuses.
		return
	if Global.play_mode != Global.PlayMode.TRAINING or Global.combat_training:
		return
	var total := int(level.get("_rings_total"))
	if level.get("_mission_failed") or total <= 0 or int(level.get("_rings_passed")) < total:
		return
	# BigLevel saves the PC lap immediately after making results visible.
	# Read its outcome next frame without recording the run a second time.
	var coins := Progress.coins
	var id := MapRegistry.map_id_from_scene_path(level.scene_file_path)
	var previous := Global.get_training_record(id)
	await get_tree().process_frame
	if not is_instance_valid(results) or not results.is_visible_in_tree():
		return
	var record := Global.get_training_record(id)
	var best := float(previous.get("best_time", 0.0))
	record.new_best = best <= 0 or float(level.get("_mission_time")) < best or int(previous.get("best_passed", 0)) < total
	level.call("_refresh_arcade_summary", record, int(level.get("_score")), maxi(0, Progress.coins - coins))


func _style_pause(menu: Control) -> void:
	var panel: PanelContainer = menu.get("panel")
	var box: VBoxContainer = menu.get("vbox")
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.031, 0.031, 0.034, 0.94)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.get("_bg").hide()
	menu.add_child(backdrop)
	menu.move_child(backdrop, 0)
	panel.custom_minimum_size.x = 1300
	panel.add_theme_stylebox_override("panel", Volt.panel_box(
			Color(0.039, 0.039, 0.045, 0.96), Volt.YELLOW_BORDER, 2, 22, 34, 26, 16))
	for label in box.find_children("*", "Label", true, false):
		var title: bool = label.name == "Title"
		label.add_theme_font_override("font", Volt.font_display() if title else Volt.font_mono())
		label.add_theme_font_size_override("font_size", 32 if title else 17)
		label.add_theme_color_override("font_color", Volt.YELLOW)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	box.move_child(grid, menu.get("btn_resume").get_index() + 1)
	# Hide the mobile-only Touch Sticks toggle button on PC; arrange the
	# remaining 6 desktop actions cleanly in a balanced 3x2 grid.
	var touch_btn: Button = menu.get("btn_touch_sticks")
	if touch_btn != null:
		touch_btn.visible = false
	for key in ["btn_switch_drone", "btn_controls", "btn_quad",
			"btn_hud_layout", "btn_options", "btn_main_menu", "btn_quit", "btn_resume"]:
		var button: Button = menu.get(key)
		if button == null:
			continue
		var primary: bool = key == "btn_resume"
		if not primary and key != "btn_quit":
			button.reparent(grid, false)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 106)
		Volt.apply_button_variant(button, "primary" if primary else "secondary", 12)
		button.add_theme_font_size_override("font_size", 30 if primary else 23)
		button.add_theme_stylebox_override("focus", _ring)
		if primary:
			button.add_theme_font_override("font", Volt.font_display())
			button.icon = Icons.icon_play(Volt.TEXT_DARK, 34)
		else:
			match key:
				"btn_switch_drone": button.icon = Icons.icon_hangar(Volt.YELLOW, 32)
				"btn_controls": button.icon = Icons.icon_radio(Volt.YELLOW, 32)
				"btn_quad": button.icon = Icons.icon_rates(Volt.YELLOW, 32)
				"btn_options": button.icon = Icons.icon_settings(Volt.YELLOW, 32)
				"btn_hud_layout": button.icon = Icons.icon_sliders(Volt.YELLOW, 32)
				"btn_main_menu": button.icon = Icons.icon_home(Volt.STONE, 32)
				"btn_quit":
					button.text = "EXIT GAME" if MenuUI.is_english() else "ВИЙТИ З ГРИ"
					button.icon = Icons.icon_close(Volt.DANGER, 32)
					for conn in button.pressed.get_connections():
						button.pressed.disconnect(conn["callable"])
					button.pressed.connect(quit_desktop)
	menu.visibility_changed.connect(func():
		if menu.visible:
			if touch_btn != null and is_instance_valid(touch_btn):
				touch_btn.visible = false
			Volt.animate_pop_in(panel, 0.18))


func _style_loading(layer: Node) -> void:
	var root := layer.get_node_or_null("LoadingRoot")
	if root == null:
		return
	var bar := layer.get_meta("progress_bar", null) as ProgressBar
	if bar != null:
		bar.custom_minimum_size.y = 10
	var bands := root.find_children("*", "ColorRect", false, false)
	if bands.size() == 2:
		bands[0].color = Color(0.031, 0.031, 0.036, 0.36)
		bands[1].color = Color(0.031, 0.031, 0.036, 0.90)
	for label in root.find_children("*", "Label", true, false):
		var size: int = label.get_theme_font_size("font_size")
		if size == 30:
			label.add_theme_font_override("font", Volt.font_display())
			label.add_theme_font_size_override("font_size", 26)
			label.add_theme_constant_override("outline_size", 0)
			label.add_theme_color_override("font_color", Volt.TEXT)
		else:
			label.add_theme_font_override("font", Volt.font_ui() if size == 12 else Volt.font_mono())
			label.add_theme_color_override("font_color", Volt.STONE_DIM if size == 12 else Volt.YELLOW)
