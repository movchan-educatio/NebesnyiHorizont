extends MarginContainer


signal resumed
signal menu

const MAIN_MENU := "res://GUI/MainMenu.tscn"
const MenuIcons = preload("res://GUI/ui/MenuIcons.gd")
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")

@onready var panel := $PanelContainer
@onready var vbox := $PanelContainer/VBoxContainer
@onready var btn_resume := $PanelContainer/VBoxContainer/ButtonResume
@onready var btn_quad := $PanelContainer/VBoxContainer/ButtonQuad
@onready var btn_help := $PanelContainer/VBoxContainer/ButtonHelp
@onready var btn_options := $PanelContainer/VBoxContainer/ButtonOptions
@onready var btn_main_menu := $PanelContainer/VBoxContainer/ButtonMainMenu
var btn_switch_drone: Button
var btn_controls: Button
var btn_touch_sticks: Button
var btn_hud_layout: Button
var btn_weather: Button
var btn_time_of_day: Button
var btn_dvr_replay: Button
var btn_acro_academy: Button
var btn_track_editor: Button
var btn_quit: Button

var quad_settings: Control = null
var options_menu: Control = null
var mobile_menu: Control = null

var can_show := true
var can_resume := true
var _bg: Control = null
var _saved_hud_vis := {}
var _hud_suppressed := false
var _drone_was_frozen := false
var _pause_freeze_applied := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = MenuUI.theme()
	_apply_military_styling()
	visibility_changed.connect(_on_visibility_changed)

	_bind_button(btn_resume, Callable(self, "_on_resume_pressed"))
	_bind_button(btn_switch_drone, Callable(self, "_on_switch_drone_pressed"))
	_bind_button(btn_controls, Callable(self, "_on_controls_pressed"))
	_bind_button(btn_touch_sticks, Callable(self, "_on_touch_sticks_toggled"))
	_bind_button(btn_hud_layout, Callable(self, "_on_hud_layout_pressed"))
	_bind_button(btn_weather, Callable(self, "_on_weather_cycle_pressed"))
	_bind_button(btn_time_of_day, Callable(self, "_on_time_of_day_pressed"))
	_bind_button(btn_dvr_replay, Callable(self, "_on_dvr_replay_pressed"))
	_bind_button(btn_acro_academy, Callable(self, "_on_acro_academy_pressed"))
	_bind_button(btn_track_editor, Callable(self, "_on_track_editor_pressed"))
	_bind_button(btn_quad, Callable(self, "_on_quad_pressed"))
	if btn_help != null:
		btn_help.visible = false
	_bind_button(btn_options, Callable(self, "_on_options_pressed"))
	_bind_button(btn_main_menu, Callable(self, "_on_main_menu_pressed"))
	_bind_button(btn_quit, Callable(self, "_on_quit_pressed"))
	MenuUI.localize_tree(self)

	add_Sibling_Menus()


func _bind_button(b: Button, target: Callable) -> void:
	if b == null:
		return
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not b.pressed.is_connected(target):
		b.pressed.connect(target)
	if not b.mouse_entered.is_connected(b.grab_focus):
		b.mouse_entered.connect(b.grab_focus)


