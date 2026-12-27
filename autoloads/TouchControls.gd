extends CanvasLayer

## Touch controls for phones/tablets (iOS, Android) and for desktop QA.
##
## Left stick: vertical = throttle (holds on release), horizontal = yaw
## (self-centres).  Right stick: pitch/roll (self-centres).  The ARM button
## remains in the level HUD; this overlay only supplies the flight axes.
##
## The overlay is enabled by BigLevel and disabled when the level is left.
## On desktop it stays off unless TOUCH_CONTROLS=1 is set, which also makes
## the mouse behave like one finger so the layout can be tested on Windows.

signal mode_changed(using_touch: bool)
signal layout_editor_closed

const MenuUI = preload("res://GUI/ui/MenuUI.gd")
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")
const HudLayoutManagerScript = preload("res://scripts/util/hud_layout_manager.gd")
const HudEditorToolbarScript = preload("res://scripts/util/hud_editor_toolbar.gd")
const NO_TOUCH := -2
const MOUSE_TOUCH := -1
const MARGIN := 40.0
const BOTTOM_MARGIN := 48.0

var enabled := false
var touch_mode := false
var throttle := 0.0
var yaw := 0.0
var roll := 0.0
var pitch := 0.0

var _root: Control = null
var _drawer: Control = null
var _mode_button: Button = null
var _arm_button: Button = null
var _pause_button: Button = null
var _flight_button: Button = null
var _setup_button: Button = null
var _drop_button: Button = null
var _drop_button_right: Button = null
## Mounted drone weapon trigger (shotgun / MG / launcher); hold to fire.
var _fire_button: Button = null
var _fire_pressed := false
## Tactical bomber aids shown beside the DROP button while a drop-capable
## airframe is selected: bomb-camera toggle and 1x/2x camera zoom.
var _drop_cam_button: Button = null
var _drop_zoom_button: Button = null
var _drop_cam_active_state := false
var _drop_zoom_2x_state := false
var _toast: Label = null
var _toast_time := 0.0
var _mode_refresh := 0.0
var _reset_button: Button = null
var _video_button: Button = null
var _setup_root: Control = null
var _setup_panel: PanelContainer = null
var _setup_timer: Timer = null
var _channel_labels: Array = []
var _arm_option: OptionButton = null
var _mode_option: OptionButton = null
var _video_option: OptionButton = null
var _invert_elrs_check: CheckBox = null
var _invert_touch_check: CheckBox = null
var _invert_touch_pitch_check: CheckBox = null
## Touch roll inversion (the ELRS radio has its own invert flag).
var invert_roll := false
## Touch pitch inversion.  Default false: standard FPV, stick-up = nose-down
## (matches the keyboard and ELRS convention).  Enable for arcade "up = up".
var invert_pitch := false
var _throttle_grab_y := 0.0
var _throttle_grab_value := 0.0
var _left_center := Vector2.ZERO
var _right_center := Vector2.ZERO
var _radius := 100.0
var _left_radius := 100.0
var _right_radius := 100.0
var _left_knob := Vector2.ZERO
var _right_knob := Vector2.ZERO
var _left_index := NO_TOUCH
var _right_index := NO_TOUCH
var _mouse_down := false
var _owner_id := 0
## Menu preview: the calibration/controls screens show only the twin sticks,
## without the flight buttons.  Keeps the exact same stick feel as in flight.
var _preview := false
## Compact in-flight top bar: only MENU + options button by default; the secondary
## toggles (mode/input/reset/video/touch/tilt) live inside the quick-options drawer.
var _bar_open := false
var _more_button: Button = null
var _drone_button: Button = null
var _more_panel: PanelContainer = null
var _more_panel_title: Label = null
var _float_button: Button = null
var _spring_button: Button = null
var _tilt_down_button: Button = null
var _tilt_up_button: Button = null
var _panel_menu_button: Button = null
var _layout_button: Button = null
var _rain_lens_button: Button = null
var _left_anchor := Vector2.ZERO
var _right_anchor := Vector2.ZERO
var _touch_floating_sticks := false
var _touch_left_spring := false
var _touch_sensitivity := 1.0
var _touch_expo := 0.20
var _touch_deadzone := 0.04
var _touch_smoothing := 0.0
var _target_yaw := 0.0
var _target_roll := 0.0
var _target_pitch := 0.0
var _floating_glow := 0.0
var _touch_ui_scale := 1.0
var _touch_layout_positions: Dictionary = {}
var _layout_editor_root: Control = null
var _layout_toolbar: PanelContainer = null
var _layout_editor_title: Label = null
var _layout_editor_hint: Label = null
var _layout_reset_button: Button = null
var _layout_done_button: Button = null
var _layout_scale_slider: HSlider = null
var _layout_scale_label: Label = null
var _layout_editing := false
var _arm_visual_state := -1
var _layout_close_preview_after := false
var _layout_drag_id := ""
var _layout_drag_pointer := NO_TOUCH
var _layout_toolbar_pointer := NO_TOUCH
var _layout_drag_offset := Vector2.ZERO
var _layout_selected_id := ""
var _layout_on_closed: Callable = Callable()
var _layout_was_enabled := false
var _layout_was_preview := false
var _layout_was_touch_mode := false
var _layout_paused_tree := false
var _layout_prev_process_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var _layout_last_touch_ms: int = -10000
var _layout_preview_bg: Control = null
var _layout_preview_osd_root: Control = null
var _layout_preview_osd_nodes: Dictionary = {}
var _layout_preview_forced_buttons: Array = []
var _layout_prev_layer := 30


func is_layout_editing() -> bool:
	return _layout_editing


func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_controller_connection)
	ElrsWifiInput.status_changed.connect(_on_elrs_status)
	if ElrsWifiInput.has_signal("connection_changed"):
		ElrsWifiInput.connect("connection_changed", _on_elrs_connection_changed)
	# Sample and publish touch state before gameplay nodes run, so the physics
	# step that follows an InputEventScreenDrag already has the new sticks.
	process_priority = -100
	layer = 30
	_root = Control.new()
	_root.name = "TouchRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_drawer = Control.new()
	_drawer.name = "TouchDrawer"
	_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer.draw.connect(_on_drawer_draw)
	_root.add_child(_drawer)

	_arm_button = Button.new()
	_arm_button.name = "TouchArmButton"
	_arm_button.text = _tx("ARM", "ARM")
	_arm_button.focus_mode = Control.FOCUS_NONE
	_arm_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_arm_button.add_theme_font_override("font", VoltThemeScript.font_display())
	_arm_button.add_theme_font_size_override("font_size", 24)
	_arm_button.add_theme_color_override("font_color", VoltThemeScript.TEXT_DARK)
	_arm_button.add_theme_constant_override("outline_size", 0)
	_arm_button.button_down.connect(_on_arm_pressed)
	_root.add_child(_arm_button)

	_pause_button = _make_top_button(_tx("МЕНЮ", "MENU"), _on_pause_pressed)
	_drone_button = _make_top_button(_tx("БОРТ", "CRAFT"), _on_drone_switch_pressed)
	_drone_button.name = "TouchDroneSwitchButton"
	_more_button = _make_top_button("", Callable(self, "_on_more_pressed"))
	_more_button.name = "TouchMoreButton"
	var more_tex := MenuIcons.icon_more(VoltThemeScript.STONE, 22)
	if more_tex != null:
		_more_button.icon = more_tex
		_more_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_more_button.expand_icon = false
	else:
		_more_button.text = _tx("ОПЦ", "OPTIONS")
	_reset_button = _make_top_button(_tx("РЕСЕТ", "RESET"), _on_action_pressed.bind("respawn"))
	_reset_button.name = "TouchResetButton"

	_build_more_panel()

	_drop_button = Button.new()
	_drop_button.name = "TouchDropButton"
	_drop_button.text = _tx("СКИД", "DROP")
	_drop_button.focus_mode = Control.FOCUS_NONE
	_drop_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_drop_button.add_theme_font_override("font", VoltThemeScript.font_display())
	_drop_button.add_theme_font_size_override("font_size", 20)
	_drop_button.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_drop_button.add_theme_constant_override("outline_size", 0)
	_drop_button.button_down.connect(_on_payload_button_pressed.bind(false))
	_drop_button.visible = false
	_root.add_child(_drop_button)

	_drop_button_right = Button.new()
	_drop_button_right.name = "TouchDropButtonRight"
	_drop_button_right.text = _tx("СКИД", "DROP")
	_drop_button_right.focus_mode = Control.FOCUS_NONE
	_drop_button_right.mouse_filter = Control.MOUSE_FILTER_STOP
	_drop_button_right.add_theme_font_override("font", VoltThemeScript.font_display())
	_drop_button_right.add_theme_font_size_override("font_size", 20)
	_drop_button_right.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_drop_button_right.add_theme_constant_override("outline_size", 0)
	_drop_button_right.button_down.connect(_on_payload_button_pressed.bind(true))
	_drop_button_right.visible = false
	_root.add_child(_drop_button_right)

	_fire_button = Button.new()
	_fire_button.name = "TouchFireButton"
	_fire_button.text = _tx("ВОГОНЬ", "FIRE")
	_fire_button.focus_mode = Control.FOCUS_NONE
	_fire_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_fire_button.add_theme_font_override("font", VoltThemeScript.font_display())
	_fire_button.add_theme_font_size_override("font_size", 18)
	_fire_button.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	_fire_button.add_theme_constant_override("outline_size", 0)
	_fire_button.button_down.connect(_on_fire_button_down)
	_fire_button.button_up.connect(_on_fire_button_up)
	_fire_button.mouse_exited.connect(_on_fire_button_up)
	_fire_button.visible = false
	_root.add_child(_fire_button)

	_drop_cam_button = Button.new()
	_drop_cam_button.name = "TouchDropCamButton"
	_drop_cam_button.text = _tx("ПРИЦІЛ", "CAM")
	_drop_cam_button.focus_mode = Control.FOCUS_NONE
	_drop_cam_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_drop_cam_button.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	_drop_cam_button.add_theme_font_size_override("font_size", 15)
	_drop_cam_button.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_drop_cam_button.add_theme_constant_override("outline_size", 0)
	_drop_cam_button.pressed.connect(_on_drop_cam_pressed)
	_drop_cam_button.visible = false
	_root.add_child(_drop_cam_button)

	_drop_zoom_button = Button.new()
	_drop_zoom_button.name = "TouchDropZoomButton"
	_drop_zoom_button.text = "2×"
	_drop_zoom_button.focus_mode = Control.FOCUS_NONE
	_drop_zoom_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_drop_zoom_button.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	_drop_zoom_button.add_theme_font_size_override("font_size", 16)
	_drop_zoom_button.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_drop_zoom_button.add_theme_constant_override("outline_size", 0)
	_drop_zoom_button.pressed.connect(_on_drop_zoom_pressed)
	_drop_zoom_button.visible = false
	_root.add_child(_drop_zoom_button)

	_toast = Label.new()
	_toast.name = "TouchToast"
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.add_theme_font_override("font", VoltThemeScript.font_mono())
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	_toast.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.025, 0.96))
	_toast.add_theme_constant_override("outline_size", 4)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_root.add_child(_toast)
	_build_layout_editor()

	visible = false
	set_process_input(false)
	refresh_touch_settings()
	var g_node := get_node_or_null("/root/Global")
	if g_node != null and g_node.has_signal("hud_layout_changed") and not g_node.is_connected("hud_layout_changed", Callable(self, "_on_global_hud_layout_changed")):
		g_node.connect("hud_layout_changed", Callable(self, "_on_global_hud_layout_changed"))
	var c_node := get_node_or_null("/root/Controls")
	if c_node != null and c_node.has_signal("settings_updated") and not c_node.is_connected("settings_updated", Callable(self, "_on_controls_settings_updated")):
		c_node.connect("settings_updated", Callable(self, "_on_controls_settings_updated"))
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_layout()
	_refresh_language_labels()


func _on_viewport_size_changed() -> void:
	refresh_touch_settings()
	_layout()
	if _layout_editing:
		_layout_preview_osd()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")


func _on_controls_settings_updated() -> void:
	var c_node := get_node_or_null("/root/Controls")
	if c_node == null:
		return
	if c_node.get("stick_deadzone") != null:
		_touch_deadzone = clampf((float(c_node.get("stick_deadzone")) if c_node.get("stick_deadzone") != null else 0.0), 0.0, 0.15)
	if c_node.get("stick_smoothing") != null:
		_touch_smoothing = clampf((float(c_node.get("stick_smoothing")) if c_node.get("stick_smoothing") != null else 0.0), 0.0, 0.35)


func _on_global_hud_layout_changed() -> void:
	refresh_touch_settings()
	_layout()
	if _layout_editing:
		_layout_preview_osd()
	if _drawer != null:
		_drawer.queue_redraw()


func _refresh_language_labels() -> void:
	if _arm_button != null and is_instance_valid(_arm_button):
		_arm_button.text = _tx("ARM", "ARM")
	if _pause_button != null and is_instance_valid(_pause_button):
		_pause_button.text = _tx("МЕНЮ", "MENU")
	if _drone_button != null and is_instance_valid(_drone_button):
		_drone_button.text = _tx("БОРТ", "CRAFT")
	if _more_button != null and is_instance_valid(_more_button) and _more_button.icon == null:
		_more_button.text = _tx("ОПЦ", "OPTIONS")
	if _reset_button != null and is_instance_valid(_reset_button):
		_reset_button.text = _tx("РЕСЕТ", "RESET")
	if _more_panel_title != null and is_instance_valid(_more_panel_title):
		_more_panel_title.text = _tx("ШВИДКІ ОПЦІЇ // HUD", "QUICK OPTIONS // HUD")
	if _drop_button != null and is_instance_valid(_drop_button):
		_drop_button.text = _tx("СКИД", "DROP")
	if _drop_button_right != null and is_instance_valid(_drop_button_right):
		_drop_button_right.text = _tx("СКИД", "DROP")
	if _fire_button != null and is_instance_valid(_fire_button):
		_fire_button.text = _tx("ВОГОНЬ", "FIRE")
	if _layout_button != null and is_instance_valid(_layout_button):
		_layout_button.text = _tx("НАЛАШТУВАТИ ЕКРАН", "CUSTOMIZE TOUCH LAYOUT")
	if _layout_toolbar != null and is_instance_valid(_layout_toolbar) and _layout_toolbar.has_method("refresh_labels"):
		_layout_toolbar.call("refresh_labels")
	if _setup_root != null and is_instance_valid(_setup_root):
		MenuUI.localize_tree(_setup_root)
	_refresh_more_panel_labels()
	_update_mode_button()
	_sync_flight_mode_label()


func begin(owner_id: int = 0) -> void:
	## Called by the level when its HUD is ready.  The owner id prevents an
	## outgoing level's _exit_tree() from switching off the new level's sticks.
	if _preview:
		set_menu_preview(false)
	_owner_id = owner_id
	if not _should_enable():
		set_enabled(false)
		return
	_refresh_language_labels()
	set_enabled(true)
	call_deferred("reapply_layout")
	if OS.has_environment("TOUCH_SETUP_TEST"):
		call_deferred("_on_setup_pressed")


func reapply_layout() -> void:
	refresh_touch_settings()
	_layout()
	_sync_payload_buttons()
	if _drawer != null:
		_drawer.queue_redraw()


func end(owner_id: int = 0) -> void:
	if owner_id != 0 and owner_id != _owner_id:
		return
	_owner_id = 0
	_fire_pressed = false
	set_enabled(false)


## Show the twin sticks over a menu scene (calibration / controls) without the
## flight action bar.  Safe to call on desktop QA with TOUCH_CONTROLS=1.
func is_menu_preview() -> bool:
	return _preview


func set_menu_preview(on: bool) -> void:
	if on:
		if _preview or not _should_enable():
			return
		_preview = true
		process_mode = Node.PROCESS_MODE_ALWAYS
		enabled = true
		visible = true
		set_process_input(true)
		touch_mode = true
		_layout()
		_reset_sticks()
		for b in [_pause_button, _drone_button, _flight_button, _setup_button, _drop_button, _drop_button_right, _fire_button,
				_drop_cam_button, _drop_zoom_button,
				_reset_button, _video_button, _mode_button, _arm_button, _more_button]:
			if b != null:
				b.visible = false
		if _more_panel != null:
			_more_panel.visible = false
		if _setup_root != null:
			_setup_root.visible = false
		_drawer.queue_redraw()
		return
		if not _preview:
			return
	_preview = false
	process_mode = Node.PROCESS_MODE_INHERIT
	set_enabled(false)
	_bar_open = false
	for b in [_arm_button]:
		if b != null:
			b.visible = true
	if _drop_button != null:
		_drop_button.visible = false
	if _drop_button_right != null:
		_drop_button_right.visible = false
	if _fire_button != null:
		_fire_button.visible = false
	if _drop_cam_button != null:
		_drop_cam_button.visible = false
	if _drop_zoom_button != null:
		_drop_zoom_button.visible = false


## Open the full layout editor from the Controls/HUD settings screen or
## from the in-flight pause/quick-options drawer.
func open_layout_editor(close_preview_after: bool = false, on_closed: Callable = Callable(), force_safe_area: Variant = null) -> void:
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null and gfx.has_method("set_power_state"):
		gfx.call("set_power_state", 3) # PowerState.HUD_EDITOR
	_layout_close_preview_after = close_preview_after
	_layout_on_closed = on_closed
	_layout_was_enabled = enabled
	_layout_was_preview = _preview
	_layout_was_touch_mode = touch_mode
	_layout_prev_process_mode = process_mode
	if force_safe_area is bool:
		HudLayoutManagerScript.set_safe_area_frame_enabled(bool(force_safe_area), false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)
	visible = true
	if not enabled and not _preview:
		# Explicit access works with mouse input too, both in menu preview
		# and when launched from PauseMenu on desktop.
		var cur_scene := get_tree().current_scene if get_tree() != null else null
		var in_level := cur_scene != null and cur_scene.has_method("get_customizable_hud_elements")
		_preview = not in_level
		enabled = true
		touch_mode = true if _preview else _layout_was_touch_mode
		_layout()
		_reset_sticks()
		for button in [_pause_button, _drone_button, _flight_button, _setup_button, _drop_button, _drop_button_right, _fire_button,
				_drop_cam_button, _drop_zoom_button,
				_reset_button, _video_button, _mode_button, _more_button]:
			if button != null:
				button.visible = false
		if _more_panel != null:
			_more_panel.visible = false
	elif _preview:
		enabled = true
		touch_mode = true
		_layout()
		_reset_sticks()
	_on_layout_edit_pressed()


