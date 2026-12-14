class_name HudEditorToolbar
extends PanelContainer

const HudLayoutManagerScript := preload("res://scripts/util/hud_layout_manager.gd")

## Shared VoltTheme floating toolbar for live HUD customization:
## supports per-element or global scaling (size), opacity (transparency),
## dragging the toolbar itself out of the way, per-element reset, and full reset.

signal target_mode_changed(is_global: bool)
signal scale_changed(value: float, is_global: bool)
signal scale_committed()
signal opacity_changed(value: float, is_global: bool)
signal opacity_committed()
signal reset_element_pressed()
signal reset_all_pressed()
signal done_pressed()
signal profile_selected(profile_id: String)
signal safe_area_toggled(enabled: bool)
signal cycle_element_requested(delta_idx: int)

var title_label: Label = null
var hint_label: Label = null
var elem_mode_button: Button = null
var global_mode_button: Button = null
var profile_label: Label = null
var profile_buttons: Dictionary = {}
var safe_area_button: Button = null
var scale_label: Label = null
var scale_slider: HSlider = null
var opacity_label: Label = null
var opacity_slider: HSlider = null
var reset_elem_button: Button = null
var reset_button: Button = null
var done_button: Button = null

var _scale_minus_btn: Button = null
var _scale_plus_btn: Button = null
var _opacity_minus_btn: Button = null
var _opacity_plus_btn: Button = null

var _selected_id: String = ""
var _is_global: bool = true
var _dragging := false
var _drag_pointer := -999
var _drag_offset := Vector2.ZERO
var _user_moved := false


func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


func _ready() -> void:
	# The game is paused while editing: every node in the toolbar (buttons,
	# sliders, labels) must keep processing so taps register during pause.
	_force_process_mode_always(self)


