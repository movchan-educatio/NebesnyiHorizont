extends "res://GUI/mobile/MobileMenu.gd"

const TABS := ["main", "play", "drone", "controls", "rates", "settings"]
var _icons := {}
var _nav_layout := ""
var _window_button: Button
var _exit_button: Button
var _pending_model := Vector2i(-1, -1)
var _request_id := 0


func _ready() -> void:
	var first_launch := not get_tree().root.has_node("DesktopUI")
	var window := get_window()
	var bounds := Rect2i(window.position, window.size)
	var windowed := window.mode == Window.MODE_WINDOWED
	if first_launch:
		var ui := preload("res://tools/pc/interface.gd").new()
		ui.name = "DesktopUI"
		get_tree().root.add_child.call_deferred(ui)
	super()
	for preview in [_hero_viewport, _hangar_viewport, _radio_viewport]:
		if is_instance_valid(preview):
			preview.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Settings reloads when returning from a map or opening pause options.
	# Preserve a manually resized desktop window across those transitions.
	if not first_launch and windowed:
		window.mode = Window.MODE_WINDOWED
		window.unresizable = false
		window.size = bounds.size
		window.position = bounds.position
	# Apply the phone skin to a local theme, never MenuUI's cached Theme.
	theme = theme.duplicate()
	MenuUI._apply_mobile_theme(theme)
	if not is_pause_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_window_button = _desktop_button("⛶", _toggle_window)
		_exit_button = _desktop_button("×", get_tree().quit)
	_refresh_desktop_text()


func _desktop_button(caption: String, action: Callable) -> Button:
	var button := _button(caption, 42, false, "ghost")
	button.custom_minimum_size = Vector2(62, 62)
	button.add_theme_font_override("font", ThemeDB.fallback_font)
	button.add_theme_font_size_override("font_size", 32)
	button.pressed.connect(action)
	_chips.add_child(button)
	return button


func _toggle_window() -> void:
	var fullscreen := get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	Graphics.graphics_settings["window_mode"] = Graphics.WindowMode.WINDOW if fullscreen else Graphics.WindowMode.FULLSCREEN
	Graphics.update_window_mode()
	if fullscreen:
		get_window().size = Vector2i(DisplayServer.screen_get_size() * 0.8)
		get_window().move_to_center()
	Graphics.save_graphics_settings()


func _refresh_desktop_text() -> void:
	var english := MenuUI.is_english()
	if is_instance_valid(_start_hint) and not Global.is_tutorial_completed():
		_start_hint.text = "Learn to take off and hover." if english else "Навчіться злітати й зависати."
	if is_instance_valid(_window_button):
		_window_button.tooltip_text = ("Toggle fullscreen" if english else "На весь екран / у вікні") + "  F11"
		_exit_button.tooltip_text = "Exit game" if english else "Вийти з гри"


func _apply_language_in_place() -> void:
	_nav_layout = ""
	super()
	_refresh_desktop_text()


func _build_settings_tab_gfx() -> void:
	super()
	var page: Control = _settings_panels["gfx"]
	for label in page.find_children("*", "Label", true, false):
		match label.text:
			"GRAPHICS & MOBILE OPTIMIZATION", "ГРАФІКА ТА ОПТИМІЗАЦІЯ ДЛЯ iOS":
				label.text = "GRAPHICS & PERFORMANCE" if MenuUI.is_english() else "ГРАФІКА ТА ПРОДУКТИВНІСТЬ"
			"3D scale 75–82%, lighter shadows, heavy post-FX & MSAA off, cool iPhone chassis", "Масштаб 3D 75–82%, легші тіні, без важких пост-ефектів та MSAA — холодний корпус":
				label.text = "Reduces GPU load" if MenuUI.is_english() else "Зменшує навантаження на відеокарту"
		if "MENU/PAUSE:" in label.text or "МЕНЮ/ПАУЗА:" in label.text:
			label.text = "F11  ·  Toggle fullscreen" if MenuUI.is_english() else "F11  ·  На весь екран / у вікні"
	for option in page.find_children("*", "OptionButton", true, false):
		for i in option.item_count:
			var caption: String = option.get_item_text(i)
			if "iPhone" in caption or "ProMotion" in caption:
				option.set_item_text(i, caption.get_slice(" ", 0))