func get_layout_toolbar() -> Control:
	return _layout_toolbar


func _should_enable() -> bool:
	return OS.get_name() == "iOS" or OS.has_environment("TOUCH_CONTROLS") \
			or DisplayServer.is_touchscreen_available()


func _configured_input_mode() -> String:
	var g := get_node_or_null("/root/Global")
	if g != null and g.get("menu_settings") is Dictionary:
		var m := str((g.get("menu_settings") as Dictionary).get("touch_input_mode", "auto")).to_lower()
		if m in ["auto", "controller", "touch"]:
			return m
	return "auto"


func _set_configured_input_mode(mode: String) -> void:
	var clean := mode.to_lower()
	if not (clean in ["auto", "controller", "touch"]):
		clean = "auto"
	var g := get_node_or_null("/root/Global")
	if g != null and g.get("menu_settings") is Dictionary:
		g.menu_settings["touch_input_mode"] = clean
		if g.has_method("save_menu_settings"):
			g.save_menu_settings()


func _has_active_controller() -> bool:
	var elrs_live: bool = ElrsWifiInput.is_stream_active() if ElrsWifiInput.has_method("is_stream_active") \
			else ElrsWifiInput.valid
	return elrs_live or Controls.has_radio_sticks()


func _on_controller_connection(_device: int, _connected: bool) -> void:
	_sync_auto_input()


func _on_elrs_status(_status: String) -> void:
	_sync_auto_input()


func _on_elrs_connection_changed(_active: bool) -> void:
	_sync_auto_input()


func _sync_auto_input() -> void:
	if not enabled or _preview or _layout_editing or _configured_input_mode() != "auto":
		return
	var use_touch := not _has_active_controller()
	if touch_mode == use_touch:
		return
	touch_mode = use_touch
	_reset_sticks()
	Controls.reset_stick_filters()
	_update_mode_button()
	_drawer.queue_redraw()
	_sync_arm_button_state(true)
	mode_changed.emit(touch_mode)


func is_controller_locked() -> bool:
	return _configured_input_mode() == "controller"


func set_automatic_input() -> void:
	_set_configured_input_mode("auto")
	_sync_auto_input()
	_update_mode_button()


func set_controller_only(controller_only: bool) -> void:
	if controller_only:
		var elrs := get_node_or_null("/root/ElrsWifiInput")
		if elrs != null and elrs.has_method("ensure_started"):
			elrs.call("ensure_started", true)
		_set_configured_input_mode("controller")
		touch_mode = false
		_reset_sticks()
	else:
		# When no radio is connected, return to "auto" so sticks work right
		# away and still yield cleanly if an ELRS link comes online later.
		_set_configured_input_mode("touch" if _has_active_controller() else "auto")
		if enabled:
			touch_mode = true
			_reset_sticks()
	_update_mode_button()
	if _drawer != null:
		_drawer.queue_redraw()
	_sync_arm_button_state(true)
	mode_changed.emit(touch_mode)


func toggle_touch_sticks_preference() -> bool:
	var currently_touch := (not is_controller_locked()) and (touch_mode or not _has_active_controller())
	set_controller_only(currently_touch)
	return touch_mode


func _any_modal_menu_open() -> bool:
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene != null:
		for node_name in ["PauseMenu", "pause_menu", "OptionsMenu", "QuadSettingsMenu", "MobileMenu"]:
			var n := scene.get_node_or_null(node_name)
			if n is CanvasItem and (n as CanvasItem).visible:
				return true
		var pause_node = scene.get("pause_menu")
		if pause_node is CanvasItem and (pause_node as CanvasItem).visible:
			return true
		var brief = scene.get("_chain_brief")
		if brief is CanvasItem and (brief as CanvasItem).visible:
			return true
		var results = scene.get("_results")
		if results is CanvasItem and (results as CanvasItem).visible:
			return true
		var kc = scene.get("_kill_cam")
		if kc != null and is_instance_valid(kc) and kc.has_method("is_active") and bool(kc.call("is_active")):
			return true
		var sw = scene.get("_drone_switcher")
		if sw != null and is_instance_valid(sw) and sw.has_method("is_open") and bool(sw.call("is_open")):
			return true
	if tree != null:
		for kc_node in tree.get_nodes_in_group("recon_kill_cam"):
			if kc_node != null and is_instance_valid(kc_node) and kc_node.has_method("is_active") and bool(kc_node.call("is_active")):
				return true
		for sw_node in tree.get_nodes_in_group("mission_drone_switcher"):
			if sw_node != null and is_instance_valid(sw_node) and sw_node.has_method("is_open") and bool(sw_node.call("is_open")):
				return true
	return false


func set_enabled(value: bool) -> void:
	enabled = value
	visible = value
	set_process_input(value)
	if value:
		refresh_touch_settings()
		_layout()
		var cfg_mode := _configured_input_mode()
		if cfg_mode == "controller":
			var elrs := get_node_or_null("/root/ElrsWifiInput")
			if elrs != null and elrs.has_method("ensure_started"):
				elrs.call("ensure_started", true)
			touch_mode = false
		elif cfg_mode == "touch":
			touch_mode = true
		else:
			touch_mode = not _has_active_controller()
		var gs := get_node_or_null("/root/GameSettings")
		if gs != null:
			invert_roll = bool(gs.hud_config.get("touch_invert_roll", false))
			invert_pitch = bool(gs.hud_config.get("touch_invert_pitch", false))
		_reset_sticks()
		_update_mode_button()
		_refresh_more_panel_labels()
	else:
		_layout_editing = false
		_layout_drag_id = ""
		_layout_drag_pointer = NO_TOUCH
		layer = _layout_prev_layer
		_set_touch_buttons_mouse_filter(Control.MOUSE_FILTER_STOP)
		if _layout_editor_root != null:
			_layout_editor_root.visible = false
		_bar_open = false
		if _more_panel != null:
			_more_panel.visible = false
		if _setup_root != null and _setup_root.visible:
			_on_setup_close()
		_fire_pressed = false
		touch_mode = false
		_reset_sticks()
		if _drop_button != null:
			_drop_button.visible = false
		if _drop_button_right != null:
			_drop_button_right.visible = false
		if _fire_button != null:
			_fire_button.visible = false
		if _drop_cam_button != null:
			_drop_cam_button.visible = false
		if _drop_zoom_button != null:
			_drop_zoom_button.visible = false
	_sync_arm_button_state(true)
	mode_changed.emit(touch_mode)


func _make_top_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = "Touch" + text.capitalize().replace(" ", "") + "Button"
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", VoltThemeScript.STONE)
	b.add_theme_constant_override("outline_size", 0)
	b.button_down.connect(cb)
	_root.add_child(b)
	return b


func refresh_touch_settings() -> void:
	var g := get_node_or_null("/root/Global")
	if g != null and g.get("menu_settings") is Dictionary:
		var ms: Dictionary = g.get("menu_settings")
		_touch_floating_sticks = bool(ms.get("touch_floating_sticks", false))
		_touch_left_spring = bool(ms.get("touch_left_spring", false))
		_touch_sensitivity = clampf(float(ms.get("touch_sensitivity", 1.0)), 0.4, 1.6)
		_touch_expo = clampf(float(ms.get("touch_expo", 0.20)), 0.0, 0.85)
		_touch_deadzone = clampf(float(ms.get("touch_deadzone", 0.04)), 0.0, 0.15)
		_touch_smoothing = clampf(float(ms.get("touch_smoothing", 0.0)), 0.0, 0.35)
		_touch_ui_scale = HudLayoutManagerScript.get_global_scale()
		HudLayoutManagerScript.ensure_store()
		_touch_layout_positions.clear()
		for k in HudLayoutManagerScript.TOUCH_LEGACY_KEYS:
			var p: Variant = HudLayoutManagerScript.get_pos_norm(k)
			if p is Vector2:
				_touch_layout_positions[k] = p
		var saved_positions: Variant = ms.get("touch_layout_positions", {})
		if saved_positions is Dictionary:
			for key in (saved_positions as Dictionary).keys():
				var skey := str(key)
				if _touch_layout_positions.has(skey):
					continue
				var saved_position: Variant = (saved_positions as Dictionary)[key]
				if saved_position is Vector2:
					_touch_layout_positions[skey] = saved_position
	_refresh_more_panel_labels()


func _make_quick_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", VoltThemeScript.STONE)
	b.button_down.connect(cb)
	return b


func _build_more_panel() -> void:
	_more_panel = PanelContainer.new()
	_more_panel.name = "TouchMorePanel"
	_more_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_more_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.039, 0.039, 0.045, 0.96)
	sb.border_color = VoltThemeScript.YELLOW_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	_more_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_more_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_more_panel.add_child(vb)

	_more_panel_title = Label.new()
	_more_panel_title.text = _tx("ШВИДКІ ОПЦІЇ // HUD", "QUICK OPTIONS // HUD")
	_more_panel_title.add_theme_font_override("font", VoltThemeScript.font_mono())
	_more_panel_title.add_theme_font_size_override("font_size", 11)
	_more_panel_title.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	vb.add_child(_more_panel_title)

	var sep := ColorRect.new()
	sep.color = Color(1.0, 0.882, 0.0, 0.22)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sep)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(grid)

	_float_button = _make_quick_btn(_tx("ПЛАВ. СТІК: ВИКЛ", "FLOATING STICK: OFF"), _on_toggle_floating_sticks)
	_float_button.name = "TouchFloatingButton"
	grid.add_child(_float_button)

	_spring_button = _make_quick_btn(_tx("ГАЗ: КЛАСИК", "THROTTLE: CLASSIC"), _on_toggle_left_spring)
	_spring_button.name = "TouchSpringButton"
	grid.add_child(_spring_button)

	_tilt_down_button = _make_quick_btn(_tx("КАМЕРА -5°", "CAMERA -5°"), _adjust_camera_tilt.bind(-5.0))
	_tilt_down_button.name = "TouchTiltDownButton"
	grid.add_child(_tilt_down_button)

	_tilt_up_button = _make_quick_btn(_tx("КАМЕРА +5°", "CAMERA +5°"), _adjust_camera_tilt.bind(5.0))
	_tilt_up_button.name = "TouchTiltUpButton"
	grid.add_child(_tilt_up_button)

	_flight_button = _make_quick_btn(_tx("РЕЖИМ: ANGLE", "MODE: ANGLE"), _on_flight_pressed)
	_flight_button.name = "TouchFlightModeButton"
	grid.add_child(_flight_button)

	_mode_button = _make_quick_btn(_tx("ВВІД: СЕНСОР", "INPUT: TOUCH"), _on_mode_pressed)
	_mode_button.name = "TouchModeButton"
	grid.add_child(_mode_button)

	_video_button = _make_quick_btn(_tx("ВІДЕО", "VIDEO"), _on_action_pressed.bind("cycle_video_mode"))
	_video_button.name = "TouchVideoButton"
	grid.add_child(_video_button)

	var rain_lens_on := bool(GameSettings.hud_config.get("rain_lens_fx", true))
	_rain_lens_button = _make_quick_btn(
			_tx("ЛІНЗА ДОЩ: %s" % ("ВКЛ" if rain_lens_on else "ВИКЛ"),
					"RAIN LENS: %s" % ("ON" if rain_lens_on else "OFF")),
			_on_toggle_rain_lens)
	_rain_lens_button.name = "TouchRainLensButton"
	grid.add_child(_rain_lens_button)

	_panel_menu_button = _make_quick_btn(_tx("МЕНЮ / ПАУЗА", "MENU / PAUSE"), _on_pause_pressed)
	_panel_menu_button.name = "TouchPanelMenuButton"
	vb.add_child(_panel_menu_button)

	_layout_button = _make_quick_btn(
			_tx("НАЛАШТУВАТИ ЕКРАН", "CUSTOMIZE TOUCH LAYOUT"),
			open_layout_editor)
	_layout_button.name = "TouchLayoutButton"
	vb.add_child(_layout_button)


func _refresh_more_panel_labels() -> void:
	if _float_button != null and is_instance_valid(_float_button):
		_float_button.text = _tx(
				"ПЛАВ. СТІК: ВКЛ" if _touch_floating_sticks else "ПЛАВ. СТІК: ВИКЛ",
				"FLOATING STICK: ON" if _touch_floating_sticks else "FLOATING STICK: OFF")
	if _spring_button != null and is_instance_valid(_spring_button):
		_spring_button.text = _tx(
				"ГАЗ: ПРУЖИНА" if _touch_left_spring else "ГАЗ: КЛАСИК",
				"THROTTLE: SPRING" if _touch_left_spring else "THROTTLE: CLASSIC")
	if _rain_lens_button != null and is_instance_valid(_rain_lens_button):
		var lens_on := bool(GameSettings.hud_config.get("rain_lens_fx", true))
		_rain_lens_button.text = _tx(
				"ЛІНЗА ДОЩ: %s" % ("ВКЛ" if lens_on else "ВИКЛ"),
				"RAIN LENS: %s" % ("ON" if lens_on else "OFF"))
	_style_more_panel_buttons()


func _style_more_panel_buttons() -> void:
	for b in [_float_button, _spring_button, _tilt_down_button, _tilt_up_button,
			_flight_button, _mode_button, _video_button,
			_rain_lens_button, _panel_menu_button, _layout_button]:
		if b == null or not is_instance_valid(b):
			continue
		var variant := "secondary"
		if b == _panel_menu_button:
			variant = "stone"
		elif (b == _float_button and _touch_floating_sticks) \
				or (b == _spring_button and _touch_left_spring) \
				or (b == _mode_button and touch_mode) \
				or (b == _layout_button and _layout_editing) \
				or (b == _rain_lens_button \
						and bool(GameSettings.hud_config.get("rain_lens_fx", true))):
			variant = "active_soft"
		VoltThemeScript.apply_button_variant(b, variant, 8)


func _build_layout_editor() -> void:
	_layout_editor_root = Control.new()
	_layout_editor_root.name = "TouchLayoutEditor"
	_layout_editor_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_editor_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout_editor_root.process_mode = Node.PROCESS_MODE_ALWAYS
	_layout_editor_root.visible = false
	_root.add_child(_layout_editor_root)

	# Place PreviewBackdrop at index 0 of _root (STRICTLY BEHIND all buttons, sticks & OSD)
	# so editing controls are never darkened by an overlay curtain.
	_layout_preview_bg = Control.new()
	_layout_preview_bg.name = "PreviewBackdrop"
	_layout_preview_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_preview_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout_preview_bg.visible = false
	_layout_preview_bg.draw.connect(_on_preview_backdrop_draw)
	_root.add_child(_layout_preview_bg)
	_root.move_child(_layout_preview_bg, 0)

	_layout_preview_osd_root = Control.new()
	_layout_preview_osd_root.name = "PreviewOsdRoot"
	_layout_preview_osd_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_preview_osd_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout_editor_root.add_child(_layout_preview_osd_root)
	_build_preview_osd_mocks()

	var tb := HudEditorToolbarScript.new()
	_layout_toolbar = tb
	_layout_editor_root.add_child(_layout_toolbar)
	_layout_editor_title = tb.title_label
	_layout_editor_hint = tb.hint_label
	_layout_scale_label = tb.scale_label
	_layout_scale_slider = tb.scale_slider
	_layout_reset_button = tb.reset_button
	_layout_done_button = tb.done_button

	tb.target_mode_changed.connect(_on_toolbar_target_mode_changed)
	tb.scale_changed.connect(_on_toolbar_scale_changed)
	tb.scale_committed.connect(func(): _on_layout_scale_drag_ended(true))
	tb.opacity_changed.connect(_on_toolbar_opacity_changed)
	tb.opacity_committed.connect(_save_touch_layout)
	tb.reset_element_pressed.connect(_on_layout_reset_element_pressed)
	tb.reset_all_pressed.connect(_on_layout_reset_pressed)
	tb.done_pressed.connect(_on_layout_done_pressed)
	tb.profile_selected.connect(_on_toolbar_profile_selected)
	tb.safe_area_toggled.connect(_on_toolbar_safe_area_toggled)
	if tb.has_signal("cycle_element_requested"):
		tb.connect("cycle_element_requested", _on_toolbar_cycle_element)
	_update_layout_scale_label()


func _on_preview_backdrop_draw() -> void:
	if _layout_preview_bg == null or not _layout_editing:
		return
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	var has_live := cur_scene != null and cur_scene.has_method("get_customizable_hud_elements")
	var sz := _layout_preview_bg.size
	if has_live:
		_layout_preview_bg.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.03, 0.04, 0.08), true)
		return
	# Clean bright tactical sky/ground blueprint backdrop (behind all controls)
	_layout_preview_bg.draw_rect(Rect2(Vector2.ZERO, Vector2(sz.x, sz.y * 0.52)), Color(0.11, 0.16, 0.24, 0.96), true)
	_layout_preview_bg.draw_rect(Rect2(Vector2(0.0, sz.y * 0.52), Vector2(sz.x, sz.y * 0.48)), Color(0.09, 0.12, 0.11, 0.96), true)
	var grid_col := Color(0.55, 0.78, 0.92, 0.10)
	var step := 64.0
	var gx := step
	while gx < sz.x:
		_layout_preview_bg.draw_line(Vector2(gx, 0.0), Vector2(gx, sz.y), grid_col, 1.0)
		gx += step
	var gy := step
	while gy < sz.y:
		_layout_preview_bg.draw_line(Vector2(0.0, gy), Vector2(sz.x, gy), grid_col, 1.0)
		gy += step
	var mid := sz * 0.5
	var horizon_col := Color(0.45, 0.90, 1.0, 0.30)
	_layout_preview_bg.draw_line(Vector2(mid.x - 180.0, mid.y), Vector2(mid.x - 24.0, mid.y), horizon_col, 1.5, true)
	_layout_preview_bg.draw_line(Vector2(mid.x + 24.0, mid.y), Vector2(mid.x + 180.0, mid.y), horizon_col, 1.5, true)
	_layout_preview_bg.draw_line(Vector2(mid.x, mid.y - 54.0), Vector2(mid.x, mid.y - 16.0), horizon_col, 1.5, true)
	_layout_preview_bg.draw_line(Vector2(mid.x, mid.y + 16.0), Vector2(mid.x, mid.y + 54.0), horizon_col, 1.5, true)
	_layout_preview_bg.draw_arc(mid, 14.0, 0.0, TAU, 32, Color(1.0, 0.88, 0.25, 0.42), 1.5, true)