func _process(_delta: float) -> void:
	if visible and DisplayServer.get_name() != "headless":
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _apply_military_styling() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_%s" % side, 0)

	var mobile_ui := MenuUI.is_mobile_ui()
	_bg = MenuUI.background(VoltThemeScript.BG if mobile_ui else MenuUI.FPV_BG, false)
	add_child(_bg)
	move_child(_bg, 0)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	MenuUI.full_rect(center)
	remove_child(panel)
	add_child(center)
	center.add_child(panel)

	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var pause_vp := get_viewport_rect().size
	var pause_safe := MenuUI.mobile_safe_margin(pause_vp) if mobile_ui else 20.0
	# On a phone the old 640-unit card was only ~27% of the 1280-wide capture
	# and the 54-unit rows were hard to hit.  An 1180-unit card with 84-unit
	# rows doubles the text size while still fitting 1080 units of canvas
	# height with the safe areas.
	panel.custom_minimum_size = Vector2(
			minf(1180.0 if mobile_ui else 540.0,
					pause_vp.x - pause_safe * 2.0), 0)
	if mobile_ui:
		panel.add_theme_stylebox_override("panel", VoltThemeScript.panel_box(
				Color(0.039, 0.039, 0.045, 0.96), VoltThemeScript.YELLOW_BORDER, 2, 22, 40, 34, 16))
	else:
		panel.add_theme_stylebox_override("panel", MenuUI._style(
				MenuUI.PANEL, MenuUI.BORDER_HIGHLIGHT, 2, 4, 32, 28, 6))
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_theme_constant_override("separation", 16 if mobile_ui else 12)

	var header := MenuUI.section("БОЙОВИЙ FPV СИМУЛЯТОР // ПАУЗА", "ESC")
	vbox.add_child(header)
	vbox.move_child(header, 0)
	if mobile_ui:
		for lbl in header.find_children("*", "Label", true, false):
			var hl := lbl as Label
			hl.add_theme_font_override("font", VoltThemeScript.font_mono())
			hl.add_theme_font_size_override("font_size", 18)
			hl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)

	var title_lbl := vbox.get_node_or_null("Title") as Label
	if title_lbl != null:
		title_lbl.text = "РЕЖИМ ПАУЗИ"
		title_lbl.add_theme_font_size_override("font_size", 34 if mobile_ui else 24)
		if mobile_ui:
			title_lbl.add_theme_font_override("font", VoltThemeScript.font_display())
			title_lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
		else:
			title_lbl.add_theme_color_override("font_color", MenuUI.FPV_AMBER)
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Create Dedicated Controls & Touch Toggle Buttons
	btn_switch_drone = Button.new()
	btn_switch_drone.name = "ButtonSwitchDrone"
	vbox.add_child(btn_switch_drone)

	btn_controls = Button.new()
	btn_controls.name = "ButtonControls"
	vbox.add_child(btn_controls)

	btn_touch_sticks = Button.new()
	btn_touch_sticks.name = "ButtonTouchSticks"
	vbox.add_child(btn_touch_sticks)

	btn_hud_layout = Button.new()
	btn_hud_layout.name = "ButtonHudLayout"
	vbox.add_child(btn_hud_layout)

	btn_weather = Button.new()
	btn_weather.name = "ButtonWeather"
	vbox.add_child(btn_weather)

	btn_time_of_day = Button.new()
	btn_time_of_day.name = "ButtonTimeOfDay"
	vbox.add_child(btn_time_of_day)

	btn_dvr_replay = Button.new()
	btn_dvr_replay.name = "ButtonDvrReplay"
	vbox.add_child(btn_dvr_replay)

	btn_acro_academy = Button.new()
	btn_acro_academy.name = "ButtonAcroAcademy"
	vbox.add_child(btn_acro_academy)

	btn_track_editor = Button.new()
	btn_track_editor.name = "ButtonTrackEditor"
	vbox.add_child(btn_track_editor)

	btn_quit = Button.new()
	btn_quit.name = "ButtonQuit"
	vbox.add_child(btn_quit)

	# Ensure clean order: header -> title -> resume -> switch_drone -> dvr_replay -> acro_academy -> track_editor -> controls -> touch_sticks -> hud_layout -> weather -> time_of_day -> quad -> options -> main_menu -> quit
	var desired_order := [header, title_lbl, btn_resume, btn_switch_drone, btn_dvr_replay, btn_acro_academy, btn_track_editor, btn_controls, btn_touch_sticks, btn_hud_layout, btn_weather, btn_time_of_day, btn_quad, btn_options, btn_main_menu, btn_quit]
	var order_idx := 0
	for el in desired_order:
		if el != null and el.get_parent() == vbox:
			vbox.move_child(el, order_idx)
			order_idx += 1

	var pause_btn_height := 64.0 if mobile_ui else 42.0
	var btn_list := [btn_resume, btn_switch_drone, btn_dvr_replay, btn_acro_academy, btn_track_editor, btn_controls, btn_touch_sticks, btn_hud_layout, btn_weather, btn_time_of_day, btn_quad, btn_options, btn_main_menu, btn_quit]

	for b in btn_list:
		if b != null:
			b.custom_minimum_size = Vector2(0, pause_btn_height)
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.add_theme_font_size_override("font_size", 24 if mobile_ui else 16)

	btn_resume.text = "  ПРОДОВЖИТИ ПОЛІТ"
	btn_resume.icon = MenuIcons.icon_play(VoltThemeScript.TEXT_DARK if mobile_ui else Color(0.06, 0.09, 0.07), 24 if mobile_ui else 18)
	btn_resume.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	var sec_icon_col := VoltThemeScript.YELLOW if mobile_ui else Color(0.85, 0.95, 0.88)
	btn_switch_drone.text = "  ЗМІНИТИ ДРОН (МІСІЯ)"
	btn_switch_drone.icon = MenuIcons.icon_hangar(VoltThemeScript.YELLOW if mobile_ui else Color(0.75, 0.96, 0.72), 22 if mobile_ui else 18)
	btn_switch_drone.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	btn_controls.text = "  ПУЛЬТ ТА КАЛІБРУВАННЯ"
	btn_controls.icon = MenuIcons.icon_radio(sec_icon_col, 22 if mobile_ui else 18)
	btn_controls.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_sync_touch_sticks_button()

	btn_hud_layout.text = "  CUSTOMIZE HUD (POS / SIZE)" if MenuUI.is_english() else "  НАЛАШТУВАТИ HUD (ПОЗИЦІЯ / РОЗМІР)"
	btn_hud_layout.icon = MenuIcons.icon_sliders(sec_icon_col, 22 if mobile_ui else 18)
	btn_hud_layout.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_sync_weather_button()
	btn_weather.icon = MenuIcons.icon_camera(sec_icon_col, 22 if mobile_ui else 18)
	btn_weather.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_sync_time_of_day_button()
	btn_time_of_day.icon = MenuIcons.icon_camera(sec_icon_col, 22 if mobile_ui else 18)
	btn_time_of_day.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	btn_dvr_replay.text = "  DVR REPLAY & BLACKBOX" if MenuUI.is_english() else "  DVR РЕПЛЕЙ ТА BLACKBOX"
	btn_dvr_replay.icon = MenuIcons.icon_camera(VoltThemeScript.YELLOW if mobile_ui else Color(0.36, 0.85, 1.0), 22 if mobile_ui else 18)
	btn_dvr_replay.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	btn_acro_academy.text = "  PRO ACRO ACADEMY (10 LESSONS)" if MenuUI.is_english() else "  АКАДЕМІЯ PRO ACRO (10 УРОКІВ)"
	btn_acro_academy.icon = MenuIcons.icon_rates(VoltThemeScript.YELLOW if mobile_ui else Color(0.32, 0.92, 1.0), 22 if mobile_ui else 18)
	btn_acro_academy.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn_acro_academy.visible = (Global.play_mode != Global.PlayMode.COMBAT)

	btn_track_editor.text = "  3D TRACK & MISSION EDITOR" if MenuUI.is_english() else "  3D-РЕДАКТОР ТРАС І МІСІЙ"
	btn_track_editor.icon = MenuIcons.icon_sliders(VoltThemeScript.YELLOW if mobile_ui else Color(0.95, 0.85, 0.25), 22 if mobile_ui else 18)
	btn_track_editor.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	btn_quad.text = "  РЕЙТИ ТА ЕКСПО БОРТУ"
	btn_quad.icon = MenuIcons.icon_rates(sec_icon_col, 22 if mobile_ui else 18)
	btn_quad.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	btn_options.text = "  НАЛАШТУВАННЯ ГРИ ТА РЕБ"
	btn_options.icon = MenuIcons.icon_settings(sec_icon_col, 22 if mobile_ui else 18)
	btn_options.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	btn_main_menu.text = "  ДО ГОЛОВНОГО МЕНЮ"
	btn_main_menu.icon = MenuIcons.icon_home(VoltThemeScript.STONE if mobile_ui else Color(0.85, 0.95, 0.88), 22 if mobile_ui else 18)
	btn_main_menu.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

	btn_quit.text = "  ВИЙТИ З СИМУЛЯТОРА"
	btn_quit.icon = MenuIcons.icon_close(VoltThemeScript.DANGER if mobile_ui else Color(0.95, 0.45, 0.45), 22 if mobile_ui else 18)
	btn_quit.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# SceneTree.quit() is a no-op on iOS (Apple manages app lifetime).  Hide the
	# dead control instead of leaving a button that appears broken.
	if OS.get_name() == "iOS" or OS.has_feature("ios") \
			or OS.has_environment("SIMULATE_IOS"):
		btn_quit.visible = false
		var ios_hint := Label.new()
		ios_hint.text = "iOS: закрий гру свайпом догори"
		ios_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ios_hint.add_theme_font_size_override("font_size", 15)
		ios_hint.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM if mobile_ui else MenuUI.MUTED)
		vbox.add_child(ios_hint)

	if mobile_ui:
		VoltThemeScript.apply_button_variant(btn_resume, "primary", 14)
		btn_resume.add_theme_font_override("font", VoltThemeScript.font_display())
		for b in [btn_switch_drone, btn_dvr_replay, btn_acro_academy, btn_track_editor, btn_controls, btn_touch_sticks, btn_hud_layout, btn_weather, btn_time_of_day, btn_quad, btn_options, btn_main_menu]:
			VoltThemeScript.apply_button_variant(b, "secondary", 12)
		VoltThemeScript.apply_button_variant(btn_quit, "danger", 12)
	else:
		var primary := MenuUI.feel_style(Color(0.62, 0.74, 0.55, 1.0),
				MenuUI.FPV_GREEN, 2, 12, 16, 8)
		var primary_hover := MenuUI.feel_style(Color(0.70, 0.82, 0.62, 1.0),
				MenuUI.FPV_GREEN, 2, 12, 16, 8)
		btn_resume.add_theme_stylebox_override("normal", primary)
		btn_resume.add_theme_stylebox_override("hover", primary_hover)
		btn_resume.add_theme_stylebox_override("focus", primary_hover)
		btn_resume.add_theme_stylebox_override("pressed", MenuUI.feel_style(
				Color(0.10, 0.22, 0.15, 1.0), MenuUI.FPV_GREEN, 2, 12, 16, 8))
		btn_resume.add_theme_color_override("font_color", Color(0.06, 0.09, 0.07))
		btn_resume.add_theme_color_override("font_hover_color", Color(0.06, 0.09, 0.07))
		btn_resume.add_theme_color_override("font_pressed_color", MenuUI.FPV_TEXT)

		var def_style := MenuUI.feel_style(Color(0.04, 0.08, 0.065, 0.92),
				Color(0.32, 0.48, 0.38, 0.6), 1, 12, 16, 8)
		var def_hover := MenuUI.feel_style(Color(0.08, 0.15, 0.11, 0.96),
				Color(0.45, 0.65, 0.50, 0.85), 1, 12, 16, 8)
		for b in [btn_switch_drone, btn_dvr_replay, btn_controls, btn_touch_sticks, btn_hud_layout, btn_weather, btn_time_of_day, btn_quad, btn_options, btn_main_menu]:
			b.add_theme_stylebox_override("normal", def_style)
			b.add_theme_stylebox_override("hover", def_hover)
			b.add_theme_stylebox_override("focus", def_hover)
			b.add_theme_color_override("font_color", MenuUI.FPV_TEXT)

		var quit_style := MenuUI.feel_style(Color(0.12, 0.04, 0.04, 0.9),
				Color(0.55, 0.25, 0.25, 0.7), 1, 12, 16, 8)
		var quit_hover := MenuUI.feel_style(Color(0.20, 0.06, 0.06, 0.95),
				Color(0.75, 0.35, 0.35, 0.9), 1, 12, 16, 8)
		btn_quit.add_theme_stylebox_override("normal", quit_style)
		btn_quit.add_theme_stylebox_override("hover", quit_hover)
		btn_quit.add_theme_stylebox_override("focus", quit_hover)
		btn_quit.add_theme_color_override("font_color", Color(0.95, 0.7, 0.7))