func _init() -> void:
	name = "TouchLayoutToolbar"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.039, 0.039, 0.048, 0.96)
	panel_style.border_color = VoltTheme.YELLOW_BORDER
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	panel_style.shadow_size = 14
	panel_style.shadow_offset = Vector2(0, 4)
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 10
	add_theme_stylebox_override("panel", panel_style)

	var vb := VBoxContainer.new()
	vb.name = "VBox"
	vb.add_theme_constant_override("separation", 5)
	add_child(vb)

	var header := HBoxContainer.new()
	header.name = "HeaderBar"
	header.add_theme_constant_override("separation", 8)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(header)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_override("font", VoltTheme.font_display())
	title_label.add_theme_font_size_override("font_size", 14)
	title_label.add_theme_color_override("font_color", VoltTheme.YELLOW)
	title_label.clip_text = true
	header.add_child(title_label)

	var drag_badge := Label.new()
	drag_badge.name = "DragBadge"
	drag_badge.text = "≡"
	drag_badge.add_theme_font_override("font", VoltTheme.font_mono())
	drag_badge.add_theme_font_size_override("font_size", 15)
	drag_badge.add_theme_color_override("font_color", VoltTheme.STONE_DIM)
	header.add_child(drag_badge)

	hint_label = Label.new()
	hint_label.name = "HintLabel"
	hint_label.add_theme_font_override("font", VoltTheme.font_ui())
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", VoltTheme.STONE_DIM)
	hint_label.clip_text = true
	vb.add_child(hint_label)

	var mode_row := HBoxContainer.new()
	mode_row.name = "ModeRow"
	mode_row.add_theme_constant_override("separation", 6)
	vb.add_child(mode_row)

	var prev_elem_btn := Button.new()
	prev_elem_btn.name = "PrevElemBtn"
	prev_elem_btn.text = "◀"
	prev_elem_btn.focus_mode = Control.FOCUS_NONE
	prev_elem_btn.custom_minimum_size = Vector2(30, 30)
	prev_elem_btn.add_theme_font_size_override("font_size", 12)
	VoltTheme.apply_button_variant(prev_elem_btn, "secondary", 6)
	prev_elem_btn.pressed.connect(func(): cycle_element_requested.emit(-1))
	mode_row.add_child(prev_elem_btn)

	elem_mode_button = Button.new()
	elem_mode_button.name = "ElemModeButton"
	elem_mode_button.focus_mode = Control.FOCUS_NONE
	elem_mode_button.custom_minimum_size = Vector2(0, 30)
	elem_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elem_mode_button.clip_text = true
	elem_mode_button.add_theme_font_size_override("font_size", 12)
	elem_mode_button.pressed.connect(func(): _set_global_mode(false))
	mode_row.add_child(elem_mode_button)

	var next_elem_btn := Button.new()
	next_elem_btn.name = "NextElemBtn"
	next_elem_btn.text = "▶"
	next_elem_btn.focus_mode = Control.FOCUS_NONE
	next_elem_btn.custom_minimum_size = Vector2(30, 30)
	next_elem_btn.add_theme_font_size_override("font_size", 12)
	VoltTheme.apply_button_variant(next_elem_btn, "secondary", 6)
	next_elem_btn.pressed.connect(func(): cycle_element_requested.emit(1))
	mode_row.add_child(next_elem_btn)

	global_mode_button = Button.new()
	global_mode_button.name = "GlobalModeButton"
	global_mode_button.focus_mode = Control.FOCUS_NONE
	global_mode_button.custom_minimum_size = Vector2(126, 30)
	global_mode_button.add_theme_font_size_override("font_size", 12)
	global_mode_button.pressed.connect(func(): _set_global_mode(true))
	mode_row.add_child(global_mode_button)

	var profile_safe_row := HBoxContainer.new()
	profile_safe_row.name = "ProfileSafeRow"
	profile_safe_row.add_theme_constant_override("separation", 5)
	vb.add_child(profile_safe_row)

	profile_label = Label.new()
	profile_label.name = "ProfileLabel"
	profile_label.custom_minimum_size.x = 68.0
	profile_label.add_theme_font_override("font", VoltTheme.font_mono())
	profile_label.add_theme_font_size_override("font_size", 11)
	profile_label.add_theme_color_override("font_color", VoltTheme.STONE)
	profile_safe_row.add_child(profile_label)

	profile_buttons.clear()
	for pid in HudLayoutManagerScript.get_profile_ids():
		var pb := Button.new()
		pb.name = "ProfileBtn_" + pid
		pb.focus_mode = Control.FOCUS_NONE
		pb.custom_minimum_size = Vector2(38.0, 28.0)
		pb.add_theme_font_override("font", VoltTheme.font_mono())
		pb.add_theme_font_size_override("font_size", 11)
		pb.pressed.connect(_on_profile_btn_pressed.bind(pid))
		profile_safe_row.add_child(pb)
		profile_buttons[pid] = pb

	var pspacer := Control.new()
	pspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pspacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile_safe_row.add_child(pspacer)

	safe_area_button = Button.new()
	safe_area_button.name = "SafeAreaToggleButton"
	safe_area_button.focus_mode = Control.FOCUS_NONE
	safe_area_button.toggle_mode = true
	safe_area_button.custom_minimum_size = Vector2(168.0, 28.0)
	safe_area_button.add_theme_font_override("font", VoltTheme.font_mono())
	safe_area_button.add_theme_font_size_override("font_size", 11)
	safe_area_button.toggled.connect(_on_safe_area_toggled)
	profile_safe_row.add_child(safe_area_button)

	# Size slider row
	var scale_row := HBoxContainer.new()
	scale_row.name = "ScaleRow"
	scale_row.add_theme_constant_override("separation", 6)
	vb.add_child(scale_row)

	scale_label = Label.new()
	scale_label.custom_minimum_size.x = 104.0
	scale_label.add_theme_font_override("font", VoltTheme.font_mono())
	scale_label.add_theme_font_size_override("font_size", 12)
	scale_label.add_theme_color_override("font_color", VoltTheme.STONE)
	scale_row.add_child(scale_label)

	_scale_minus_btn = _make_step_btn("-", func(): _nudge_scale(-0.05))
	scale_row.add_child(_scale_minus_btn)

	scale_slider = _make_slider(HudLayoutManagerScript.MIN_GLOBAL_SCALE, HudLayoutManagerScript.MAX_GLOBAL_SCALE, 0.05)
	scale_slider.name = "ScaleSlider"
	scale_slider.value_changed.connect(_on_scale_value_changed)
	scale_slider.drag_ended.connect(_on_scale_drag_ended)
	scale_row.add_child(scale_slider)

	_scale_plus_btn = _make_step_btn("+", func(): _nudge_scale(0.05))
	scale_row.add_child(_scale_plus_btn)

	# Opacity slider row
	var opacity_row := HBoxContainer.new()
	opacity_row.name = "OpacityRow"
	opacity_row.add_theme_constant_override("separation", 6)
	vb.add_child(opacity_row)

	opacity_label = Label.new()
	opacity_label.custom_minimum_size.x = 104.0
	opacity_label.add_theme_font_override("font", VoltTheme.font_mono())
	opacity_label.add_theme_font_size_override("font_size", 12)
	opacity_label.add_theme_color_override("font_color", VoltTheme.STONE)
	opacity_row.add_child(opacity_label)

	_opacity_minus_btn = _make_step_btn("-", func(): _nudge_opacity(-0.05))
	opacity_row.add_child(_opacity_minus_btn)

	opacity_slider = _make_slider(HudLayoutManagerScript.MIN_OPACITY, HudLayoutManagerScript.MAX_OPACITY, 0.05)
	opacity_slider.name = "OpacitySlider"
	opacity_slider.value_changed.connect(_on_opacity_value_changed)
	opacity_slider.drag_ended.connect(_on_opacity_drag_ended)
	opacity_row.add_child(opacity_slider)

	_opacity_plus_btn = _make_step_btn("+", func(): _nudge_opacity(0.05))
	opacity_row.add_child(_opacity_plus_btn)

	# Actions row
	var action_row := HBoxContainer.new()
	action_row.name = "ActionRow"
	action_row.add_theme_constant_override("separation", 6)
	vb.add_child(action_row)

	reset_elem_button = Button.new()
	reset_elem_button.name = "TouchLayoutResetElement"
	reset_elem_button.focus_mode = Control.FOCUS_NONE
	reset_elem_button.custom_minimum_size = Vector2(96.0, 34.0)
	reset_elem_button.add_theme_font_size_override("font_size", 12)
	VoltTheme.apply_button_variant(reset_elem_button, "ghost", 8, 8, 4)
	reset_elem_button.pressed.connect(func(): reset_element_pressed.emit())
	action_row.add_child(reset_elem_button)

	reset_button = Button.new()
	reset_button.name = "TouchLayoutReset"
	reset_button.focus_mode = Control.FOCUS_NONE
	reset_button.custom_minimum_size = Vector2(106.0, 34.0)
	reset_button.add_theme_font_size_override("font_size", 12)
	VoltTheme.apply_button_variant(reset_button, "secondary", 8, 8, 4)
	reset_button.pressed.connect(func(): reset_all_pressed.emit())
	action_row.add_child(reset_button)

	done_button = Button.new()
	done_button.name = "TouchLayoutDone"
	done_button.focus_mode = Control.FOCUS_NONE
	done_button.custom_minimum_size = Vector2(110.0, 34.0)
	done_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done_button.add_theme_font_size_override("font_size", 13)
	VoltTheme.apply_button_variant(done_button, "primary", 8, 10, 4)
	done_button.pressed.connect(func(): done_pressed.emit())
	action_row.add_child(done_button)

	refresh_labels()
	sync_state("", true)
	_force_process_mode_always(self)