func _build_preview_osd_mocks() -> void:
	if _layout_preview_osd_root == null:
		return
	_layout_preview_osd_nodes.clear()
	var specs := [
		["fpv_telem_left", "60 FPS · ACRO\nГРІМ-7 · FPV", Vector2(236.0, 50.0)],
		["fpv_mission", "СЕКТОР · 0/4 ЦІЛІ\nПРОГРЕС: 25%", Vector2(232.0, 74.0)],
		["fpv_telem_right", "24.6V · 4.10V\nLQ 100% · 420 м", Vector2(236.0, 50.0)],
		["fpv_top_banner", "СТАТУС / ПІДКАЗКА ПОЛЬОТУ", Vector2(320.0, 44.0)],
		["fpv_wind", "ВІТЕР: 4 м/с · ПН-ЗХ", Vector2(220.0, 28.0)],
		["fpv_combat_stats", "TGT 4/6 · DROP 2/2\nSCR 0350 · HP 100", Vector2(210.0, 82.0)],
		["fpv_flight_mode", "MODE: ACRO", Vector2(126.0, 28.0)],
		["fpv_rpm", "M1 18k · M2 18k\nM3 18k · M4 18k", Vector2(168.0, 68.0)],
		["fpv_stick_viz", "STICK VIZ // OSD", Vector2(210.0, 66.0)],
	]
	for spec in specs:
		var id: String = spec[0]
		var txt: String = spec[1]
		var min_sz: Vector2 = spec[2]
		var p := PanelContainer.new()
		p.name = "Mock_" + id
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.custom_minimum_size = min_sz
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.06, 0.07, 0.78)
		sb.border_color = Color(0.45, 0.85, 0.95, 0.55)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		p.add_theme_stylebox_override("panel", sb)
		var lbl := Label.new()
		lbl.text = txt
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
		p.add_child(lbl)
		_layout_preview_osd_root.add_child(p)
		_layout_preview_osd_nodes[id] = p


func _layout_preview_osd() -> void:
	if _layout_preview_osd_root == null:
		return
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	var has_live := cur_scene != null and cur_scene.has_method("get_customizable_hud_elements")
	_layout_preview_osd_root.visible = _layout_editing and not has_live
	if _layout_preview_bg != null:
		_layout_preview_bg.visible = _layout_editing
		_layout_preview_bg.queue_redraw()
	if not _layout_preview_osd_root.visible:
		return
	var vp := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 590.0)
	if vp.x < 10.0 or vp.y < 10.0:
		return
	var safe := _hud_safe_vector(vp)
	for id in _layout_preview_osd_nodes.keys():
		var ctrl := _layout_preview_osd_nodes[id] as Control
		var spec := HudLayoutManagerScript.get_default_osd_spec(id, vp, safe)
		HudLayoutManagerScript.apply_to_control(
			ctrl, id,
			spec.get("rect", Rect2(100, 100, 200, 40)) as Rect2,
			vp, safe,
			spec.get("pivot", Vector2.ZERO) as Vector2
		)


func _set_touch_buttons_mouse_filter(mode: Control.MouseFilter) -> void:
	for btn in [_pause_button, _more_button, _drone_button, _reset_button, _arm_button,
			_drop_button, _drop_button_right, _fire_button, _drop_cam_button, _drop_zoom_button]:
		if btn != null and is_instance_valid(btn):
			(btn as Control).mouse_filter = mode


func _on_layout_edit_pressed() -> void:
	if _layout_editing:
		return
	Haptics.trigger_ui_tap()
	_bar_open = false
	_layout_editing = true
	_layout_drag_id = ""
	_layout_drag_pointer = NO_TOUCH
	_layout_toolbar_pointer = NO_TOUCH
	_layout_selected_id = ""
	_layout_prev_layer = layer
	layer = 125
	if process_mode != Node.PROCESS_MODE_ALWAYS:
		_layout_prev_process_mode = process_mode
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var tree := get_tree()
	if tree != null and not _preview and not tree.paused:
		tree.paused = true
		_layout_paused_tree = true
	else:
		_layout_paused_tree = false
	_layout_preview_forced_buttons.clear()
	for btn in [_pause_button, _more_button, _drone_button, _reset_button, _arm_button, _drop_button, _drop_button_right, _fire_button, _drop_cam_button, _drop_zoom_button]:
		if btn != null and not btn.visible:
			_layout_preview_forced_buttons.append(btn)
			btn.visible = true
	_set_touch_buttons_mouse_filter(Control.MOUSE_FILTER_IGNORE)
	var cur_scene := tree.current_scene if tree != null else null
	if cur_scene != null and cur_scene.has_method("set_hud_edit_preview"):
		cur_scene.call("set_hud_edit_preview", true)
	_apply_top_bar_visibility()
	_sync_payload_buttons()
	if _layout_editor_root != null:
		_layout_editor_root.visible = true
	if _layout_toolbar != null:
		_layout_toolbar.call("reset_toolbar_placement")
		_layout_toolbar.call("refresh_labels")
		_layout_toolbar.call("sync_state", "", true)
	_update_layout_scale_label()
	_layout()
	_layout_preview_osd()
	if _layout_preview_bg != null:
		_layout_preview_bg.queue_redraw()
	if _drawer != null:
		_drawer.queue_redraw()
	_show_toast(_tx("ПЕРЕТЯГНІТЬ СТІКИ, КНОПКИ АБО OSD", "DRAG STICKS, BUTTONS OR OSD"))


func _on_toolbar_profile_selected(pid: String) -> void:
	refresh_touch_settings()
	_layout()
	_layout_preview_osd()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")
	if _drawer != null:
		_drawer.queue_redraw()
	_show_toast(_tx("ПРОФІЛЬ: %s" % HudLayoutManagerScript.get_profile_label(pid),
			"PROFILE: %s" % HudLayoutManagerScript.get_profile_label(pid)))


func _on_toolbar_safe_area_toggled(enabled_flag: bool) -> void:
	_layout()
	_layout_preview_osd()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")
	if _drawer != null:
		_drawer.queue_redraw()
	_show_toast(_tx("iPHONE SAFE AREA: %s" % ("ВКЛ" if enabled_flag else "ВИКЛ"),
			"iPHONE SAFE AREA: %s" % ("ON" if enabled_flag else "OFF")))


func _on_layout_done_pressed() -> void:
	if not _layout_editing:
		return
	var close_preview := _layout_close_preview_after
	var on_closed := _layout_on_closed
	_layout_close_preview_after = false
	_layout_on_closed = Callable()
	_layout_editing = false
	_layout_drag_id = ""
	_layout_drag_pointer = NO_TOUCH
	_layout_toolbar_pointer = NO_TOUCH
	_layout_selected_id = ""
	layer = _layout_prev_layer
	_set_touch_buttons_mouse_filter(Control.MOUSE_FILTER_STOP)
	if _layout_editor_root != null:
		_layout_editor_root.visible = false
	if _layout_preview_bg != null:
		_layout_preview_bg.visible = false
	for btn in _layout_preview_forced_buttons:
		if btn != null and is_instance_valid(btn):
			(btn as Control).visible = false
	_layout_preview_forced_buttons.clear()
	if _preview and _arm_button != null:
		_arm_button.visible = false
	var tree := get_tree()
	var cur_scene := tree.current_scene if tree != null else null
	if cur_scene != null and cur_scene.has_method("set_hud_edit_preview"):
		cur_scene.call("set_hud_edit_preview", false)
	_save_touch_layout()
	_reset_sticks()
	_apply_top_bar_visibility()
	_layout()
	_sync_payload_buttons()
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")
		cur_scene.call_deferred("apply_hud_customization")
	if _drawer != null:
		_drawer.queue_redraw()
	_show_toast(_tx("РОЗКЛАДКУ HUD ЗБЕРЕЖЕНО", "HUD LAYOUT SAVED"))
	if _layout_paused_tree and tree != null:
		tree.paused = false
		_layout_paused_tree = false
	if close_preview and _preview:
		set_menu_preview(false)
	elif not close_preview and not _layout_was_enabled and not _layout_was_preview:
		_preview = false
		touch_mode = _layout_was_touch_mode
		process_mode = Node.PROCESS_MODE_INHERIT
		set_enabled(false)
	else:
		process_mode = _layout_prev_process_mode
	layout_editor_closed.emit()
	var gfx_done := get_node_or_null("/root/Graphics")
	if gfx_done != null and gfx_done.has_method("set_power_state"):
		var in_flight := cur_scene != null and cur_scene.has_method("get_customizable_hud_elements")
		if tree != null and tree.paused:
			gfx_done.call("set_power_state", 2) # PowerState.PAUSE
		elif in_flight:
			gfx_done.call("set_power_state", 0) # PowerState.FLIGHT
		else:
			gfx_done.call("set_power_state", 1) # PowerState.MENU
	if on_closed.is_valid():
		on_closed.call()


func _on_layout_reset_element_pressed() -> void:
	if _layout_selected_id.is_empty():
		return
	HudLayoutManagerScript.reset_element(_layout_selected_id, false)
	_touch_layout_positions.erase(_layout_selected_id)
	_save_touch_layout()
	_layout()
	_layout_preview_osd()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")
	if _layout_toolbar != null:
		_layout_toolbar.call("sync_state", _layout_selected_id, false)
	if _drawer != null:
		_drawer.queue_redraw()
	_show_toast(_tx("ЕЛЕМЕНТ СКИНУТО", "ITEM RESET"))


func _on_layout_reset_pressed() -> void:
	_touch_layout_positions.clear()
	_touch_ui_scale = 1.0
	HudLayoutManagerScript.reset_all(false)
	if _layout_toolbar != null:
		_layout_toolbar.call("sync_state", _layout_selected_id, _layout_selected_id.is_empty() or bool(_layout_toolbar.call("is_global_mode")))
	elif _layout_scale_slider != null:
		_layout_scale_slider.set_value_no_signal(_touch_ui_scale)
	_update_layout_scale_label()
	_layout()
	_layout_preview_osd()
	_save_touch_layout()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")
	if _drawer != null:
		_drawer.queue_redraw()
	_show_toast(_tx("СТАНДАРТНУ РОЗКЛАДКУ ВІДНОВЛЕНО",
				"DEFAULT LAYOUT RESTORED"))


func _on_toolbar_target_mode_changed(is_global: bool) -> void:
	# "ALL HUD" mode edits global scale/opacity only: a stale per-element
	# selection would silently redirect later slider changes to that item.
	if is_global:
		_layout_selected_id = ""
	if _drawer != null:
		_drawer.queue_redraw()


func _on_toolbar_scale_changed(value: float, is_global: bool) -> void:
	if is_global or _layout_selected_id.is_empty():
		_on_layout_scale_changed(value)
	else:
		HudLayoutManagerScript.set_element_scale(_layout_selected_id, value, false)
		_layout()
		_layout_preview_osd()
		var cur_scene := get_tree().current_scene if get_tree() != null else null
		if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
			cur_scene.call("apply_hud_customization")
		if _drawer != null:
			_drawer.queue_redraw()


func _on_toolbar_opacity_changed(value: float, is_global: bool) -> void:
	if is_global or _layout_selected_id.is_empty():
		HudLayoutManagerScript.set_global_opacity(value, false)
	else:
		HudLayoutManagerScript.set_element_opacity(_layout_selected_id, value, false)
	_layout()
	_layout_preview_osd()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")
	if _drawer != null:
		_drawer.queue_redraw()


func _on_layout_scale_changed(value: float) -> void:
	_touch_ui_scale = clampf(value, HudLayoutManagerScript.MIN_GLOBAL_SCALE, HudLayoutManagerScript.MAX_GLOBAL_SCALE)
	HudLayoutManagerScript.set_global_scale(_touch_ui_scale, false)
	_update_layout_scale_label()
	_layout()
	_layout_preview_osd()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
		cur_scene.call("apply_hud_customization")
	if _drawer != null:
		_drawer.queue_redraw()


func _on_layout_scale_drag_ended(value_changed: bool) -> void:
	if value_changed:
		_save_touch_layout()


func _update_layout_scale_label() -> void:
	if _layout_scale_label != null:
		var val := _layout_scale_slider.value if _layout_scale_slider != null else _touch_ui_scale
		_layout_scale_label.text = _tx("РОЗМІР %d%%", "SIZE %d%%") \
				% int(roundf(val * 100.0))


func _on_toggle_floating_sticks() -> void:
	Haptics.trigger_ui_tap()
	_touch_floating_sticks = not _touch_floating_sticks
	var g := get_node_or_null("/root/Global")
	if g != null and g.get("menu_settings") is Dictionary:
		g.menu_settings["touch_floating_sticks"] = _touch_floating_sticks
		if g.has_method("save_menu_settings"):
			g.save_menu_settings()
	if not _touch_floating_sticks and _left_index == NO_TOUCH and _right_index == NO_TOUCH:
		_left_center = _left_anchor
		_right_center = _right_anchor
		if _drawer != null:
			_drawer.queue_redraw()
	_refresh_more_panel_labels()
	_show_toast(_tx(
			"ПЛАВАЮЧИЙ СТІК: %s" % ("ВКЛ" if _touch_floating_sticks else "ВИКЛ"),
			"FLOATING STICK: %s" % ("ON" if _touch_floating_sticks else "OFF")))


func _on_toggle_left_spring() -> void:
	Haptics.trigger_ui_tap()
	_touch_left_spring = not _touch_left_spring
	var g := get_node_or_null("/root/Global")
	if g != null and g.get("menu_settings") is Dictionary:
		g.menu_settings["touch_left_spring"] = _touch_left_spring
		if g.has_method("save_menu_settings"):
			g.save_menu_settings()
	if _left_index == NO_TOUCH:
		if _touch_left_spring:
			throttle = 0.45
			_left_knob = Vector2.ZERO
		else:
			_left_knob = Vector2(0.0, (0.5 - throttle) * 2.0 * _left_radius)
		if _drawer != null:
			_drawer.queue_redraw()
	_refresh_more_panel_labels()
	_show_toast(_tx(
			"ЛІВИЙ СТІК: %s" % ("ПРУЖИНА (ANGLE)" if _touch_left_spring else "КЛАСИК 0-100%"),
			"LEFT STICK: %s" % ("SPRING (ANGLE)" if _touch_left_spring else "CLASSIC 0-100%")))


func _on_toggle_rain_lens() -> void:
	Haptics.trigger_ui_tap()
	var lens_on := not bool(GameSettings.hud_config.get("rain_lens_fx", true))
	GameSettings.hud_config["rain_lens_fx"] = lens_on
	GameSettings.save_hud_config()
	GameSettings.hud_config_updated.emit()
	_refresh_more_panel_labels()
	_show_toast(_tx(
			"ЛІНЗА ДОЩ: %s" % ("ВКЛ" if lens_on else "ВИКЛ"),
			"RAIN LENS: %s" % ("ON" if lens_on else "OFF")))


func _adjust_camera_tilt(delta_deg: float) -> void:
	Haptics.trigger_ui_tap()
	var scene := get_tree().current_scene
	var fpv: Camera3D = null
	if scene != null:
		var cam = scene.get("camera")
		if cam is Camera3D and cam.name == "FPVCamera":
			fpv = cam as Camera3D
		if fpv == null:
			var drone := scene.get_node_or_null("Drone")
			if drone != null:
				fpv = drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv == null:
		var vp := get_viewport()
		var c := vp.get_camera_3d() if vp != null else null
		if c != null and c.name == "FPVCamera":
			fpv = c
	var qs := get_node_or_null("/root/QuadSettings")
	if fpv != null:
		var new_pitch := clampf(fpv.rotation_degrees.x + delta_deg,
				GameSettings.MIN_CAMERA_TILT, GameSettings.MAX_CAMERA_TILT)
		fpv.rotation_degrees.x = new_pitch
		if fpv.has_meta("base_rot"):
			var br := fpv.get_meta("base_rot") as Vector3
			fpv.set_meta("base_rot", Vector3(new_pitch, br.y, br.z))
		if qs != null:
			qs.set("angle", int(roundf(new_pitch)))
		var gs := get_node_or_null("/root/GameSettings")
		if gs != null and gs.has_method("set_camera_tilt"):
			gs.call("set_camera_tilt", Global.drone_preset, new_pitch, true)
		if scene != null and scene.has_method("_on_camera_tilt_changed"):
			scene.call("_on_camera_tilt_changed", new_pitch)
		_show_toast(_tx("КАМЕРА: %+d°" % int(roundf(new_pitch)),
				"CAMERA: %+d°" % int(roundf(new_pitch))))
	else:
		var cur_q: int = (int(qs.get("angle")) if qs.get("angle") != null else 0) if qs != null else 0
		var next_q := clampi(cur_q + roundi(delta_deg),
				int(GameSettings.MIN_CAMERA_TILT), int(GameSettings.MAX_CAMERA_TILT))
		if qs != null:
			qs.set("angle", next_q)
		_show_toast(_tx("КАМЕРА: %+d°" % next_q, "CAMERA: %+d°" % next_q))