func _on_visibility_changed() -> void:
	if visible:
		var cur_scene := get_tree().current_scene
		if btn_switch_drone != null:
			btn_switch_drone.visible = cur_scene != null and cur_scene.has_method("open_drone_switcher")
		if btn_dvr_replay != null:
			btn_dvr_replay.visible = cur_scene != null and cur_scene.has_method("has_dvr_replay") \
					and bool(cur_scene.call("has_dvr_replay"))
		if btn_time_of_day != null:
			btn_time_of_day.visible = cur_scene != null and cur_scene.has_method("cycle_time_of_day")
			_sync_time_of_day_button()
		MenuUI.localize_tree(self)
	if visible or (quad_settings != null and quad_settings.visible) or (options_menu != null and options_menu.visible) or (mobile_menu != null and mobile_menu.visible):
		_set_flight_hud_suppressed(true)
	else:
		_set_flight_hud_suppressed(false)


func add_Sibling_Menus() -> void:
	# Submenus (QuadSettings, OptionsMenu, MobileMenu) are instantiated lazily on
	# first open so scene startup never pays for hidden UI/3D menu viewports.
	pass


func _ensure_quad_settings() -> Control:
	if quad_settings != null and is_instance_valid(quad_settings):
		return quad_settings
	var scene = load("res://GUI/QuadSettingsMenu.tscn")
	if not (scene is PackedScene):
		return null
	quad_settings = (scene as PackedScene).instantiate() as Control
	quad_settings.visible = false
	quad_settings.process_mode = Node.PROCESS_MODE_ALWAYS
	var sibling_parent := get_parent()
	if sibling_parent != null:
		sibling_parent.add_child(quad_settings)
	quad_settings.visibility_changed.connect(_on_visibility_changed)
	if quad_settings.has_signal("closed"):
		var _discard = quad_settings.connect("closed", Callable(self, "_on_sub_menu_closed"))
	return quad_settings