func _update_status() -> void:
	super()
	if is_instance_valid(_input_label) and _input_label.text == MenuUI.translate_text("ВХІД: СЕНСОР") and not TouchControls.touch_mode:
		_input_label.text = "INPUT: PC" if MenuUI.is_english() else "ВХІД: ПК"


func _read_mobile_safe_area() -> Dictionary:
	var edges := super()
	# Keep the action rows within reach on ultrawide displays.
	var gutter := maxf(22, (_vsize().x - 2380) * 0.5)
	edges.left = maxf(edges.left, gutter)
	edges.right = maxf(edges.right, gutter)
	return edges


func _is_mobile_prefetch_disabled() -> bool:
	# DroneCatalog disables threaded GLB requests on 4.8. Skip the empty
	# polling loop and both timers, leaving its bounded model cache intact.
	return DroneCatalog._disable_threaded_prefetch()


func _load_hangar_model(preset_idx: int) -> void:
	# Both tab selection and viewport activation may request the same
	# preview during its two-frame settle. Only build that instance once.
	var request := Vector2i(preset_idx, DroneCustomizationScript.get_config_revision())
	if request == _pending_model:
		return
	_pending_model = request
	_request_id += 1
	var ticket := _request_id
	await super(preset_idx)
	if ticket == _request_id:
		_pending_model = Vector2i(-1, -1)


func _capsule_icon(kind: String, col: Color, icon_px: int = 30) -> Texture2D:
	var key := kind + col.to_html()
	if not _icons.has(key):
		_icons[key] = super(kind, col, 40)
	return _icons[key]


func _update_nav_capsule() -> void:
	if not is_instance_valid(_nav_capsule) or _nav_buttons.is_empty():
		return
	var wide := _vsize().x >= 2170
	var key := str([wide, _current, is_pause_mode, MenuUI.is_english()])
	if key == _nav_layout:
		return
	_nav_layout = key
	super()
	var rail := VoltTheme.capsule_box()
	if wide:
		rail.set_corner_radius_all(52)
	_nav_capsule.add_theme_stylebox_override("panel", rail)
	for id in TABS:
		var button: Button = _nav_buttons[id]
		var title := str(button.get_meta("en" if MenuUI.is_english() else "ua"))
		button.custom_minimum_size = Vector2(230 if wide else 96, 96)
		button.text = title if wide else ""
		button.tooltip_text = "%s  F%d" % [title, TABS.find(id) + 1]
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if wide else HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_font_override("font", VoltTheme.font_ui_bold())
		button.add_theme_font_size_override("font_size", 21)
		button.add_theme_color_override("font_color", VoltTheme.TEXT_DARK if id == _current else VoltTheme.TEXT)
		button.add_theme_color_override("font_hover_color", VoltTheme.TEXT_DARK if id == _current else VoltTheme.TEXT)
		button.add_theme_color_override("font_focus_color", VoltTheme.TEXT_DARK if id == _current else VoltTheme.TEXT)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _handing_off_loading or SceneLoader.is_loading():
		return
	if not event.is_pressed() or event.is_echo():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var key := (event as InputEventKey).keycode if event is InputEventKey else KEY_NONE
	var pad := (event as InputEventJoypadButton).button_index if event is InputEventJoypadButton else -1
	var back: bool = key == KEY_ESCAPE or pad == JOY_BUTTON_B or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_XBUTTON1)
	for modal in ["MobileLegalModal", "MobileBtGuideModal", "MobileElrsGuideModal", "MultiplayerLobbyModal"]:
		var overlay := get_node_or_null(modal)
		if overlay != null:
			if back:
				overlay.queue_free()
				accept_event()
			return
	if is_instance_valid(_briefing_modal) and _briefing_modal.visible:
		if back:
			_briefing_modal.hide()
			accept_event()
		return
	if back and (_current != "main" or is_pause_mode):
		_on_back()
		accept_event()
	elif not is_pause_mode and _auto_target.is_empty():
		if key == KEY_F11:
			_toggle_window()
			accept_event()
		elif key >= KEY_F1 and key <= KEY_F6:
			_show(TABS[key - KEY_F1])
			accept_event()
		elif pad in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			var step := 1 if pad == JOY_BUTTON_RIGHT_SHOULDER else -1
			_show(TABS[posmod(TABS.find(_current) + step, TABS.size())])
			accept_event()