func _on_more_pressed() -> void:
	Haptics.trigger_ui_tap()
	_bar_open = not _bar_open
	refresh_touch_settings()
	_sync_flight_mode_label()
	_apply_top_bar_visibility()
	_layout()
	if _bar_open and _more_panel != null and is_instance_valid(_more_panel):
		VoltThemeScript.animate_pop_in(_more_panel, 0.16)


func _apply_top_bar_visibility() -> void:
	var live := enabled and (not _preview or _layout_editing)
	if _pause_button != null:
		_pause_button.visible = live
	if _drone_button != null:
		var cur_scene := get_tree().current_scene if get_tree() != null else null
		_drone_button.visible = live and (_layout_editing or (cur_scene != null and cur_scene.has_method("open_drone_switcher")))
	if _more_button != null:
		_more_button.visible = live
	if _reset_button != null:
		_reset_button.visible = live
	var open := live and _bar_open
	if _more_panel != null:
		_more_panel.visible = open
	if _more_button != null:
		_apply_button_style()
	for b in [_flight_button, _setup_button, _video_button, _mode_button]:
		if b != null:
			b.visible = open


func _hud_safe_vector(vs: Vector2) -> Vector4:
	return HudLayoutManagerScript.get_safe_insets(vs)


func _stick_radius(left: bool) -> float:
	return _left_radius if left else _right_radius


func _layout() -> void:
	if _root == null or _drawer == null:
		return
	var vs := get_viewport().get_visible_rect().size
	if vs.x < 2.0 or vs.y < 2.0:
		return
	_root.position = Vector2.ZERO
	_root.size = vs
	_drawer.position = Vector2.ZERO
	_drawer.size = vs
	if _layout_editor_root != null:
		_layout_editor_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _layout_preview_bg != null:
		_layout_preview_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if _layout_editing:
			_layout_preview_bg.queue_redraw()
	var notch := _hud_safe_vector(vs)
	var scale := HudLayoutManagerScript.get_global_scale()
	_touch_ui_scale = scale
	if _preview and not _layout_editing:
		_radius = clampf(minf(vs.x, vs.y) * 0.145 * scale, 64.0, 225.0)
		_left_radius = clampf(_radius * HudLayoutManagerScript.get_element_scale("left"), 56.0, 280.0)
		_right_radius = clampf(_radius * HudLayoutManagerScript.get_element_scale("right"), 56.0, 280.0)
		var preview_bottom := vs.y - 16.0 - notch.w
		var left_default := Vector2(_left_radius + 34.0 + notch.x, preview_bottom - _left_radius)
		var right_default := Vector2(vs.x - _right_radius - 34.0 - notch.z, preview_bottom - _right_radius)
		_left_anchor = _clamp_stick_center(true,
				_saved_layout_center("left", left_default, vs), vs, notch)
		_right_anchor = _clamp_stick_center(false,
				_saved_layout_center("right", right_default, vs), vs, notch)
	else:
		_radius = clampf(minf(vs.x, vs.y) * 0.20 * scale, 68.0, 360.0)
		_left_radius = clampf(_radius * HudLayoutManagerScript.get_element_scale("left"), 60.0, 420.0)
		_right_radius = clampf(_radius * HudLayoutManagerScript.get_element_scale("right"), 60.0, 420.0)
		var bottom := vs.y - maxf(32.0, notch.w + 10.0)
		var left_default := Vector2(maxf(vs.x * 0.22, _left_radius + notch.x + 14.0),
				bottom - _left_radius)
		var right_default := Vector2(minf(vs.x * 0.78,
				vs.x - _right_radius - notch.z - 14.0), bottom - _right_radius)
		_left_anchor = _clamp_stick_center(true,
				_saved_layout_center("left", left_default, vs), vs, notch)
		_right_anchor = _clamp_stick_center(false,
				_saved_layout_center("right", right_default, vs), vs, notch)
	if _left_index == NO_TOUCH:
		_left_center = _left_anchor
	if _right_index == NO_TOUCH:
		_right_center = _right_anchor

	var side_x := 18.0 + notch.x
	var menu_scale := HudLayoutManagerScript.get_effective_scale("menu")
	var opt_scale := HudLayoutManagerScript.get_effective_scale("options")
	var drone_scale := HudLayoutManagerScript.get_effective_scale("drone")
	var compact_h := vs.y <= 640.0
	var base_top_h := 40.0 if compact_h else 54.0
	var base_sub_h := 36.0 if compact_h else 48.0
	var base_top_w := 118.0 if compact_h else 132.0
	var menu_w := base_top_w * menu_scale
	var menu_h := base_top_h * menu_scale
	var more_w := base_top_w * opt_scale
	var more_h := base_sub_h * opt_scale
	var stick_clearance_y := _left_anchor.y - _left_radius - menu_h - more_h - 14.0
	var min_side_y := notch.y + ((188.0 if compact_h else 196.0) * scale)
	var safe_top_y := notch.y + 8.0
	var max_side_y := maxf(safe_top_y, stick_clearance_y)
	var side_y := clampf(min_side_y, safe_top_y, max_side_y)
	if _pause_button != null and _more_button != null:
		_pause_button.size = Vector2(menu_w, menu_h)
		_more_button.size = Vector2(more_w, more_h)
		var menu_center_default := Vector2(side_x + menu_w * 0.5, side_y + menu_h * 0.5)
		var more_center_default := Vector2(side_x + more_w * 0.5,
				side_y + menu_h + 6.0 * scale + more_h * 0.5)
		var menu_center := _clamp_layout_button_center(
				_saved_layout_center("menu", menu_center_default, vs), _pause_button.size, vs, notch)
		var more_center := _clamp_layout_button_center(
				_saved_layout_center("options", more_center_default, vs), _more_button.size, vs, notch)
		_pause_button.position = menu_center - _pause_button.size * 0.5
		_more_button.position = more_center - _more_button.size * 0.5
		_pause_button.add_theme_font_size_override("font_size", maxi(10, int(roundf((18.0 if compact_h else 22.0) * menu_scale))))
		_more_button.add_theme_font_size_override("font_size", maxi(10, int(roundf((18.0 if compact_h else 22.0) * opt_scale))))
		_pause_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("menu")
		_more_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("options")
	if _drone_button != null:
		_drone_button.size = Vector2(base_top_w * drone_scale, base_top_h * drone_scale)
		var drone_center_default := Vector2(side_x + menu_w + 10.0 * scale + _drone_button.size.x * 0.5,
				side_y + _drone_button.size.y * 0.5)
		var drone_center := _clamp_layout_button_center(
				_saved_layout_center("drone", drone_center_default, vs), _drone_button.size, vs, notch)
		_drone_button.position = drone_center - _drone_button.size * 0.5
		_drone_button.add_theme_font_size_override("font_size", maxi(10, int(roundf((17.0 if compact_h else 20.0) * drone_scale))))
		_drone_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("drone")
	if _reset_button != null:
		var reset_scale := HudLayoutManagerScript.get_effective_scale("reset")
		_reset_button.size = Vector2(base_top_w * reset_scale, base_sub_h * reset_scale)
		var reset_center_default := Vector2(side_x + more_w + 10.0 * scale + _reset_button.size.x * 0.5,
				side_y + menu_h + 6.0 * scale + _reset_button.size.y * 0.5)
		var reset_center := _clamp_layout_button_center(
				_saved_layout_center("reset", reset_center_default, vs), _reset_button.size, vs, notch)
		_reset_button.position = reset_center - _reset_button.size * 0.5
		_reset_button.add_theme_font_size_override("font_size", maxi(10, int(roundf((16.0 if compact_h else 18.0) * reset_scale))))
		_reset_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("reset")
	if _more_panel != null:
		var panel_w := clampf(352.0 * scale, 250.0, maxf(250.0, vs.x - notch.x - notch.z - 24.0))
		var min_panel_h := _more_panel.get_combined_minimum_size().y
		var max_panel_h := maxf(240.0, vs.y - notch.y - notch.w - 24.0)
		var panel_h := minf(maxf(min_panel_h, 290.0), max_panel_h)
		var panel_x := _more_button.position.x + _more_button.size.x + 10.0
		panel_x = clampf(panel_x, notch.x + 8.0, maxf(notch.x + 8.0, vs.x - notch.z - panel_w - 8.0))
		var panel_y := clampf(_more_button.position.y, notch.y + 8.0,
				maxf(notch.y + 8.0, vs.y - notch.w - panel_h - 8.0))
		_more_panel.position = Vector2(panel_x, panel_y)
		_more_panel.size = Vector2(panel_w, panel_h)
	_apply_top_bar_visibility()

	var arm_scale := HudLayoutManagerScript.get_effective_scale("arm")
	if _layout_editing or not _is_drone_armed():
		var arm_size := Vector2(220.0, 78.0) * arm_scale
		var arm_default := Vector2(vs.x * 0.5, vs.y - 131.0 * scale - notch.w)
		var arm_center := _clamp_layout_button_center(
				_saved_layout_center("arm", arm_default, vs), arm_size, vs, notch)
		_arm_button.position = arm_center - arm_size * 0.5
		_arm_button.size = arm_size
		_arm_button.add_theme_font_size_override("font_size", maxi(12, int(roundf(28.0 * arm_scale))))
		_arm_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("arm")
	_sync_arm_button_state(true)

	var base_drop_sz := clampf(_radius * 0.60, 56.0, 126.0)
	var drop_size := clampf(base_drop_sz * HudLayoutManagerScript.get_element_scale("drop"), 44.0, 180.0)
	var drop_control_size := Vector2.ONE * drop_size
	var drop_default := Vector2(_left_anchor.x + _left_radius + 24.0 * scale + drop_size * 0.5,
			_left_anchor.y)
	var drop_center := _clamp_layout_button_center(
			_saved_layout_center("drop", drop_default, vs), drop_control_size, vs, notch)
	_drop_button.position = drop_center - drop_control_size * 0.5
	_drop_button.size = drop_control_size
	_drop_button.add_theme_font_size_override("font_size", int(clampf(drop_size * 0.24, 12.0, 30.0)))
	_drop_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("drop")

	var drop_style := StyleBoxFlat.new()
	drop_style.bg_color = Color(0.055, 0.055, 0.065, 0.90)
	drop_style.border_color = VoltThemeScript.YELLOW
	drop_style.set_border_width_all(2)
	drop_style.set_corner_radius_all(int(drop_size * 0.5))
	var drop_pressed := drop_style.duplicate() as StyleBoxFlat
	drop_pressed.bg_color = Color(0.18, 0.16, 0.04, 0.96)
	var drop_left_style := drop_style
	var drop_left_pressed := drop_pressed
	var drop_right_style := drop_style
	var drop_right_pressed := drop_pressed
	if _is_dual_payload():
		drop_left_style = drop_style.duplicate() as StyleBoxFlat
		drop_left_style.border_color = VoltThemeScript.YELLOW
		drop_left_pressed = drop_left_style.duplicate() as StyleBoxFlat
		drop_left_pressed.bg_color = Color(0.18, 0.16, 0.04, 0.96)
		drop_right_style = drop_style.duplicate() as StyleBoxFlat
		drop_right_style.border_color = VoltThemeScript.DANGER
		drop_right_pressed = drop_right_style.duplicate() as StyleBoxFlat
		drop_right_pressed.bg_color = Color(0.32, 0.09, 0.08, 0.96)
	_drop_button.add_theme_stylebox_override("normal", drop_left_style)
	_drop_button.add_theme_stylebox_override("hover", drop_left_style)
	_drop_button.add_theme_stylebox_override("pressed", drop_left_pressed)
	_drop_button.add_theme_color_override("font_color", VoltThemeScript.YELLOW)

	if _drop_button_right != null:
		var dr_size := clampf(base_drop_sz * HudLayoutManagerScript.get_element_scale("drop_right"), 44.0, 180.0)
		var dr_ctrl_size := Vector2.ONE * dr_size
		var drop_r_default := Vector2(_right_anchor.x - _right_radius - 20.0 * scale - dr_size * 0.5,
				_right_anchor.y + 12.0)
		var drop_r_center := _clamp_layout_button_center(
				_saved_layout_center("drop_right", drop_r_default, vs), dr_ctrl_size, vs, notch)
		_drop_button_right.position = drop_r_center - dr_ctrl_size * 0.5
		_drop_button_right.size = dr_ctrl_size
		_drop_button_right.add_theme_font_size_override("font_size", int(clampf(dr_size * 0.24, 12.0, 28.0)))
		var dr_style := drop_right_style.duplicate() as StyleBoxFlat
		dr_style.set_corner_radius_all(int(dr_size * 0.5))
		var dr_pressed := drop_right_pressed.duplicate() as StyleBoxFlat
		dr_pressed.set_corner_radius_all(int(dr_size * 0.5))
		_drop_button_right.add_theme_stylebox_override("normal", dr_style)
		_drop_button_right.add_theme_stylebox_override("hover", dr_style)
		_drop_button_right.add_theme_stylebox_override("pressed", dr_pressed)
		_drop_button_right.add_theme_color_override("font_color",
				VoltThemeScript.DANGER if (_is_dual_payload() or _layout_editing) else VoltThemeScript.STONE)
		_drop_button_right.modulate.a = HudLayoutManagerScript.get_effective_opacity("drop_right")

	if _fire_button != null:
		var f_dim := clampf(base_drop_sz * 1.04 * HudLayoutManagerScript.get_element_scale("fire"), 48.0, 185.0)
		var fire_size := Vector2.ONE * f_dim
		var fire_default := Vector2(
				_right_anchor.x - _right_radius - 24.0 * scale - fire_size.x * 0.5,
				_right_anchor.y - _right_radius * 0.55 - fire_size.y * 0.35)
		var fire_center := _clamp_layout_button_center(
				_saved_layout_center("fire", fire_default, vs), fire_size, vs, notch)
		if not HudLayoutManagerScript.has_custom_pos("fire"):
			var min_clear := _right_radius + fire_size.x * 0.5 + 16.0 * scale
			var delta_r := fire_center - _right_anchor
			if delta_r.length() < min_clear:
				var push_dir := Vector2(-0.72, -0.69) if delta_r.length_squared() < 1.0 else delta_r.normalized()
				if push_dir.x > -0.25 and push_dir.y > -0.25:
					push_dir = Vector2(-0.72, -0.69)
				fire_center = _clamp_layout_button_center(_right_anchor + push_dir * min_clear, fire_size, vs, notch)
				if fire_center.distance_to(_right_anchor) < min_clear:
					var left_fallback := Vector2(_right_anchor.x - min_clear, _right_anchor.y - fire_size.y * 0.25)
					fire_center = _clamp_layout_button_center(left_fallback, fire_size, vs, notch)
		_fire_button.position = fire_center - fire_size * 0.5
		_fire_button.size = fire_size
		_fire_button.text = _tx("ВОГОНЬ", "FIRE")
		_fire_button.clip_text = false
		_fire_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_fire_button.add_theme_font_override("font", VoltThemeScript.font_display())
		_fire_button.add_theme_font_size_override("font_size",
				int(clampf(fire_size.x * 0.16, 10.0, 22.0)))
		_fire_button.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
		_fire_button.add_theme_color_override("font_hover_color", VoltThemeScript.YELLOW)
		_fire_button.add_theme_color_override("font_pressed_color", VoltThemeScript.DANGER)
		var fire_style := StyleBoxFlat.new()
		fire_style.bg_color = Color(0.05, 0.06, 0.08, 0.90)
		fire_style.border_color = VoltThemeScript.YELLOW
		fire_style.set_border_width_all(2)
		fire_style.set_corner_radius_all(int(fire_size.x * 0.5))
		var fire_pad := fire_size.x * 0.12
		fire_style.content_margin_left = fire_pad
		fire_style.content_margin_right = fire_pad
		fire_style.content_margin_top = 0.0
		fire_style.content_margin_bottom = 0.0
		var fire_pressed_style := fire_style.duplicate() as StyleBoxFlat
		fire_pressed_style.bg_color = Color(0.28, 0.08, 0.06, 0.96)
		fire_pressed_style.border_color = VoltThemeScript.DANGER
		_fire_button.add_theme_stylebox_override("normal", fire_style)
		_fire_button.add_theme_stylebox_override("hover", fire_style)
		_fire_button.add_theme_stylebox_override("pressed", fire_pressed_style)
		_fire_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("fire")

	_layout_drop_camera_buttons(base_drop_sz, scale, vs, notch)
	_sync_payload_buttons()
	if _toast != null:
		_toast.position = Vector2(vs.x * 0.5 - 330.0, 238.0 + notch.y)
		_toast.size = Vector2(660.0, 52.0)
	if _setup_root != null:
		_setup_root.position = Vector2.ZERO
		_setup_root.size = vs
	if _setup_panel != null:
		var pw := minf(vs.x - 80.0, 820.0)
		var ph := minf(vs.y - 80.0, 440.0)
		_setup_panel.size = Vector2(pw, ph)
		_setup_panel.position = (vs - Vector2(pw, ph)) * 0.5
	if _layout_editor_root != null:
		_layout_editor_root.position = Vector2.ZERO
		_layout_editor_root.set_deferred("size", vs)
	if _layout_toolbar != null and _layout_toolbar.has_method("fit_to_viewport"):
		_layout_toolbar.call("fit_to_viewport", vs, notch)
	_apply_button_style()
	_drawer.queue_redraw()