func _ensure_options_menu() -> Control:
	if options_menu != null and is_instance_valid(options_menu):
		return options_menu
	var scene = load("res://GUI/OptionsMenu.tscn")
	if not (scene is PackedScene):
		return null
	options_menu = (scene as PackedScene).instantiate() as Control
	options_menu.visible = false
	options_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	var sibling_parent := get_parent()
	if sibling_parent != null:
		sibling_parent.add_child(options_menu)
	options_menu.visibility_changed.connect(_on_visibility_changed)
	if options_menu.has_signal("back"):
		var _discard = options_menu.connect("back", Callable(self, "_on_sub_menu_closed"))
	elif options_menu.has_signal("closed"):
		var _discard = options_menu.connect("closed", Callable(self, "_on_sub_menu_closed"))
	return options_menu


func _ensure_mobile_menu() -> Control:
	if mobile_menu != null and is_instance_valid(mobile_menu):
		return mobile_menu
	var mobile_scene = load("res://GUI/mobile/MobileMenu.tscn")
	if not (mobile_scene is PackedScene):
		return null
	mobile_menu = (mobile_scene as PackedScene).instantiate() as Control
	mobile_menu.set_meta("embedded_pause", true)
	mobile_menu.visible = false
	mobile_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	var sibling_parent := get_parent()
	if sibling_parent != null:
		sibling_parent.add_child(mobile_menu)
	mobile_menu.visibility_changed.connect(_on_visibility_changed)
	if mobile_menu.has_signal("closed"):
		var _discard = mobile_menu.connect("closed", Callable(self, "_on_sub_menu_closed"))
	return mobile_menu