func _force_process_mode_always(node: Node) -> void:
	if node == null:
		return
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	for child in node.get_children():
		_force_process_mode_always(child)


func _make_step_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(28.0, 28.0)
	b.add_theme_font_override("font", VoltTheme.font_mono())
	b.add_theme_font_size_override("font_size", 14)
	VoltTheme.apply_button_variant(b, "secondary", 6, 4, 2)
	b.pressed.connect(cb)
	return b


func _make_slider(min_v: float, max_v: float, step_v: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = 1.0
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(130.0, 26.0)
	s.add_theme_stylebox_override("slider", VoltTheme.slider_track())
	s.add_theme_stylebox_override("grabber_area", VoltTheme.slider_fill(false))
	s.add_theme_stylebox_override("grabber_area_highlight", VoltTheme.slider_fill(true))
	var knob := VoltTheme.make_volt_knob_texture(18)
	if knob != null:
		s.add_theme_icon_override("grabber", knob)
		s.add_theme_icon_override("grabber_highlight", knob)
	return s


func refresh_labels() -> void:
	if title_label != null:
		title_label.text = _tx("РЕДАКТОР HUD (ПЕРЕТЯГНИ ПАНЕЛЬ)", "HUD EDITOR (DRAG BAR TO MOVE)")
	if hint_label != null:
		hint_label.text = _tx(
			"Тягни елементи по екрану · торкнись елемента або фону",
			"Drag elements on screen · tap an item or empty space")
	if global_mode_button != null:
		global_mode_button.text = _tx("УВЕСЬ HUD", "ALL HUD")
	if reset_elem_button != null:
		reset_elem_button.text = _tx("СКИН. ЕЛЕМ.", "RESET ITEM")
	if reset_button != null:
		reset_button.text = _tx("СКИНУТИ ВСЕ", "RESET ALL")
	if done_button != null:
		done_button.text = _tx("ЗБЕРЕГТИ", "SAVE")
	if profile_label != null:
		profile_label.text = _tx("ПРОФІЛЬ:", "PROFILE:")
	_refresh_mode_buttons()
	refresh_profile_and_safe_area()
	_refresh_value_labels()


func refresh_profile_and_safe_area() -> void:
	var active_pid := HudLayoutManagerScript.get_active_profile()
	for pid in profile_buttons.keys():
		var pb := profile_buttons[pid] as Button
		if pb == null:
			continue
		pb.text = HudLayoutManagerScript.get_profile_label(str(pid))
		VoltTheme.apply_button_variant(pb,
				"active_soft" if str(pid) == active_pid else "ghost", 6, 6, 3)
	if safe_area_button != null:
		var sa_on := HudLayoutManagerScript.is_safe_area_frame_enabled()
		safe_area_button.set_pressed_no_signal(sa_on)
		safe_area_button.text = _tx(
				"iPHONE SAFE AREA: ВКЛ" if sa_on else "iPHONE SAFE AREA: ВИКЛ",
				"iPHONE SAFE AREA: ON" if sa_on else "iPHONE SAFE AREA: OFF")
		VoltTheme.apply_button_variant(safe_area_button,
				"active_soft" if sa_on else "ghost", 6, 8, 3)


func _on_profile_btn_pressed(pid: String) -> void:
	HudLayoutManagerScript.switch_profile(pid, true)
	profile_selected.emit(pid)
	sync_state(_selected_id, _is_global)


func _on_safe_area_toggled(enabled_flag: bool) -> void:
	HudLayoutManagerScript.set_safe_area_frame_enabled(enabled_flag, true)
	refresh_profile_and_safe_area()
	safe_area_toggled.emit(enabled_flag)


func sync_state(selected_id: String, force_global: bool = false) -> void:
	_selected_id = selected_id
	_is_global = force_global or selected_id.is_empty()
	_refresh_mode_buttons()
	if scale_slider != null:
		if _is_global:
			scale_slider.min_value = HudLayoutManagerScript.MIN_GLOBAL_SCALE
			scale_slider.max_value = HudLayoutManagerScript.MAX_GLOBAL_SCALE
			scale_slider.set_value_no_signal(HudLayoutManagerScript.get_global_scale())
		else:
			scale_slider.min_value = HudLayoutManagerScript.MIN_ELEM_SCALE
			scale_slider.max_value = HudLayoutManagerScript.MAX_ELEM_SCALE
			scale_slider.set_value_no_signal(HudLayoutManagerScript.get_element_scale(_selected_id))
	if opacity_slider != null:
		opacity_slider.min_value = HudLayoutManagerScript.MIN_OPACITY
		opacity_slider.max_value = HudLayoutManagerScript.MAX_OPACITY
		var op_val := HudLayoutManagerScript.get_global_opacity() if _is_global \
				else HudLayoutManagerScript.get_element_opacity(_selected_id)
		opacity_slider.set_value_no_signal(op_val)
	if reset_elem_button != null:
		reset_elem_button.disabled = _selected_id.is_empty()
	refresh_profile_and_safe_area()
	_refresh_value_labels()


func is_global_mode() -> bool:
	return _is_global


func get_selected_id() -> String:
	return _selected_id


func reset_toolbar_placement() -> void:
	_user_moved = false
	_dragging = false
	_drag_pointer = -999


func fit_to_viewport(vp: Vector2, safe: Vector4) -> void:
	var w := minf(496.0, maxf(310.0, vp.x - safe.x - safe.z - 24.0))
	var min_sz := get_combined_minimum_size()
	var h := maxf(min_sz.y, 206.0)
	size = Vector2(w, h)
	if not _user_moved:
		var min_y := safe.y + 96.0
		var max_y := maxf(min_y, vp.y - safe.w - h - 84.0)
		position = Vector2((vp.x - w) * 0.5, clampf((vp.y - h) * 0.42, min_y, max_y))
	_clamp_position(vp, safe)


func _clamp_position(vp: Vector2, safe: Vector4) -> void:
	var min_x := safe.x + 6.0
	var max_x := maxf(min_x, vp.x - safe.z - size.x - 6.0)
	var min_y := safe.y + 6.0
	var max_y := maxf(min_y, vp.y - safe.w - size.y - 6.0)
	position = Vector2(clampf(position.x, min_x, max_x), clampf(position.y, min_y, max_y))


func _set_global_mode(global_on: bool) -> void:
	if not global_on and _selected_id.is_empty():
		return
	sync_state(_selected_id, global_on)
	target_mode_changed.emit(_is_global)


func _refresh_mode_buttons() -> void:
	if elem_mode_button != null:
		if _selected_id.is_empty():
			elem_mode_button.text = _tx("ЕЛЕМЕНТ: (НЕ ОБРАНО)", "ITEM: (NONE)")
			elem_mode_button.disabled = true
			VoltTheme.apply_button_variant(elem_mode_button, "ghost", 8, 8, 4)
		else:
			elem_mode_button.disabled = false
			elem_mode_button.text = HudLayoutManagerScript.get_element_display_name(_selected_id)
			VoltTheme.apply_button_variant(elem_mode_button,
					"ghost" if _is_global else "active_soft", 8, 8, 4)
	if global_mode_button != null:
		VoltTheme.apply_button_variant(global_mode_button,
				"active_soft" if _is_global else "ghost", 8, 8, 4)


func _refresh_value_labels() -> void:
	if scale_label != null and scale_slider != null:
		scale_label.text = (_tx("РОЗМІР %d%%", "SIZE %d%%")) % int(roundf(scale_slider.value * 100.0))
	if opacity_label != null and opacity_slider != null:
		opacity_label.text = (_tx("ПРОЗОР %d%%", "ALPHA %d%%")) % int(roundf(opacity_slider.value * 100.0))


func _nudge_scale(delta: float) -> void:
	if scale_slider == null:
		return
	var next_v := clampf(scale_slider.value + delta, scale_slider.min_value, scale_slider.max_value)
	scale_slider.value = next_v
	scale_committed.emit()


func _nudge_opacity(delta: float) -> void:
	if opacity_slider == null:
		return
	var next_v := clampf(opacity_slider.value + delta, opacity_slider.min_value, opacity_slider.max_value)
	opacity_slider.value = next_v
	opacity_committed.emit()


func _on_scale_value_changed(val: float) -> void:
	_refresh_value_labels()
	scale_changed.emit(val, _is_global)


func _on_scale_drag_ended(changed: bool) -> void:
	if changed:
		scale_committed.emit()


func _on_opacity_value_changed(val: float) -> void:
	_refresh_value_labels()
	opacity_changed.emit(val, _is_global)


func _on_opacity_drag_ended(changed: bool) -> void:
	if changed:
		opacity_committed.emit()


## Dragging is handled in _input(): on iOS gui_input never receives
## InputEventScreenTouch/ScreenDrag, so touch drags must be seen here.
## Presses that land on an interactive child (buttons/sliders) are left
## alone so those controls keep receiving their own input.
func _point_on_interactive_child(screen_pos: Vector2) -> bool:
	for node in find_children("*", "BaseButton", true, false):
		var ctrl := node as Control
		if ctrl != null and ctrl.is_visible_in_tree() \
				and ctrl.get_global_rect().has_point(screen_pos):
			return true
	for node in find_children("*", "HSlider", true, false):
		var ctrl := node as Control
		if ctrl != null and ctrl.is_visible_in_tree() \
				and ctrl.get_global_rect().grow(4.0).has_point(screen_pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var vp_rect := get_viewport_rect()
	var vp := vp_rect.size if vp_rect.size.x > 10.0 else Vector2(1280.0, 720.0)
	var safe := HudLayoutManagerScript.get_safe_insets(vp)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not _dragging:
			if not get_global_rect().has_point(st.position) \
					or _point_on_interactive_child(st.position):
				return
			_dragging = true
			_drag_pointer = st.index
			_drag_offset = global_position - st.position
			get_viewport().set_input_as_handled()
		elif not st.pressed and _dragging and st.index == _drag_pointer:
			_dragging = false
			_drag_pointer = -999
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _dragging and sd.index == _drag_pointer:
			_user_moved = true
			position += sd.relative
			_clamp_position(vp, safe)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not _dragging:
				if not get_global_rect().has_point(mb.position) \
						or _point_on_interactive_child(mb.position):
					return
				_dragging = true
				_drag_pointer = -1
				_drag_offset = global_position - mb.position
			elif not mb.pressed and _dragging and _drag_pointer == -1:
				_dragging = false
				_drag_pointer = -999
	elif event is InputEventMouseMotion and _dragging and _drag_pointer == -1:
		var mm := event as InputEventMouseMotion
		_user_moved = true
		position += mm.relative
		_clamp_position(vp, safe)