func _layout_drop_camera_buttons(drop_size: float, scale: float, vs: Vector2,
		notch: Vector4) -> void:
	if _drop_button == null or _drop_cam_button == null or _drop_zoom_button == null:
		return
	var cam_scale := HudLayoutManagerScript.get_effective_scale("drop_cam")
	var zoom_scale := HudLayoutManagerScript.get_effective_scale("drop_zoom")
	var base_w := clampf(drop_size * 1.05, 58.0, 124.0)
	var base_h := clampf(drop_size * 0.44, 26.0, 52.0)
	var cam_size := Vector2(base_w, base_h) * cam_scale
	var zoom_size := Vector2(base_w, base_h) * zoom_scale
	var gap := 6.0 * scale
	var drop_pos := _drop_button.position
	var drop_extent := _drop_button.size
	var stack_x := drop_pos.x + drop_extent.x * 0.5
	var zoom_default := Vector2(stack_x, drop_pos.y - gap - zoom_size.y * 0.5)
	var cam_default := Vector2(stack_x, zoom_default.y - gap - zoom_size.y * 0.5 - cam_size.y * 0.5)
	if cam_default.y - cam_size.y * 0.5 < notch.y + 8.0:
		cam_default = Vector2(stack_x, drop_pos.y + drop_extent.y + gap + cam_size.y * 0.5)
		zoom_default = Vector2(stack_x, cam_default.y + gap + cam_size.y * 0.5 + zoom_size.y * 0.5)
	var cam_center := _clamp_layout_button_center(
			_saved_layout_center("drop_cam", cam_default, vs), cam_size, vs, notch)
	var zoom_center := _clamp_layout_button_center(
			_saved_layout_center("drop_zoom", zoom_default, vs), zoom_size, vs, notch)
	_drop_cam_button.size = cam_size
	_drop_cam_button.position = cam_center - cam_size * 0.5
	_drop_zoom_button.size = zoom_size
	_drop_zoom_button.position = zoom_center - zoom_size * 0.5
	_drop_cam_button.add_theme_font_size_override("font_size",
			int(clampf(cam_size.y * 0.42, 10.0, 26.0)))
	_drop_zoom_button.add_theme_font_size_override("font_size",
			int(clampf(zoom_size.y * 0.48, 11.0, 28.0)))
	_drop_cam_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("drop_cam")
	_drop_zoom_button.modulate.a = HudLayoutManagerScript.get_effective_opacity("drop_zoom")
	_style_drop_camera_button(_drop_cam_button, _drop_cam_active_state)
	_style_drop_camera_button(_drop_zoom_button, _drop_zoom_2x_state)


func _style_drop_camera_button(button: Button, active: bool) -> void:
	if button == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.13, 0.04, 0.94) if active \
			else Color(0.055, 0.055, 0.065, 0.90)
	normal.border_color = VoltThemeScript.YELLOW if active else VoltThemeScript.YELLOW_BORDER
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(int(clampf(button.size.y * 0.5, 8.0, 26.0)))
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.20, 0.17, 0.04, 0.96)
	pressed.border_color = VoltThemeScript.YELLOW
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", pressed)


func _sync_drop_camera_button_state() -> void:
	if _drop_cam_button == null or _drop_zoom_button == null:
		return
	_drop_cam_button.text = _tx("ПРИЦІЛ", "CAM")
	var cam_active := _bomb_drop_camera_active()
	if cam_active != _drop_cam_active_state:
		_drop_cam_active_state = cam_active
		_style_drop_camera_button(_drop_cam_button, cam_active)
	_drop_cam_button.add_theme_color_override("font_color",
			VoltThemeScript.YELLOW if cam_active else VoltThemeScript.STONE)
	var zoomed := _bomb_cam_zoom_level() >= 2
	if zoomed != _drop_zoom_2x_state:
		_drop_zoom_2x_state = zoomed
		_style_drop_camera_button(_drop_zoom_button, zoomed)
	_drop_zoom_button.text = "2×"
	_drop_zoom_button.add_theme_color_override("font_color",
			VoltThemeScript.YELLOW if zoomed else VoltThemeScript.STONE)


func _bomb_drop_camera_active() -> bool:
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.has_method("is_bomb_drop_camera_active"):
		return bool(scene.call("is_bomb_drop_camera_active"))
	return false


func _bomb_cam_zoom_level() -> int:
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.has_method("get_bomb_cam_zoom_level"):
		return int(scene.call("get_bomb_cam_zoom_level"))
	return 1


func _saved_layout_center(element: String, default_center: Vector2, viewport_size: Vector2) -> Vector2:
	var saved: Variant = HudLayoutManagerScript.get_pos_norm(element)
	if not (saved is Vector2):
		saved = _touch_layout_positions.get(element, null)
	if saved is Vector2:
		var normalized := saved as Vector2
		if is_finite(normalized.x) and is_finite(normalized.y):
			return Vector2(normalized.x * viewport_size.x, normalized.y * viewport_size.y)
	return default_center


func _clamp_stick_center(left: bool, center: Vector2, viewport_size: Vector2,
		notch: Vector4) -> Vector2:
	var sr := _stick_radius(left)
	var min_x := sr + notch.x + 8.0
	var max_x := viewport_size.x - sr - notch.z - 8.0
	if left:
		max_x = minf(max_x, viewport_size.x * 0.48)
	else:
		min_x = maxf(min_x, viewport_size.x * 0.52)
	var min_y := notch.y + sr + 8.0
	var max_y := viewport_size.y - notch.w - sr - 8.0
	if max_x < min_x:
		var mid_x := viewport_size.x * (0.25 if left else 0.75)
		min_x = mid_x
		max_x = mid_x
	if max_y < min_y:
		var fallback_y := viewport_size.y * 0.72
		min_y = fallback_y
		max_y = fallback_y
	return Vector2(clampf(center.x, min_x, max_x), clampf(center.y, min_y, max_y))


func _clamp_layout_button_center(center: Vector2, control_size: Vector2,
		viewport_size: Vector2, notch: Vector4) -> Vector2:
	var half := control_size * 0.5
	var min_x := notch.x + half.x + 8.0
	var max_x := viewport_size.x - notch.z - half.x - 8.0
	var min_y := notch.y + half.y + 8.0
	var max_y := viewport_size.y - notch.w - half.y - 8.0
	if max_x < min_x:
		min_x = viewport_size.x * 0.5
		max_x = min_x
	if max_y < min_y:
		min_y = viewport_size.y * 0.5
		max_y = min_y
	return Vector2(clampf(center.x, min_x, max_x), clampf(center.y, min_y, max_y))


func _apply_button_style() -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.055, 0.065, 0.90)
	normal.border_color = VoltThemeScript.BORDER_STRONG
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(10)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.14, 0.13, 0.04, 0.96)
	pressed.border_color = VoltThemeScript.YELLOW
	for b in [_pause_button, _drone_button, _setup_button, _reset_button]:
		if b != null:
			b.add_theme_stylebox_override("normal", normal)
			b.add_theme_stylebox_override("hover", normal)
			b.add_theme_stylebox_override("pressed", pressed)
			b.add_theme_color_override("font_color", VoltThemeScript.STONE)
			b.add_theme_color_override("font_pressed_color", VoltThemeScript.YELLOW)
	if _more_button != null:
		if _bar_open:
			VoltThemeScript.apply_button_variant(_more_button, "primary", 10)
			if _more_button.icon != null:
				_more_button.icon = MenuIcons.icon_more(VoltThemeScript.TEXT_DARK, 22)
		else:
			_more_button.add_theme_stylebox_override("normal", normal)
			_more_button.add_theme_stylebox_override("hover", normal)
			_more_button.add_theme_stylebox_override("pressed", pressed)
			_more_button.add_theme_color_override("font_color", VoltThemeScript.STONE)
			if _more_button.icon != null:
				_more_button.icon = MenuIcons.icon_more(VoltThemeScript.STONE, 22)
	_style_more_panel_buttons()
	if _arm_button == null:
		return
	_sync_arm_button_state(true)


func _is_drone_armed() -> bool:
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene == null:
		return false
	var drone := scene.get_node_or_null("Drone")
	var fc = drone.get("flight_controller") if drone != null else null
	return fc != null and (fc.get("state_armed") == true)


func _apply_arm_button_layout_and_style(is_armed: bool) -> void:
	if _arm_button == null:
		return
	var vp := get_viewport()
	var vs := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
	if vs.x < 2.0 or vs.y < 2.0:
		vs = Vector2(1280.0, 720.0)
	var notch := _hud_safe_vector(vs)
	var scale := HudLayoutManagerScript.get_global_scale()
	var arm_scale := HudLayoutManagerScript.get_effective_scale("arm")
	var base_op := HudLayoutManagerScript.get_effective_opacity("arm")
	if not is_armed or _layout_editing:
		var arm_size := Vector2(220.0, 78.0) * arm_scale
		var arm_default := Vector2(vs.x * 0.5, vs.y - 131.0 * scale - notch.w)
		var arm_center := _clamp_layout_button_center(
				_saved_layout_center("arm", arm_default, vs), arm_size, vs, notch)
		_arm_button.position = arm_center - arm_size * 0.5
		_arm_button.size = arm_size
		_arm_button.text = _tx("ARM", "ARM")
		VoltThemeScript.apply_button_variant(_arm_button, "primary", 12)
		_arm_button.add_theme_font_override("font", VoltThemeScript.font_display())
		_arm_button.add_theme_font_size_override("font_size", maxi(12, int(roundf(28.0 * arm_scale))))
		_arm_button.modulate.a = base_op
		return

	# Armed in flight: turn the huge center yellow ARM button into a compact,
	# semi-transparent DISARM pill tucked on the right side so the center FPV view stays clear.
	var disarm_size := Vector2(104.0, 34.0) * clampf(arm_scale, 0.70, 1.65)
	var right_x := vs.x - notch.z - disarm_size.x - 14.0
	var right_anchor_y := _right_anchor.y if _right_anchor != Vector2.ZERO else (vs.y - _right_radius - notch.w - 16.0)
	var min_y := notch.y + 132.0 * scale
	var max_y := maxf(notch.y + 8.0, right_anchor_y - _right_radius - disarm_size.y - 12.0)
	var side_y := clampf(notch.y + 180.0 * scale, minf(min_y, max_y), max_y)
	_arm_button.size = disarm_size
	if HudLayoutManagerScript.has_custom_pos("arm"):
		var arm_default_c := Vector2(maxf(notch.x + 8.0, right_x), side_y) + disarm_size * 0.5
		var arm_c := _clamp_layout_button_center(
				_saved_layout_center("arm", arm_default_c, vs), disarm_size, vs, notch)
		_arm_button.position = arm_c - disarm_size * 0.5
	else:
		_arm_button.position = Vector2(maxf(notch.x + 8.0, right_x), side_y)
	_arm_button.text = _tx("DISARM", "DISARM")
	var disarm_style := StyleBoxFlat.new()
	disarm_style.bg_color = Color(0.08, 0.04, 0.04, 0.55)
	disarm_style.border_color = Color(0.95, 0.32, 0.25, 0.72)
	disarm_style.set_border_width_all(1)
	disarm_style.set_corner_radius_all(8)
	var disarm_pressed := disarm_style.duplicate() as StyleBoxFlat
	disarm_pressed.bg_color = Color(0.32, 0.08, 0.07, 0.85)
	_arm_button.add_theme_stylebox_override("normal", disarm_style)
	_arm_button.add_theme_stylebox_override("hover", disarm_style)
	_arm_button.add_theme_stylebox_override("pressed", disarm_pressed)
	_arm_button.add_theme_font_override("font", VoltThemeScript.font_display())
	_arm_button.add_theme_font_size_override("font_size", maxi(11, int(roundf(13.0 * scale))))
	_arm_button.add_theme_color_override("font_color", Color(1.0, 0.78, 0.74, 0.94))
	_arm_button.add_theme_color_override("font_hover_color", Color(1.0, 0.86, 0.82, 0.98))
	_arm_button.add_theme_color_override("font_pressed_color", VoltThemeScript.TEXT)
	_arm_button.modulate.a = 0.58 * base_op


func _sync_arm_button_state(force: bool = false) -> void:
	if _arm_button == null or _preview:
		return
	_arm_button.visible = _layout_editing or (enabled and touch_mode)
	var is_armed := false if _layout_editing else _is_drone_armed()
	var target_state := 1 if is_armed else 0
	if not force and _arm_visual_state == target_state:
		return
	_arm_visual_state = target_state
	_apply_arm_button_layout_and_style(is_armed)


func _update_mode_button() -> void:
	if _mode_button != null and is_instance_valid(_mode_button):
		_mode_button.text = _tx("ВВІД: СЕНСОР", "INPUT: TOUCH") if touch_mode \
				else _tx("ВВІД: ПУЛЬТ", "INPUT: RC")
		_style_more_panel_buttons()
	_sync_payload_buttons()


func _on_mode_pressed() -> void:
	Haptics.trigger_ui_tap()
	set_controller_only(touch_mode)
	_show_toast(_tx("ВВІД: %s" % ("СЕНСОР" if touch_mode else "ПУЛЬТ"),
			"INPUT: %s" % ("TOUCH" if touch_mode else "RC")))


func _on_arm_pressed() -> void:
	if _layout_editing:
		return
	# Drive the flight controller directly and ONLY once.  Dispatching
	# toggle_arm as well made Level._input see a second edge in the same
	# frame and immediately disarm (or switch modes through an AUX switch),
	# so the ARM button appeared dead on the phone.
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("is_catapult_launch_active") \
			and bool(scene.call("is_catapult_launch_active")):
		var cat := scene.get_node_or_null("FixedWingCatapultController")
		if cat != null and cat.has_method("trigger_launch"):
			if bool(cat.call("trigger_launch")):
				_show_toast(_tx("ЗАПУСК З КАТАПУЛЬТИ", "CATAPULT LAUNCH"))
			return
	var drone := scene.get_node_or_null("Drone") if scene != null else null
	var fc = drone.get("flight_controller") if drone != null else null
	if fc != null:
		if (fc.get("state_armed") == true):
			fc.request_disarm()
			_sync_arm_button_state(true)
			_show_toast(_tx("ДИСАРМ", "DISARM"))
		else:
			var armed := bool(fc.call("request_arm", true))
			_sync_arm_button_state(true)
			_show_toast(_tx("АРМ", "ARM") if armed \
					else _tx("АРМ НЕ ДОЗВОЛЕНО", "ARMING NOT ALLOWED"))
			if not armed:
				Haptics.trigger_ui_tap()
		return
	Haptics.trigger_ui_tap()
	# Menu / calibration preview has no flight controller: keep the synthetic
	# action path for any listener that still wants the edge.
	_dispatch_action("toggle_arm")


func _on_pause_pressed() -> void:
	if _layout_editing:
		return
	_dispatch_action("pause_menu")


func _on_drone_switch_pressed() -> void:
	if _layout_editing:
		return
	Haptics.trigger_ui_tap()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("open_drone_switcher"):
		cur_scene.call("open_drone_switcher")


func _on_flight_pressed() -> void:
	if _layout_editing:
		return
	Haptics.trigger_ui_tap()
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("is_catapult_launch_active") \
			and bool(scene.call("is_catapult_launch_active")):
		var cat := scene.get_node_or_null("FixedWingCatapultController")
		if cat != null and cat.has_method("trigger_launch"):
			if bool(cat.call("trigger_launch")):
				_show_toast(_tx("ЗАПУСК З КАТАПУЛЬТИ", "CATAPULT LAUNCH"))
			return
	var drone := scene.get_node_or_null("Drone") if scene != null else null
	var fc = drone.get("flight_controller") if drone != null else null
	if fc != null and fc.has_method("select_flight_mode"):
		var cur: int = (int(fc.get("flight_mode")) if fc.get("flight_mode") != null else 0)
		# 0 = RATE (ACRO), 1 = LEVEL (ANGLE)
		var want := 0 if cur == 1 else 1
		if fc.has_method("is_mode_available") and not bool(fc.call("is_mode_available", want)):
			_dispatch_action("cycle_flight_modes")
		else:
			fc.call("select_flight_mode", want)
		_sync_flight_mode_label()
		var after: int = (int(fc.get("flight_mode")) if fc.get("flight_mode") != null else 0)
		var mode_txt := "ANGLE" if after == 1 else ("ACRO" if after == 0 else "HORIZON")
		_show_toast(_tx("РЕЖИМ: %s" % mode_txt, "MODE: %s" % mode_txt))
		return
	_dispatch_action("cycle_flight_modes")


func _on_payload_button_pressed(is_right: bool) -> void:
	if _layout_editing:
		return
	Haptics.trigger_ui_tap()
	var actual_action := ("activate_payload" if is_right else "deploy_payload") \
			if _is_dual_payload() else _touch_payload_action()
	if not _payload_available(actual_action):
		_show_toast(_tx("НЕМАЄ БОЄПРИПАСУ", "NO PAYLOAD AVAILABLE"))
		return
	_show_toast(_tx("БЧ АКТИВОВАНО", "WARHEAD DETONATED")
			if actual_action == "activate_payload" else _tx("СКИД", "DROP"))
	_dispatch_action(actual_action)


func _weapon_equipped() -> bool:
	return _has_mounted_weapon()


func _sync_fire_button() -> void:
	if _fire_button == null:
		return
	var show_fire := enabled and (touch_mode or _layout_editing) \
			and ((not _preview and _weapon_equipped()) or _layout_editing)
	_fire_button.visible = show_fire
	if not show_fire:
		_fire_pressed = false


func is_fire_pressed() -> bool:
	return _fire_pressed and visible and enabled


func _on_fire_button_down() -> void:
	if _layout_editing:
		return
	_fire_pressed = true
	Haptics.trigger_ui_tap()


func _on_fire_button_up() -> void:
	_fire_pressed = false


func _on_drop_cam_pressed() -> void:
	if _layout_editing:
		return
	Haptics.trigger_ui_tap()
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.has_method("toggle_bomb_drop_camera"):
		scene.call("toggle_bomb_drop_camera")
	_sync_payload_buttons()


func _on_drop_zoom_pressed() -> void:
	if _layout_editing:
		return
	Haptics.trigger_ui_tap()
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.has_method("toggle_bomb_cam_zoom"):
		scene.call("toggle_bomb_cam_zoom")
	_sync_payload_buttons()


func _on_action_pressed(action: String) -> void:
	if _layout_editing:
		return
	Haptics.trigger_ui_tap()
	if action == "deploy_payload":
		var actual_action := _touch_payload_action()
		if not _payload_available(actual_action):
			_show_toast(_tx("НЕМАЄ БОЄПРИПАСУ", "NO PAYLOAD AVAILABLE"))
			return
		_show_toast(_tx("БЧ АКТИВОВАНО", "WARHEAD DETONATED")
				if actual_action == "activate_payload" else _tx("СКИД", "DROP"))
		_dispatch_action(actual_action)
		return
	_dispatch_action(action)