func set_hud_suppressed_from_child(suppress: bool) -> void:
	_set_flight_hud_suppressed(suppress)


func _set_flight_hud_suppressed(suppress: bool) -> void:
	if suppress:
		if _hud_suppressed:
			return
		_hud_suppressed = true
		_saved_hud_vis.clear()
		var level_hud = get_scene_hud()
		if level_hud is CanvasLayer:
			_saved_hud_vis["level_hud"] = (level_hud as CanvasLayer).visible
			(level_hud as CanvasLayer).visible = false
		var combat_hud := get_scene_combat_hud()
		if combat_hud != null:
			_saved_hud_vis["combat_hud"] = combat_hud.visible
			combat_hud.visible = false
		var drone := get_scene_drone()
		if drone != null:
			var dhud = drone.get("hud")
			if dhud is CanvasItem:
				_saved_hud_vis["drone_hud"] = (dhud as CanvasItem).visible
				(dhud as CanvasItem).visible = false
	else:
		if not _hud_suppressed:
			return
		_hud_suppressed = false
		var cur_scene := get_tree().current_scene if get_tree() != null else null
		if cur_scene != null and cur_scene.has_method("is_operator_launch_active") \
				and bool(cur_scene.call("is_operator_launch_active")):
			_saved_hud_vis.clear()
			return
		var level_hud = get_scene_hud()
		if level_hud is CanvasLayer and _saved_hud_vis.has("level_hud"):
			(level_hud as CanvasLayer).visible = bool(_saved_hud_vis["level_hud"])
		var combat_hud := get_scene_combat_hud()
		if combat_hud != null and _saved_hud_vis.has("combat_hud"):
			combat_hud.visible = bool(_saved_hud_vis["combat_hud"])
		var drone := get_scene_drone()
		if drone != null and _saved_hud_vis.has("drone_hud"):
			var dhud = drone.get("hud")
			if dhud is CanvasItem:
				(dhud as CanvasItem).visible = bool(_saved_hud_vis["drone_hud"])
		_saved_hud_vis.clear()