func _is_dual_payload() -> bool:
	var preset := DroneCatalog.preset(Global.drone_preset)
	return bool(preset.get("has_drop", false)) and bool(preset.get("kamikaze", false))


func _touch_payload_action() -> String:
	var preset := DroneCatalog.preset(Global.drone_preset)
	if bool(preset.get("kamikaze", false)) and not bool(preset.get("has_drop", false)):
		return "activate_payload"
	return "deploy_payload"


func _sync_payload_buttons() -> void:
	if _drop_button == null:
		return
	_sync_fire_button()
	if _layout_editing:
		# Show EVERY single combat/payload/camera button in the HUD editor
		# so each button can be positioned, scaled, and styled independently.
		_drop_button.visible = true
		_drop_button.text = _tx("СКИД", "DROP") if _is_dual_payload() else _tx("БЧ", "WH")
		if _drop_button_right != null:
			_drop_button_right.visible = true
			_drop_button_right.text = _tx("БЧ 2", "WH 2")
		if _fire_button != null:
			_fire_button.visible = true
		if _drop_cam_button != null:
			_drop_cam_button.visible = true
		if _drop_zoom_button != null:
			_drop_zoom_button.visible = true
		_sync_drop_camera_button_state()
		return
	var base_show := enabled and touch_mode and not _preview
	var has_drop := bool(DroneCatalog.preset(Global.drone_preset).get("has_drop", false))
	var is_peaceful_freestyle := Global != null \
			and Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training
	var bomb_show := enabled and touch_mode and has_drop \
			and not _preview and not _weapon_equipped() and not _has_mounted_weapon() \
			and not is_peaceful_freestyle and Global != null and Global.play_mode != Global.PlayMode.TUTORIAL
	if _drop_cam_button != null:
		_drop_cam_button.visible = bomb_show
	if _drop_zoom_button != null:
		_drop_zoom_button.visible = bomb_show
	_sync_drop_camera_button_state()
	if _is_dual_payload():
		_drop_button.visible = base_show and _payload_available("deploy_payload")
		_drop_button.text = _tx("СКИД", "DROP")
		if _drop_button_right != null:
			_drop_button_right.visible = base_show and _payload_available("activate_payload")
			_drop_button_right.text = _tx("БЧ", "WH")
		return
	var action := _touch_payload_action()
	var show_btn := base_show and _payload_available(action)
	var lbl_txt := _tx("БЧ", "WH") if action == "activate_payload" else _tx("СКИД", "DROP")
	_drop_button.visible = show_btn
	_drop_button.text = lbl_txt
	if _drop_button_right != null:
		_drop_button_right.visible = false


func _has_mounted_weapon() -> bool:
	return Global != null \
			and not (Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training) \
			and Global.play_mode != Global.PlayMode.TUTORIAL \
			and DroneCatalog.weapon_allowed(Global.drone_preset) \
			and Global.get_drone_weapon() != "none"


func _payload_available(action: String = "") -> bool:
	if _has_mounted_weapon():
		return false
	if action.is_empty():
		action = _touch_payload_action()
	# У мирному режимі фрістайлу та на дронах Умані кнопка «БЧ / СКИД» не потрібна.
	if Global != null and Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:
		return false
	if DroneCatalog.is_uman(Global.drone_preset):
		return false
	var scene := get_tree().current_scene
	if scene == null:
		return true
	if scene.get("_payload_dropped") == true:
		return false
	# Kamikaze/warhead drones carry an integrated charge rather than a
	# detachable ammo count, so they must not be rejected by the drop-ammo HUD.
	# Dual-mode drones retain attached detonation only while the hanging round remains.
	if action == "activate_payload":
		var payload_enabled = scene.get("_payload_enabled")
		if payload_enabled == false:
			return false
		if _is_dual_payload() and scene.has_method("_ammo_count"):
			return int(scene.call("_ammo_count")) > 0
		return true
	if scene.has_method("_ammo_count"):
		if int(scene.call("_ammo_count")) <= 0:
			return false
	var enabled = scene.get("_payload_enabled")
	if enabled == false:
		return false
	return true


func _show_toast(text: String) -> void:
	if _toast == null:
		return
	_toast.text = MenuUI.translate_text(text)
	_toast.visible = true
	_toast_time = 1.4


## Exponential low-pass of the touch targets (touch mode only; ELRS and
## gamepad never pass through here). Zero lag when smoothing is off.
func _step_touch_smoothing(delta: float) -> void:
	if _floating_glow > 0.0:
		_floating_glow = maxf(0.0, _floating_glow - delta * 2.5)
		if _drawer != null and _floating_glow > 0.0:
			_drawer.queue_redraw()
	if _target_yaw == yaw and _target_roll == roll and _target_pitch == pitch:
		return
	if _touch_smoothing_active():
		var alpha := 1.0 - exp(-delta / (_touch_smoothing * 0.4))
		yaw = lerpf(yaw, _target_yaw, alpha)
		roll = lerpf(roll, _target_roll, alpha)
		pitch = lerpf(pitch, _target_pitch, alpha)
		if absf(yaw - _target_yaw) < 0.001:
			yaw = _target_yaw
		if absf(roll - _target_roll) < 0.001:
			roll = _target_roll
		if absf(pitch - _target_pitch) < 0.001:
			pitch = _target_pitch
	else:
		_commit_touch_axes(true)
	_push_sticks_to_mobile()


func _process(delta: float) -> void:
	if touch_mode:
		_step_touch_smoothing(delta)
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0 and _toast != null:
			_toast.visible = false
	_mode_refresh -= delta
	if _mode_refresh <= 0.0:
		_mode_refresh = 0.35
		_sync_flight_mode_label()
		_sync_arm_button_state(false)
		_sync_payload_buttons()
		_sync_auto_input()
	if _drawer != null and _touch_floating_sticks and touch_mode:
		var moved := false
		var k := minf(1.0, delta * 14.0)
		if _left_index == NO_TOUCH and _left_center.distance_to(_left_anchor) > 0.5:
			_left_center = _left_center.lerp(_left_anchor, k)
			if _left_center.distance_to(_left_anchor) <= 0.5:
				_left_center = _left_anchor
			moved = true
		if _right_index == NO_TOUCH and _right_center.distance_to(_right_anchor) > 0.5:
			_right_center = _right_center.lerp(_right_anchor, k)
			if _right_center.distance_to(_right_anchor) <= 0.5:
				_right_center = _right_anchor
			moved = true
		if moved:
			_drawer.queue_redraw()


func _sync_flight_mode_label() -> void:
	if _flight_button == null or not is_instance_valid(_flight_button) or not enabled:
		return
	var scene := get_tree().current_scene
	if scene == null or not is_instance_valid(scene):
		return
	var drone := scene.get_node_or_null("Drone")
	var fc = drone.get("flight_controller") if drone != null else null
	if fc == null:
		_flight_button.text = _tx("РЕЖИМ", "MODE")
		return
	var raw_mode: Variant = fc.get("flight_mode")
	if raw_mode == null:
		_flight_button.text = _tx("РЕЖИМ", "MODE")
		return
	var mode := int(raw_mode)
	var names := ["ACRO", "ANGLE", "SPEED", "TRACK", "LAUNCH", "TURTLE", "AUTO", "HORIZON"]
	var label: String = names[mode] if mode >= 0 and mode < names.size() else str(mode)
	_flight_button.text = _tx("РЕЖИМ: %s" % label, "MODE: %s" % label)


func _dispatch_action(action: String) -> void:
	if not InputMap.has_action(action):
		return
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	event.strength = 1.0
	Input.parse_input_event(event)
	# Also pulse the polling state so handlers using is_action_just_pressed() see a clean edge
	Input.action_press(action)
	call_deferred("_release_action", action)


func _release_action(action: String) -> void:
	if InputMap.has_action(action):
		Input.action_release(action)


func _build_setup_panel() -> void:
	_setup_root = Control.new()
	_setup_root.name = "ElrsSetupRoot"
	_setup_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_setup_root.process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_root.visible = false
	_root.add_child(_setup_root)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_root.add_child(dim)

	_setup_panel = PanelContainer.new()
	_setup_panel.name = "ElrsSetupPanel"
	_setup_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.039, 0.039, 0.045, 0.98)
	panel_style.border_color = VoltThemeScript.YELLOW_BORDER
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	_setup_panel.add_theme_stylebox_override("panel", panel_style)
	_setup_root.add_child(_setup_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_setup_panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)

	var title := Label.new()
	title.text = _tx("НАЛАШТУВАННЯ ELRS / СЕНСОРА", "ELRS / TOUCH SETUP")
	title.add_theme_font_override("font", VoltThemeScript.font_display())
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	vb.add_child(title)

	var hint := Label.new()
	hint.text = _tx(
		"Тут — ARM, режими й відео. Скид, застосування БЧ, ресет та інші дії призначаються в «Налаштування → КЕРУВАННЯ» (працює з ELRS на телефоні).",
		"Configure ARM, flight modes, and video here. Payload release, warhead activation, reset, and other actions are assigned under Settings → Controls. ELRS works over your phone's local Wi-Fi.")
	hint.add_theme_font_override("font", VoltThemeScript.font_ui())
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 2)
	vb.add_child(grid)
	_channel_labels.clear()
	for i in range(16):
		var label := Label.new()
		label.text = "CH%d: 16384" % (i + 1)
		label.add_theme_font_override("font", VoltThemeScript.font_mono())
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", VoltThemeScript.GOOD)
		label.custom_minimum_size = Vector2(150, 19)
		grid.add_child(label)
		_channel_labels.append(label)

	_arm_option = _make_mapping_row(vb, _tx("Канал ARM", "ARM CHANNEL"), "arm",
			_elrs_channel("arm_channel", 4))
	_mode_option = _make_mapping_row(vb, _tx("Канал режимів", "FLIGHT MODE CHANNEL"), "mode",
			_elrs_channel("mode_channel", 5))
	_video_option = _make_mapping_row(vb, _tx("Канал відео", "VIDEO CHANNEL"), "video",
			_elrs_channel("video_channel", 6))

	var invert_box := HBoxContainer.new()
	invert_box.add_theme_constant_override("separation", 22)
	vb.add_child(invert_box)
	_invert_elrs_check = CheckBox.new()
	_invert_elrs_check.text = _tx("Інверсія крену (ELRS)", "Invert ELRS roll")
	_invert_elrs_check.add_theme_font_size_override("font_size", 15)
	_invert_elrs_check.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_invert_elrs_check.toggled.connect(_on_invert_elrs_toggled)
	invert_box.add_child(_invert_elrs_check)
	_invert_touch_check = CheckBox.new()
	_invert_touch_check.text = _tx("Інверсія крену (сенсор)", "Invert touch roll")
	_invert_touch_check.add_theme_font_size_override("font_size", 15)
	_invert_touch_check.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_invert_touch_check.toggled.connect(_on_invert_touch_toggled)
	invert_box.add_child(_invert_touch_check)
	_invert_touch_pitch_check = CheckBox.new()
	_invert_touch_pitch_check.text = _tx("Інверсія тангажу (сенсор)", "Invert touch pitch")
	_invert_touch_pitch_check.add_theme_font_size_override("font_size", 15)
	_invert_touch_pitch_check.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_invert_touch_pitch_check.toggled.connect(_on_invert_touch_pitch_toggled)
	invert_box.add_child(_invert_touch_pitch_check)

	var close := Button.new()
	close.text = _tx("ЗАКРИТИ", "CLOSE")
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_font_size_override("font_size", 16)
	close.custom_minimum_size = Vector2(0, 42)
	VoltThemeScript.apply_button_variant(close, "primary", 10)
	close.pressed.connect(_on_setup_close)
	vb.add_child(close)

	_setup_timer = Timer.new()
	_setup_timer.wait_time = 0.1
	_setup_timer.one_shot = false
	_setup_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_timer.timeout.connect(_update_setup_channels)
	_root.add_child(_setup_timer)


func _elrs_channel(property: String, fallback: int) -> int:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs == null:
		return fallback
	return clampi((int(elrs.get(property)) if elrs.get(property) != null else 0), 0, 15)


func _make_mapping_row(parent: VBoxContainer, title: String, kind: String,
		selected: int) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size = Vector2(150, 26)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0))
	row.add_child(label)
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.add_theme_font_size_override("font_size", 15)
	option.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	for i in range(16):
		option.add_item("CH%d" % (i + 1))
	option.select(clampi(selected, 0, 15))
	option.custom_minimum_size = Vector2(160, 32)
	option.item_selected.connect(_on_mapping_changed.bind(kind))
	row.add_child(option)
	return option


func _on_mapping_changed(index: int, kind: String) -> void:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs == null:
		return
	match kind:
		"arm":
			elrs.set("arm_channel", index)
		"mode":
			elrs.set("mode_channel", index)
		"video":
			elrs.set("video_channel", index)
	elrs.call("save_settings")
	_refresh_setup()


func _on_invert_elrs_toggled(on: bool) -> void:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs == null:
		return
	elrs.set("invert_roll", on)
	elrs.call("save_settings")


func _on_invert_touch_pitch_toggled(on: bool) -> void:
	invert_pitch = on
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.hud_config["touch_invert_pitch"] = on
		gs.save_hud_config()


func _on_invert_touch_toggled(on: bool) -> void:
	invert_roll = on
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.hud_config["touch_invert_roll"] = on
		gs.call("save_hud_config")


func _on_setup_pressed() -> void:
	if _setup_root == null:
		return
	_refresh_setup()
	_setup_root.visible = true
	if _setup_timer != null:
		_setup_timer.start(0.1)
	_update_setup_channels()
	get_tree().paused = true


func _on_setup_close() -> void:
	if _setup_timer != null:
		_setup_timer.stop()
	if _setup_root != null:
		_setup_root.visible = false
	get_tree().paused = false


func _refresh_setup() -> void:
	if _setup_panel == null:
		return
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs != null:
		if _arm_option != null:
			_arm_option.select(clampi((int(elrs.get("arm_channel")) if elrs.get("arm_channel") != null else 0), 0, 15))
		if _mode_option != null:
			_mode_option.select(clampi((int(elrs.get("mode_channel")) if elrs.get("mode_channel") != null else 0), 0, 15))
		if _video_option != null:
			_video_option.select(clampi((int(elrs.get("video_channel")) if elrs.get("video_channel") != null else 0), 0, 15))
		if _invert_elrs_check != null:
			_invert_elrs_check.set_pressed_no_signal((elrs.get("invert_roll") == true))
	if _invert_touch_check != null:
		_invert_touch_check.set_pressed_no_signal(invert_roll)
	if _invert_touch_pitch_check != null:
		_invert_touch_pitch_check.set_pressed_no_signal(invert_pitch)
	_update_setup_channels()


func _update_setup_channels() -> void:
	if _setup_root == null or not _setup_root.visible:
		return
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs == null:
		return
	var ch: PackedFloat32Array = elrs.get("channels")
	for i in range(_channel_labels.size()):
		var raw := 16384
		if i < ch.size():
			raw = int(ch[i])
		_channel_labels[i].text = "CH%d: %d" % [i + 1, raw]


func _input(event: InputEvent) -> void:
	if _layout_editing:
		if _handle_layout_input(event):
			get_viewport().set_input_as_handled()
		return
	if not enabled or (get_tree().paused and not _preview) or (not _preview and _any_modal_menu_open()):
		return
	if event is InputEventScreenTouch and not touch_mode:
		var t_ev := event as InputEventScreenTouch
		if _preview:
			if t_ev.pressed:
				touch_mode = true
				_reset_sticks()
				_update_mode_button()
				mode_changed.emit(touch_mode)
		elif t_ev.pressed and _configured_input_mode() == "auto" and not _has_active_controller() \
				and not _point_hits_ui(t_ev.position):
			# Only activate touch sticks on a genuine flight-area touch when no
			# physical controller is active and the user has not locked controller mode.
			var vp := get_viewport()
			var vs := vp.get_visible_rect().size if vp != null else Vector2(1280, 720)
			if t_ev.position.y >= vs.y * 0.45:
				touch_mode = true
				_reset_sticks()
				_update_mode_button()
				mode_changed.emit(touch_mode)
		else:
			return
	if not touch_mode:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if _handle_touch(touch.index, touch.position, touch.pressed):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _drag_touch(drag.index, drag.position):
			get_viewport().set_input_as_handled()
		return
	# Desktop QA: one mouse pointer behaves like one finger.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		_mouse_down = mb.pressed
		if _handle_touch(MOUSE_TOUCH, mb.position, mb.pressed):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _mouse_down:
		var mm := event as InputEventMouseMotion
		if _drag_touch(MOUSE_TOUCH, mm.position):
			get_viewport().set_input_as_handled()


func _is_point_on_layout_toolbar(pos: Vector2) -> bool:
	return _layout_toolbar != null and _layout_toolbar.visible \
			and _layout_toolbar.get_global_rect().has_point(pos)


func _handle_layout_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			_on_layout_done_pressed()
			return true
		return false

	# Touch input (primary on iOS / mobile)
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var on_toolbar := _is_point_on_layout_toolbar(touch.position)
		if touch.pressed:
			# If a press begins inside the toolbar, hand full ownership of this pointer
			# to the toolbar's buttons, sliders, and drag handle until release.
			if _layout_drag_id.is_empty() and on_toolbar:
				_layout_toolbar_pointer = touch.index
				return false
			_layout_last_touch_ms = Time.get_ticks_msec()
			if _layout_drag_id.is_empty() and _layout_toolbar_pointer == NO_TOUCH:
				if not _begin_layout_drag(touch.index, touch.position):
					_select_layout_item("")
			return true
		else:
			if touch.index == _layout_toolbar_pointer:
				_layout_toolbar_pointer = NO_TOUCH
				return false
			if touch.index == _layout_drag_pointer:
				_layout_last_touch_ms = Time.get_ticks_msec()
				_end_layout_drag()
				return true
			if _layout_drag_id.is_empty() and on_toolbar:
				return false
			return true

	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		# Never steal slider or toolbar drags even if finger drifts outside toolbar rect!
		if drag.index == _layout_toolbar_pointer:
			return false
		if drag.index == _layout_drag_pointer and not _layout_drag_id.is_empty():
			_layout_last_touch_ms = Time.get_ticks_msec()
			_move_layout_drag(drag.position)
			return true
		if _layout_drag_id.is_empty() and _is_point_on_layout_toolbar(drag.position):
			return false
		return true

	# Mouse input (desktop + iOS emulated mouse for GUI controls inside toolbar)
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return false
		# If a touch pointer owns the toolbar (slider/button press on iOS), let the
		# emulated mouse events pass straight through to Godot GUI controls!
		if _layout_toolbar_pointer != NO_TOUCH:
			return false
		var on_toolbar := _is_point_on_layout_toolbar(mouse_button.position)
		if _layout_drag_id.is_empty() and on_toolbar:
			if mouse_button.pressed:
				_layout_toolbar_pointer = MOUSE_TOUCH
			return false
		if not mouse_button.pressed and _layout_toolbar_pointer == MOUSE_TOUCH:
			_layout_toolbar_pointer = NO_TOUCH
			return false
		# Ignore emulated mouse events generated right after a touch drag on the canvas
		if Time.get_ticks_msec() - _layout_last_touch_ms < 250 \
				or (_layout_drag_pointer != NO_TOUCH and _layout_drag_pointer != MOUSE_TOUCH):
			return true
		if mouse_button.pressed:
			if _layout_drag_id.is_empty() and not _begin_layout_drag(MOUSE_TOUCH, mouse_button.position):
				_select_layout_item("")
			return true
		if _layout_drag_pointer == MOUSE_TOUCH:
			_end_layout_drag()
			return true
		return true

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _layout_toolbar_pointer != NO_TOUCH:
			return false
		if _layout_drag_pointer == MOUSE_TOUCH and not _layout_drag_id.is_empty():
			if Time.get_ticks_msec() - _layout_last_touch_ms < 250:
				return true
			_move_layout_drag(mm.position)
			return true
		if _layout_drag_id.is_empty() and _is_point_on_layout_toolbar(mm.position):
			return false
	return false

func _get_all_editable_ids() -> Array[String]:
	var ids: Array[String] = [
		"left", "right", "fire", "drop", "drop_right", "drop_cam", "drop_zoom",
		"arm", "menu", "drone", "options", "reset"
	]
	for osd_entry in _collect_osd_edit_items():
		var oid := str(osd_entry.get("id", ""))
		if not oid.is_empty() and not (oid in ids):
			ids.append(oid)
	return ids


func _on_toolbar_cycle_element(delta_idx: int) -> void:
	var ids := _get_all_editable_ids()
	if ids.is_empty():
		return
	var cur_i := ids.find(_layout_selected_id)
	var next_i := 0 if cur_i < 0 else posmod(cur_i + delta_idx, ids.size())
	_select_layout_item(ids[next_i])


func _select_layout_item(item: String) -> void:
	_layout_selected_id = item
	if _layout_toolbar != null:
		_layout_toolbar.call("sync_state", item, item.is_empty())
	if _drawer != null:
		_drawer.queue_redraw()


func _begin_layout_drag(pointer: int, pointer_position: Vector2) -> bool:
	if not _layout_drag_id.is_empty():
		return false
	var item := _layout_hit_test(pointer_position)
	if item.is_empty():
		return false
	_layout_drag_id = item
	_layout_drag_pointer = pointer
	_select_layout_item(item)
	_layout_drag_offset = _layout_item_center(item) - pointer_position
	_move_layout_drag(pointer_position)
	return true


func _collect_osd_edit_items() -> Array[Dictionary]:
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("get_customizable_hud_elements"):
		var raw: Variant = cur_scene.call("get_customizable_hud_elements")
		if raw is Array:
			var out: Array[Dictionary] = []
			for e in (raw as Array):
				if e is Dictionary:
					out.append(e as Dictionary)
			return out
	var preview_out: Array[Dictionary] = []
	if _layout_preview_osd_root != null and _layout_preview_osd_root.visible:
		for id in _layout_preview_osd_nodes.keys():
			var ctrl := _layout_preview_osd_nodes[id] as Control
			if ctrl != null and is_instance_valid(ctrl) and ctrl.visible:
				var eff_s := HudLayoutManagerScript.get_effective_scale(id)
				preview_out.append({
					"id": id,
					"control": ctrl,
					"rect": Rect2(ctrl.position, ctrl.size * eff_s),
				})
	return preview_out


func _find_osd_edit_entry(item: String) -> Dictionary:
	for entry in _collect_osd_edit_items():
		if str(entry.get("id", "")) == item:
			return entry
	return {}


func _layout_hit_test(pos: Vector2) -> String:
	for entry in [
		["menu", _pause_button], ["drone", _drone_button], ["options", _more_button], ["reset", _reset_button],
		["arm", _arm_button], ["drop", _drop_button],
		["drop_right", _drop_button_right], ["fire", _fire_button],
		["drop_cam", _drop_cam_button], ["drop_zoom", _drop_zoom_button],
	]:
		var control := entry[1] as Control
		if control != null and control.visible and control.get_global_rect().grow(6.0).has_point(pos):
			return str(entry[0])
	if pos.distance_to(_left_center) <= _left_radius * 1.35:
		return "left"
	if pos.distance_to(_right_center) <= _right_radius * 1.35:
		return "right"
	var best_osd_id := ""
	var best_osd_area := INF
	for osd_entry in _collect_osd_edit_items():
		var r := osd_entry.get("rect", Rect2()) as Rect2
		if r.grow(6.0).has_point(pos):
			var area := r.size.x * r.size.y
			if area < best_osd_area:
				best_osd_area = area
				best_osd_id = str(osd_entry.get("id", ""))
	return best_osd_id


func _layout_item_center(item: String) -> Vector2:
	match item:
		"left": return _left_center
		"right": return _right_center
		"menu": return _pause_button.position + _pause_button.size * 0.5
		"drone": return _drone_button.position + _drone_button.size * 0.5 if _drone_button != null else Vector2.ZERO
		"options": return _more_button.position + _more_button.size * 0.5
		"reset": return _reset_button.position + _reset_button.size * 0.5 if _reset_button != null else Vector2.ZERO
		"arm": return _arm_button.position + _arm_button.size * 0.5
		"drop": return _drop_button.position + _drop_button.size * 0.5
		"drop_right": return _drop_button_right.position + _drop_button_right.size * 0.5
		"fire": return _fire_button.position + _fire_button.size * 0.5
		"drop_cam": return _drop_cam_button.position + _drop_cam_button.size * 0.5 if _drop_cam_button != null else Vector2.ZERO
		"drop_zoom": return _drop_zoom_button.position + _drop_zoom_button.size * 0.5 if _drop_zoom_button != null else Vector2.ZERO
	var osd := _find_osd_edit_entry(item)
	if not osd.is_empty():
		var r := osd.get("rect", Rect2()) as Rect2
		return r.get_center()
	return Vector2.ZERO


func _layout_item_control(item: String) -> Control:
	match item:
		"menu": return _pause_button
		"drone": return _drone_button
		"options": return _more_button
		"reset": return _reset_button
		"arm": return _arm_button
		"drop": return _drop_button
		"drop_right": return _drop_button_right
		"fire": return _fire_button
		"drop_cam": return _drop_cam_button
		"drop_zoom": return _drop_zoom_button
	return null


func _move_layout_drag(pointer_position: Vector2) -> void:
	if _layout_drag_id.is_empty():
		return
	var vs := get_viewport().get_visible_rect().size
	var safe_area := _hud_safe_vector(vs)
	var center := pointer_position + _layout_drag_offset
	if _layout_drag_id == "left" or _layout_drag_id == "right":
		var left := _layout_drag_id == "left"
		center = _clamp_stick_center(left, center, vs, safe_area)
		if left:
			_left_anchor = center
			_left_center = center
		else:
			_right_anchor = center
			_right_center = center
	elif _layout_drag_id.begins_with("fpv_"):
		var osd := _find_osd_edit_entry(_layout_drag_id)
		var r := osd.get("rect", Rect2(0, 0, 160, 40)) as Rect2
		center = HudLayoutManagerScript.clamp_center_in_safe_area(center, r.size, vs, safe_area)
		var norm := Vector2(center.x / maxf(vs.x, 1.0), center.y / maxf(vs.y, 1.0))
		HudLayoutManagerScript.set_pos_norm(_layout_drag_id, norm, false)
		var cur_scene := get_tree().current_scene if get_tree() != null else null
		if cur_scene != null and cur_scene.has_method("apply_hud_customization"):
			cur_scene.call("apply_hud_customization")
		_layout_preview_osd()
		if _drawer != null:
			_drawer.queue_redraw()
		return
	else:
		var control := _layout_item_control(_layout_drag_id)
		if control == null:
			return
		center = _clamp_layout_button_center(center, control.size, vs, safe_area)
		control.position = center - control.size * 0.5
	var norm_btn := Vector2(center.x / maxf(vs.x, 1.0), center.y / maxf(vs.y, 1.0))
	_touch_layout_positions[_layout_drag_id] = norm_btn
	HudLayoutManagerScript.set_pos_norm(_layout_drag_id, norm_btn, false)
	if _layout_drag_id == "left" and not HudLayoutManagerScript.has_custom_pos("drop") and _drop_button != null:
		var drop_size := _drop_button.size.x
		_drop_button.position = Vector2(_left_anchor.x + _left_radius + 24.0 * _touch_ui_scale,
				_left_anchor.y) - Vector2.ONE * drop_size * 0.5
	if _drawer != null:
		_drawer.queue_redraw()


func _end_layout_drag() -> void:
	_layout_drag_id = ""
	_layout_drag_pointer = NO_TOUCH
	_layout_drag_offset = Vector2.ZERO
	_layout()
	_layout_preview_osd()
	_save_touch_layout()
	if _drawer != null:
		_drawer.queue_redraw()


func _save_touch_layout() -> void:
	HudLayoutManagerScript.ensure_store()
	for k in _touch_layout_positions.keys():
		var pos_v: Variant = _touch_layout_positions[k]
		if pos_v is Vector2 and is_finite((pos_v as Vector2).x) and is_finite((pos_v as Vector2).y):
			HudLayoutManagerScript.set_pos_norm(str(k), pos_v as Vector2, false)
	HudLayoutManagerScript.save_active_profile()
	refresh_touch_settings()


func _point_hits_ui(pos: Vector2) -> bool:
	if _setup_root != null and _setup_root.visible:
		return true
	for c in [_pause_button, _drone_button, _more_button, _reset_button, _arm_button, _drop_button, _drop_button_right,
			_fire_button, _drop_cam_button, _drop_zoom_button, _more_panel]:
		if c != null and c.visible and c.get_global_rect().has_point(pos):
			return true
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null:
		var help_btn := scene.find_child("TutorialHelpBtn", true, false) as Control
		if help_btn != null and help_btn.is_visible_in_tree() and help_btn.get_global_rect().has_point(pos):
			return true
	return false


func _apply_axis_curve(raw_val: float, deadzone: float, use_sensitivity: bool) -> float:
	var mag := absf(raw_val)
	if mag < deadzone:
		return 0.0
	var s := clampf(raw_val, -1.0, 1.0)
	if deadzone > 0.0 and deadzone < 0.9:
		s = signf(s) * ((absf(s) - deadzone) / (1.0 - deadzone))
	var curved := (1.0 - _touch_expo) * s + _touch_expo * (s * s * s)
	if use_sensitivity:
		curved *= _touch_sensitivity
	return clampf(curved, -1.0, 1.0)


func _handle_touch(index: int, pos: Vector2, pressed: bool) -> bool:
	if not pressed:
		var released := false
		if index == _left_index:
			_release_stick(true)
			released = true
		if index == _right_index:
			_release_stick(false)
			released = true
		return released
	if index == _left_index:
		_update_stick(true, pos)
		return true
	if index == _right_index:
		_update_stick(false, pos)
		return true
	if _point_hits_ui(pos):
		return false
	var vp := get_viewport()
	var vs := vp.get_visible_rect().size if vp != null else Vector2(1280, 720)
	if _touch_floating_sticks:
		var safe := MenuUI.get_safe_margins(vs)
		var notch := MenuUI.mobile_notch_insets(vs)
		var safe_area := Vector4(
				maxf(float(safe.get("left", 0.0)), notch.x),
				maxf(float(safe.get("top", 0.0)), notch.y),
				maxf(float(safe.get("right", 0.0)), notch.z),
				maxf(float(safe.get("bottom", 0.0)), notch.w))
		if _left_index == NO_TOUCH and pos.x < vs.x * 0.5:
			_left_center = _clamp_stick_center(true, pos, vs, safe_area)
			_left_index = index
			_throttle_grab_y = pos.y
			_throttle_grab_value = throttle
			_floating_glow = 1.0
			_update_stick(true, pos)
			return true
		if _right_index == NO_TOUCH and pos.x >= vs.x * 0.5:
			_right_center = _clamp_stick_center(false, pos, vs, safe_area)
			_right_index = index
			_floating_glow = 1.0
			_update_stick(false, pos)
			return true
		return false
	if _left_index == NO_TOUCH and pos.distance_to(_left_center) <= _left_radius * 1.35:
		_left_index = index
		_throttle_grab_y = pos.y
		_throttle_grab_value = throttle
		_update_stick(true, pos)
		return true
	if _right_index == NO_TOUCH and pos.distance_to(_right_center) <= _right_radius * 1.35:
		_right_index = index
		_update_stick(false, pos)
		return true
	return false


func _drag_touch(index: int, pos: Vector2) -> bool:
	if index == _left_index:
		_update_stick(true, pos)
		return true
	if index == _right_index:
		_update_stick(false, pos)
		return true
	return false


func _update_stick(left: bool, pos: Vector2) -> void:
	var deadzone := _touch_deadzone
	var center := _left_center if left else _right_center
	var sr := _stick_radius(left)
	var raw_offset := pos - center
	# Clamp pitch/roll/yaw/throttle axes independently inside [-radius, radius]
	# (square gimbal travel matching real RC gimbals) instead of circular
	# limit_length(), so full Yaw + full Throttle or diagonal roll+pitch
	# corners don't cap each other at ~70%.
	var offset := Vector2(
			clampf(raw_offset.x, -sr, sr),
			clampf(raw_offset.y, -sr, sr))
	if left:
		# Keep the normal deadband while the throttle is dragged.  The old
		# enlarged 9 % yaw deadband acted like a sticky detent and swallowed
		# small yaw corrections whenever the thumb was also moving vertically.
		var yaw_deadband := deadzone
		if _touch_left_spring:
			var y_norm := clampf((_left_center.y - pos.y) / sr, -1.0, 1.0)
			# Only the normal deadband: a larger centre band made tiny hover
			# throttle corrections disappear around mid-stick.
			var y_curved := _apply_axis_curve(y_norm, deadzone, false)
			# Spring centre aligns with real hover thrust (0.45) instead of 0.50 climb.
			if y_curved >= 0.0:
				throttle = clampf(0.45 + y_curved * 0.55, 0.0, 1.0)
			else:
				throttle = clampf(0.45 + y_curved * 0.45, 0.0, 1.0)
		else:
			# Directional relative throttle: no synthetic snap zone.
			var dy := _throttle_grab_y - pos.y
			var up_span := maxf(sr * 0.70, _throttle_grab_y - (_left_center.y - sr))
			var down_span := maxf(sr * 0.70, (_left_center.y + sr) - _throttle_grab_y)
			var span := up_span if dy >= 0.0 else down_span
			var next_thr := clampf(_throttle_grab_value + dy / span, 0.0, 1.0)
			# Direct relative throttle: every micro-correction reaches the
			# flight controller unchanged.  The old 0.45 hover snap pulled
			# small movements toward the detent and made altitude trimming
			# feel sticky.
			throttle = next_thr
		_left_knob = Vector2(offset.x, (0.5 - throttle) * 2.0 * sr)
		var x := offset.x / sr
		_target_yaw = _apply_axis_curve(x, yaw_deadband, true)
		_commit_touch_axes(false)
	else:
		_right_knob = offset
		var x := offset.x / sr
		var y := offset.y / sr
		var r := _apply_axis_curve(x, deadzone, true)
		if invert_roll:
			r = -r
		_target_roll = r
		var p := _apply_axis_curve(y, deadzone, true)
		if invert_pitch:
			p = -p
		_target_pitch = p
		_commit_touch_axes(false)
	_drawer.queue_redraw()
	_push_sticks_to_mobile()


## Copies raw touch targets into the published axes. With smoothing active
## (touch mode only) _process() eases toward the targets instead.
func _commit_touch_axes(force: bool) -> void:
	if force or not _touch_smoothing_active():
		yaw = _target_yaw
		roll = _target_roll
		pitch = _target_pitch


func _touch_smoothing_active() -> bool:
	return touch_mode and _touch_smoothing > 0.005


## Publish the freshly computed axes to the mobile bridge on the same tick as
## the touch event.  Physics consumers therefore never read last frame's stick.
func _push_sticks_to_mobile() -> void:
	var mobile := get_node_or_null("/root/MobileInput")
	if mobile != null and mobile.has_method("set_sticks"):
		mobile.call("set_sticks", roll, pitch, throttle, yaw)


func _release_stick(left: bool) -> void:
	if left:
		_left_index = NO_TOUCH
		# In center-spring mode (ANGLE hover) throttle returns cleanly to 0.5;
		# otherwise throttle holds while yaw self-centres.
		_left_knob.x = 0.0
		_target_yaw = 0.0
		yaw = 0.0
		if _touch_left_spring:
			throttle = 0.45
			_left_knob.y = 0.0
		if not _touch_floating_sticks and _left_anchor != Vector2.ZERO:
			_left_center = _left_anchor
	else:
		_right_index = NO_TOUCH
		_right_knob = Vector2.ZERO
		_target_roll = 0.0
		_target_pitch = 0.0
		roll = 0.0
		pitch = 0.0
		if not _touch_floating_sticks and _right_anchor != Vector2.ZERO:
			_right_center = _right_anchor
	_drawer.queue_redraw()
	_push_sticks_to_mobile()