func get_scene_hud() -> Node:
	var scene := get_tree().current_scene
	return scene.get("_hud") if scene != null else null


func get_scene_combat_hud() -> CanvasLayer:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("CombatHUD") as CanvasLayer if scene != null else null


func get_scene_drone() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("Drone") if scene != null else null


func _input(event: InputEvent) -> void:
	if !can_show:
		return
	if BluetoothControllerInput != null and BluetoothControllerInput.consumes_raw_event(event):
		return
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.has_method("is_layout_editing") and bool(tc.call("is_layout_editing")):
		return
	var esc_key := false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
			esc_key = true
	if (esc_key or event.is_action_pressed("pause_menu") or event.is_action_pressed("ui_cancel")) and not event.is_echo():
		var quad_vis := quad_settings != null and is_instance_valid(quad_settings) and quad_settings.visible
		var opts_vis := options_menu != null and is_instance_valid(options_menu) and options_menu.visible
		var mob_vis := mobile_menu != null and is_instance_valid(mobile_menu) and mobile_menu.visible
		if !visible and !quad_vis and !opts_vis and !mob_vis:
			accept_event()
			get_tree().paused = true
			_set_drone_frozen(true)
			show_menu(true)
		elif visible and can_resume:
			accept_event()
			_on_resume_pressed()


func show_menu(show_flag: bool) -> void:
	visible = show_flag
	if visible:
		Graphics.set_power_state(Graphics.PowerState.PAUSE)
		_sync_touch_sticks_button()
		_sync_weather_button()
		_set_flight_hud_suppressed(true)
		btn_resume.grab_focus()
		if MenuUI.is_mobile_ui() and panel != null:
			VoltThemeScript.animate_pop_in(panel, 0.18)


func _is_touch_sticks_effectively_on(tc: Node) -> bool:
	var locked := tc != null and tc.has_method("is_controller_locked") and bool(tc.call("is_controller_locked"))
	if locked:
		return false
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null and cur_scene.has_method("is_operator_launch_active") \
			and bool(cur_scene.call("is_operator_launch_active")):
		var op_ctrl := cur_scene.get_node_or_null("OperatorLaunchController")
		if op_ctrl != null and is_instance_valid(op_ctrl) \
				and op_ctrl.has_method("is_controller_mode_active"):
			return not bool(op_ctrl.call("is_controller_mode_active"))
		return true
	return tc != null and (tc.get("touch_mode") == true)