func _reset_sticks() -> void:
	_fire_pressed = false
	_left_index = NO_TOUCH
	_right_index = NO_TOUCH
	_mouse_down = false
	if _left_anchor != Vector2.ZERO:
		_left_center = _left_anchor
	if _right_anchor != Vector2.ZERO:
		_right_center = _right_anchor
	if _touch_left_spring:
		throttle = 0.5
		_left_knob = Vector2.ZERO
	else:
		# Throttle 0 is the bottom of the left stick, not its centre.
		throttle = 0.0
		_left_knob = Vector2(0.0, _left_radius)
	_right_knob = Vector2.ZERO
	_target_yaw = 0.0
	_target_roll = 0.0
	_target_pitch = 0.0
	yaw = 0.0
	roll = 0.0
	pitch = 0.0
	_push_sticks_to_mobile()
	if _drawer != null:
		_drawer.queue_redraw()


func _on_drawer_draw() -> void:
	if not enabled or _drawer == null or (not touch_mode and not _layout_editing):
		return
	if touch_mode or _preview or _layout_editing:
		var left_op := HudLayoutManagerScript.get_effective_opacity("left")
		var right_op := HudLayoutManagerScript.get_effective_opacity("right")
		_draw_stick(_drawer, _left_center, _left_knob, left_op, true, _left_radius)
		_draw_stick(_drawer, _right_center, _right_knob, right_op, false, _right_radius)
	if _layout_editing:
		var font := VoltThemeScript.font_mono()
		var label_color := Color(0.91, 1.0, 0.90, 1.0)
		var label_shadow := Color(0.02, 0.05, 0.04, 0.90)
		var left_pos := _left_center + Vector2(0.0, -_left_radius - 12.0)
		var right_pos := _right_center + Vector2(0.0, -_right_radius - 12.0)
		var left_text := _tx("ЛІВИЙ СТІК", "LEFT STICK")
		var right_text := _tx("ПРАВИЙ СТІК", "RIGHT STICK")
		_drawer.draw_string_outline(font, left_pos, left_text,
				HORIZONTAL_ALIGNMENT_CENTER, -1.0, 13, 4, label_shadow)
		_drawer.draw_string(font, left_pos, left_text,
				HORIZONTAL_ALIGNMENT_CENTER, -1.0, 13,
				VoltThemeScript.YELLOW if _layout_selected_id == "left" else label_color)
		_drawer.draw_string_outline(font, right_pos, right_text,
				HORIZONTAL_ALIGNMENT_CENTER, -1.0, 13, 4, label_shadow)
		_drawer.draw_string(font, right_pos, right_text,
				HORIZONTAL_ALIGNMENT_CENTER, -1.0, 13,
				VoltThemeScript.YELLOW if _layout_selected_id == "right" else label_color)
		if _layout_selected_id == "left":
			_drawer.draw_arc(_left_center, _left_radius + 4.0, 0.0, TAU, 64, VoltThemeScript.YELLOW, 3.0, true)
		elif _layout_selected_id == "right":
			_drawer.draw_arc(_right_center, _right_radius + 4.0, 0.0, TAU, 64, VoltThemeScript.YELLOW, 3.0, true)

		for entry in [
			["menu", _pause_button], ["drone", _drone_button], ["options", _more_button], ["reset", _reset_button],
			["arm", _arm_button], ["drop", _drop_button], ["drop_right", _drop_button_right],
			["fire", _fire_button], ["drop_cam", _drop_cam_button], ["drop_zoom", _drop_zoom_button],
		]:
			var cid: String = entry[0]
			var control := entry[1] as Control
			if control != null and control.visible:
				var sel := _layout_selected_id == cid
				_drawer.draw_rect(control.get_global_rect(),
						VoltThemeScript.YELLOW if sel else Color(0.76, 0.96, 0.65, 0.68),
						false, 3.0 if sel else 1.5, true)

		for osd_entry in _collect_osd_edit_items():
			var oid: String = str(osd_entry.get("id", ""))
			var orect := osd_entry.get("rect", Rect2()) as Rect2
			var osel := _layout_selected_id == oid
			_drawer.draw_rect(orect,
					VoltThemeScript.YELLOW if osel else Color(0.32, 0.88, 1.0, 0.62),
					false, 3.0 if osel else 1.5, true)
			if osel:
				var tag := "%s · %d%% · A%d%%" % [
					HudLayoutManagerScript.get_element_display_name(oid),
					int(roundf(HudLayoutManagerScript.get_element_scale(oid) * 100.0)),
					int(roundf(HudLayoutManagerScript.get_element_opacity(oid) * 100.0)),
				]
				var tpos := Vector2(orect.position.x, maxf(18.0, orect.position.y - 6.0))
				_drawer.draw_string_outline(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, 4, label_shadow)
				_drawer.draw_string(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, VoltThemeScript.YELLOW)

		if HudLayoutManagerScript.is_safe_area_frame_enabled():
			_draw_iphone_safe_area_overlay(_drawer.size, _hud_safe_vector(_drawer.size))


func _draw_iphone_safe_area_overlay(vs: Vector2, safe: Vector4) -> void:
	if _drawer == null or vs.x < 40.0 or vs.y < 40.0:
		return
	var safe_rect := Rect2(
		safe.x,
		safe.y,
		maxf(10.0, vs.x - safe.x - safe.z),
		maxf(10.0, vs.y - safe.y - safe.w)
	)
	var unsafe_fill := Color(0.95, 0.25, 0.20, 0.16)
	var hatch_col := Color(0.98, 0.36, 0.28, 0.24)
	if safe.x > 0.5:
		_drawer.draw_rect(Rect2(0.0, 0.0, safe.x, vs.y), unsafe_fill, true)
	if safe.z > 0.5:
		_drawer.draw_rect(Rect2(vs.x - safe.z, 0.0, safe.z, vs.y), unsafe_fill, true)
	if safe.y > 0.5:
		_drawer.draw_rect(Rect2(safe.x, 0.0, safe_rect.size.x, safe.y), unsafe_fill, true)
	if safe.w > 0.5:
		_drawer.draw_rect(Rect2(safe.x, vs.y - safe.w, safe_rect.size.x, safe.w), unsafe_fill, true)
	var step := 18.0
	var y_h := -safe.x
	while y_h < vs.y + safe.x:
		if safe.x > 12.0:
			_drawer.draw_line(Vector2(0.0, y_h), Vector2(safe.x, y_h + safe.x * 0.6), hatch_col, 1.0)
		if safe.z > 12.0:
			_drawer.draw_line(Vector2(vs.x - safe.z, y_h), Vector2(vs.x, y_h + safe.z * 0.6), hatch_col, 1.0)
		y_h += step
	var border_col := Color(0.24, 0.94, 1.0, 0.88)
	var x0 := safe_rect.position.x
	var y0 := safe_rect.position.y
	var x1 := safe_rect.end.x
	var y1 := safe_rect.end.y
	var dash := 14.0
	var gap := 8.0
	var cx := x0
	while cx < x1:
		var nx := minf(cx + dash, x1)
		_drawer.draw_line(Vector2(cx, y0), Vector2(nx, y0), border_col, 2.0)
		_drawer.draw_line(Vector2(cx, y1), Vector2(nx, y1), border_col, 2.0)
		cx += dash + gap
	var cy := y0
	while cy < y1:
		var ny := minf(cy + dash, y1)
		_drawer.draw_line(Vector2(x0, cy), Vector2(x0, ny), border_col, 2.0)
		_drawer.draw_line(Vector2(x1, cy), Vector2(x1, ny), border_col, 2.0)
		cy += dash + gap
	var ui_k := clampf(vs.y / 590.0, 1.0, 2.0)
	var brk := 18.0 * ui_k
	for corner in [
		[Vector2(x0, y0), Vector2(brk, 0.0), Vector2(0.0, brk)],
		[Vector2(x1, y0), Vector2(-brk, 0.0), Vector2(0.0, brk)],
		[Vector2(x0, y1), Vector2(brk, 0.0), Vector2(0.0, -brk)],
		[Vector2(x1, y1), Vector2(-brk, 0.0), Vector2(0.0, -brk)],
	]:
		var p0: Vector2 = corner[0]
		_drawer.draw_line(p0, p0 + (corner[1] as Vector2), VoltThemeScript.YELLOW, 2.5 * ui_k)
		_drawer.draw_line(p0, p0 + (corner[2] as Vector2), VoltThemeScript.YELLOW, 2.5 * ui_k)

	var font := VoltThemeScript.font_mono()
	var badge := "iPHONE SAFE AREA // %dx%d  L:%d R:%d B:%d" % [
		int(roundf(safe_rect.size.x)), int(roundf(safe_rect.size.y)),
		int(roundf(safe.x)), int(roundf(safe.z)), int(roundf(safe.w))
	]
	var badge_sz := maxi(10, int(roundf(10.0 * ui_k)))
	var badge_pos := Vector2(x0 + 6.0 * ui_k, minf(vs.y - 8.0 * ui_k, y1 + 26.0 * ui_k))
	_drawer.draw_string_outline(font, badge_pos, badge, HORIZONTAL_ALIGNMENT_LEFT, -1.0, badge_sz, maxi(3, int(roundf(3.0 * ui_k))), Color(0.0, 0.0, 0.0, 0.92))
	_drawer.draw_string(font, badge_pos, badge, HORIZONTAL_ALIGNMENT_LEFT, -1.0, badge_sz, border_col)

	var lbl_sz := maxi(9, int(roundf(9.0 * ui_k)))
	if vs.x >= vs.y:
		var di_w := clampf(safe.x * 0.36, 16.0 * ui_k, 32.0 * ui_k)
		var di_h := clampf(vs.y * 0.24, 92.0 * ui_k, 165.0 * ui_k)
		var di_rect := Rect2(maxf(8.0 * ui_k, (safe.x - di_w) * 0.42), (vs.y - di_h) * 0.5, di_w, di_h)
		_drawer.draw_rect(di_rect, Color(0.03, 0.035, 0.045, 0.96), true)
		_drawer.draw_rect(di_rect, Color(0.32, 0.38, 0.44, 0.90), false, 1.5 * ui_k)
		var lens_c := Vector2(di_rect.get_center().x, di_rect.end.y - 16.0 * ui_k)
		_drawer.draw_circle(lens_c, 5.0 * ui_k, Color(0.10, 0.16, 0.26, 1.0))
		_drawer.draw_circle(lens_c, 2.2 * ui_k, Color(0.34, 0.70, 0.96, 0.95))
		var di_lbl := "DYNAMIC ISLAND"
		var di_pos := Vector2(maxf(4.0, di_rect.position.x - 4.0 * ui_k), di_rect.position.y - 8.0 * ui_k)
		_drawer.draw_string_outline(font, di_pos, di_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, lbl_sz, maxi(3, int(roundf(3.0 * ui_k))), Color(0, 0, 0, 0.92))
		_drawer.draw_string(font, di_pos, di_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, lbl_sz, Color(1.0, 0.62, 0.46, 0.95))
	else:
		var di_w := clampf(vs.x * 0.32, 108.0 * ui_k, 180.0 * ui_k)
		var di_h := minf(26.0 * ui_k, maxf(16.0 * ui_k, safe.y * 0.48))
		var di_rect := Rect2((vs.x - di_w) * 0.5, 10.0 * ui_k, di_w, di_h)
		_drawer.draw_rect(di_rect, Color(0.03, 0.035, 0.045, 0.96), true)
		_drawer.draw_rect(di_rect, Color(0.32, 0.38, 0.44, 0.90), false, 1.5 * ui_k)

	var hi_w := clampf(vs.x * 0.22, 130.0 * ui_k, 380.0)
	var hi_h := 5.0 * ui_k
	var hi_y := vs.y - maxf(9.0 * ui_k, safe.w * 0.32)
	var hi_rect := Rect2((vs.x - hi_w) * 0.5, hi_y, hi_w, hi_h)
	_drawer.draw_rect(hi_rect, Color(0.95, 0.97, 1.0, 0.85), true)
	var hi_lbl := "HOME INDICATOR"
	var hi_lbl_w := 140.0 * ui_k
	_drawer.draw_string_outline(font, Vector2((vs.x - hi_lbl_w) * 0.5, hi_y - 4.0 * ui_k), hi_lbl,
			HORIZONTAL_ALIGNMENT_CENTER, hi_lbl_w, lbl_sz, maxi(3, int(roundf(3.0 * ui_k))), Color(0, 0, 0, 0.92))
	_drawer.draw_string(font, Vector2((vs.x - hi_lbl_w) * 0.5, hi_y - 4.0 * ui_k), hi_lbl,
			HORIZONTAL_ALIGNMENT_CENTER, hi_lbl_w, lbl_sz, Color(0.92, 0.96, 1.0, 0.85))


func _draw_stick(c: Control, center: Vector2, knob: Vector2, alpha: float,
		is_left_override: Variant = null, sr_override: float = -1.0) -> void:
	var sr := sr_override if sr_override > 0.0 else _radius
	var is_left := bool(is_left_override) if is_left_override != null else (center.distance_squared_to(_left_center) < 1.0)
	var base := Color(0.03, 0.06, 0.09, 0.38 * alpha)
	var rim := Color(0.70, 0.86, 1.0, 0.45 * alpha)
	var cross := Color(0.70, 0.86, 1.0, 0.20 * alpha)
	var knob_col := Color(0.80, 0.93, 1.0, 0.42 * alpha)
	if _touch_floating_sticks and _floating_glow > 0.01:
		var glow := Color(0.55, 0.92, 1.0, 0.35 * _floating_glow * alpha)
		c.draw_arc(center, sr + 6.0, 0.0, TAU, 64, glow, 6.0, true)
		c.draw_arc(center, sr + 11.0, 0.0, TAU, 64,
				Color(glow.r, glow.g, glow.b, glow.a * 0.4), 4.0, true)
	c.draw_circle(center, sr, base)
	c.draw_arc(center, sr, 0.0, TAU, 64, rim, 2.0, true)
	c.draw_line(center - Vector2(sr * 0.78, 0.0),
			center + Vector2(sr * 0.78, 0.0), cross, 1.0, true)
	c.draw_line(center - Vector2(0.0, sr * 0.78),
			center + Vector2(0.0, sr * 0.78), cross, 1.0, true)
	c.draw_circle(center, 2.0, Color(0.70, 0.86, 1.0, 0.45 * alpha))
	if is_left:
		var gauge_r := sr + 5.0
		var a0 := PI * 0.5
		var track := Color(0.70, 0.86, 1.0, 0.16 * alpha)
		c.draw_arc(center, gauge_r, a0, a0 + PI, 48, track, 3.0, true)
		var thr := clampf(throttle, 0.0, 1.0)
		var hover_frac := 0.45
		var yellow := Color(1.0, 0.84, 0.20, 0.90 * alpha)
		var cyan := Color(0.30, 0.92, 1.0, 0.92 * alpha)
		c.draw_arc(center, gauge_r, a0, a0 + PI * minf(thr, hover_frac),
				32, yellow, 4.0, true)
		if thr > hover_frac:
			c.draw_arc(center, gauge_r, a0 + PI * hover_frac, a0 + PI * thr,
					32, cyan, 4.0, true)
		var hv := Vector2.from_angle(a0 + PI * hover_frac)
		c.draw_line(center + hv * (gauge_r - 5.0), center + hv * (gauge_r + 5.0),
				Color(0.38, 0.96, 0.62, 0.85 * alpha), 2.0, true)
		var thr_text := _tx("GAS %d%%", "THR %d%%") % int(round(thr * 100.0))
		var font := ThemeDB.fallback_font
		c.draw_string_outline(font, center + Vector2(-sr, sr * 0.62), thr_text,
				HORIZONTAL_ALIGNMENT_CENTER, sr * 2.0, 13, 3,
				Color(0.02, 0.05, 0.08, 0.8 * alpha))
		c.draw_string(font, center + Vector2(-sr, sr * 0.62), thr_text,
				HORIZONTAL_ALIGNMENT_CENTER, sr * 2.0, 13,
				(cyan if thr > hover_frac else yellow))
		var hover_y := center.y + (0.5 - 0.45) * 2.0 * sr
		var tick_col := Color(0.38, 0.96, 0.62, 0.78 * alpha) if absf(throttle - 0.45) < 0.038 \
				else Color(0.95, 0.78, 0.36, 0.42 * alpha)
		c.draw_line(Vector2(center.x - sr * 0.92, hover_y),
				Vector2(center.x - sr * 0.64, hover_y), tick_col, 2.5, true)
		c.draw_line(Vector2(center.x + sr * 0.64, hover_y),
				Vector2(center.x + sr * 0.92, hover_y), tick_col, 2.5, true)
	var tick_axis := Color(1.0, 0.95, 0.55, 0.75 * alpha)
	var kx := clampf(knob.x, -sr, sr)
	var ky := clampf(knob.y, -sr, sr)
	c.draw_line(center + Vector2(kx, sr - 6.0), center + Vector2(kx, sr + 1.0),
			tick_axis, 2.0, true)
	c.draw_line(center + Vector2(sr - 6.0, ky), center + Vector2(sr + 1.0, ky),
			tick_axis, 2.0, true)
	var knob_pos := center + knob
	var knob_r := sr * 0.29
	c.draw_circle(knob_pos, knob_r, knob_col)
	c.draw_arc(knob_pos, knob_r, 0.0, TAU, 32, rim, 1.5, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		# Do not keep a throttle value when the phone is backgrounded.
		_reset_sticks()


func _exit_tree() -> void:
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_layout):
		vp.size_changed.disconnect(_layout)
	if _setup_timer != null and is_instance_valid(_setup_timer):
		_setup_timer.stop()
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
		_root = null
		_drawer = null
		_setup_root = null
		_setup_panel = null
		_setup_timer = null