func _sync_touch_sticks_button() -> void:
	if btn_touch_sticks == null:
		return
	var show_toggle := MenuUI.is_mobile_ui() or OS.get_name() == "iOS" \
			or OS.has_environment("TOUCH_CONTROLS") or DisplayServer.is_touchscreen_available()
	btn_touch_sticks.visible = show_toggle
	if not show_toggle:
		return
	var tc := get_node_or_null("/root/TouchControls")
	var sticks_on := _is_touch_sticks_effectively_on(tc)
	btn_touch_sticks.text = "  СЕНСОРНІ СТІКИ: УВІМК (НАТИСНИ ЩОБ ВИМК.)" if sticks_on \
			else "  СЕНСОРНІ СТІКИ: ВИМК (РЕЖИМ ПУЛЬТА)"
	var radio_col := (VoltThemeScript.YELLOW if sticks_on else VoltThemeScript.STONE_DIM) \
			if MenuUI.is_mobile_ui() else (Color(0.95, 0.82, 0.45) if sticks_on else Color(0.55, 0.95, 0.68))
	btn_touch_sticks.icon = MenuIcons.icon_radio(radio_col, 22 if MenuUI.is_mobile_ui() else 18)
	btn_touch_sticks.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _on_touch_sticks_toggled() -> void:
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.has_method("set_controller_only"):
		var currently_on := _is_touch_sticks_effectively_on(tc)
		tc.call("set_controller_only", currently_on)
	_sync_touch_sticks_button()
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null:
		var op_ctrl := cur_scene.get_node_or_null("OperatorLaunchController")
		if op_ctrl != null and is_instance_valid(op_ctrl) \
				and op_ctrl.has_method("refresh_input_mode_ui"):
			op_ctrl.call("refresh_input_mode_ui")


func _on_hud_layout_pressed() -> void:
	show_menu(false)
	_set_flight_hud_suppressed(false)
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.has_method("open_layout_editor"):
		tc.call("open_layout_editor", false, Callable(self, "_on_hud_layout_editor_closed"))
	else:
		show_menu(true)


func _on_hud_layout_editor_closed() -> void:
	show_menu(true)


func _on_resume_pressed() -> void:
	show_menu(false)
	_set_flight_hud_suppressed(false)
	get_tree().paused = false
	_set_drone_frozen(false)
	Graphics.set_power_state(Graphics.PowerState.FLIGHT)
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	emit_signal("resumed")


func _set_drone_frozen(frozen: bool) -> void:
	var d = get_scene_drone()
	if d is Drone:
		var drone := d as Drone
		if frozen:
			if not _pause_freeze_applied:
				_drone_was_frozen = drone.freeze
				_pause_freeze_applied = true
			drone.freeze = true
			drone.linear_velocity = Vector3.ZERO
			drone.angular_velocity = Vector3.ZERO
		else:
			var op_active := false
			var cur_scene := get_tree().current_scene if get_tree() != null else null
			if cur_scene != null and ((cur_scene.has_method("is_operator_launch_active") \
					and bool(cur_scene.call("is_operator_launch_active"))) \
					or (cur_scene.has_method("is_catapult_launch_active") \
					and bool(cur_scene.call("is_catapult_launch_active")))):
				op_active = true
			if _pause_freeze_applied:
				drone.freeze = true if op_active else _drone_was_frozen
				_pause_freeze_applied = false
			elif op_active:
				drone.freeze = true
			if drone.flight_controller != null:
				drone.flight_controller.input = [0.0, 0.0, 0.0, 0.0]


func _sync_weather_button() -> void:
	if btn_weather == null:
		return
	var w := clampi(int(GameSettings.hud_config.get("weather", 0)), 0, 4)
	var names_en := ["CLEAR", "RAIN", "STORM", "NIGHT", "DUST"]
	var names_ua := ["ЯСНО", "ДОЩ", "ГРОЗА", "НІЧ", "ПИЛ"]
	btn_weather.text = ("  WEATHER: %s" % names_en[w]) if MenuUI.is_english() else ("  ПОГОДА: %s" % names_ua[w])


func _on_weather_cycle_pressed() -> void:
	var next_w := (int(GameSettings.hud_config.get("weather", 0)) + 1) % 5
	GameSettings.hud_config["weather"] = next_w
	if next_w == 1 or next_w == 2:
		GameSettings.hud_config["rain_lens_fx"] = true
	GameSettings.save_hud_config()
	_sync_weather_button()


func _sync_time_of_day_button() -> void:
	if btn_time_of_day == null:
		return
	var scene := get_tree().current_scene if get_tree() != null else null
	var is_en := MenuUI.is_english()
	var lbl := "DAY (13:00)" if is_en else "ДЕНЬ (13:00)"
	if scene != null and scene.has_method("get_time_of_day_label"):
		lbl = str(scene.call("get_time_of_day_label", is_en))
	btn_time_of_day.text = ("  TIME: %s" % lbl) if is_en else ("  ЧАС ДОБИ: %s" % lbl)


func _on_time_of_day_pressed() -> void:
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.has_method("cycle_time_of_day"):
		scene.call("cycle_time_of_day")
	_sync_time_of_day_button()


func _on_controls_pressed() -> void:
	show_menu(false)
	_set_flight_hud_suppressed(true)
	var mob := _ensure_mobile_menu()
	if mob != null:
		mob.call("open_tab", "controls", true)
	else:
		var opts := _ensure_options_menu()
		if opts != null:
			opts.visible = true


func _on_dvr_replay_pressed() -> void:
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene == null or not scene.has_method("open_dvr_replay_studio"):
		return
	show_menu(false)
	_set_flight_hud_suppressed(true)
	var opened := bool(scene.call("open_dvr_replay_studio", Callable(self, "_on_sub_menu_closed")))
	if not opened:
		show_menu(true)


func _on_acro_academy_pressed() -> void:
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene == null or not scene.has_method("open_acro_academy"):
		return
	_on_resume_pressed()
	scene.call("open_acro_academy")


func _on_track_editor_pressed() -> void:
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene == null or not scene.has_method("open_track_editor"):
		return
	_on_resume_pressed()
	scene.call("open_track_editor")


func _on_switch_drone_pressed() -> void:
	show_menu(false)
	_set_flight_hud_suppressed(false)
	get_tree().paused = false
	_set_drone_frozen(false)
	Graphics.set_power_state(Graphics.PowerState.FLIGHT)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("open_drone_switcher"):
		scene.call("open_drone_switcher")


func _on_quad_pressed() -> void:
	show_menu(false)
	_set_flight_hud_suppressed(true)
	var mob := _ensure_mobile_menu()
	if mob != null:
		mob.call("open_tab", "rates", true)
	else:
		var qs := _ensure_quad_settings()
		if qs != null:
			qs.call("show_menu", true)


func _on_options_pressed() -> void:
	show_menu(false)
	_set_flight_hud_suppressed(true)
	var mob := _ensure_mobile_menu()
	if mob != null:
		mob.call("open_tab", "settings", true)
	else:
		var opts := _ensure_options_menu()
		if opts != null:
			opts.visible = true


func _on_main_menu_pressed() -> void:
	_set_flight_hud_suppressed(false)
	get_tree().paused = false
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null and mp.has_method("is_in_room") and bool(mp.call("is_in_room")):
		mp.call("leave_room")
	Graphics.set_power_state(Graphics.PowerState.MENU)
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if get_signal_connection_list("menu").size() > 0:
		emit_signal("menu")
	else:
		var target_menu := "res://GUI/mobile/MobileMenu.tscn" if MenuUI.is_mobile_ui() else MAIN_MENU
		var sl := get_node_or_null("/root/SceneLoader")
		if sl != null and sl.has_method("start_menu_load"):
			sl.call("start_menu_load", target_menu)
			return
		var async_loader := load("res://scripts/util/async_scene_loader.gd")
		if async_loader != null and get_tree() != null:
			async_loader.call("load_menu_async", get_tree(), target_menu)
		else:
			get_tree().change_scene_to_file(target_menu)


func _on_quit_pressed() -> void:
	get_tree().paused = false
	get_tree().quit()


func _on_sub_menu_closed() -> void:
	if options_menu != null:
		options_menu.visible = false
	if quad_settings != null:
		quad_settings.visible = false
	if mobile_menu != null:
		mobile_menu.visible = false
	show_menu(true)
