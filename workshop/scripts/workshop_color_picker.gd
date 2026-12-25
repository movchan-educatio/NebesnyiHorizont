class_name WorkshopColorPicker
extends VBoxContainer

## Professional Color Picker widget for DRONE WORKSHOP (Sections 6 & 7).
## Includes:
##   - 6 curated palette tabs (NEUTRAL, RACING, TACTICAL, NEON, PREMIUM, PASTEL — 46 colors)
##   - Interactive 2D HSV Saturation-Value square + Hue rainbow bar (mouse & touch)
##   - Saturation, Brightness (Value), and RGB (R/G/B 0-255) fine sliders
##   - Live HEX input (#RRGGBB), Copy, Paste, Favorite star, Eyedropper, and Factory Reset
##   - Recent Colors, Favorite Colors, and Active Configuration Eyedropper swatch strips

signal color_changed(color: Color, commit_recent: bool)
signal eyedropper_3d_toggled(active: bool)
signal reset_factory_requested()

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")


class SVPadControl extends Control:
	signal sv_changed(s: float, v: float, released: bool)
	var hue: float = 0.0
	var sat: float = 0.0
	var val: float = 1.0
	var _dragging: bool = false
	var _cached_hue: float = -1.0
	var _cached_tex: ImageTexture = null

	func _init() -> void:
		custom_minimum_size = Vector2(0, ThemeTokens.sz(142, 120))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_CROSS

	func set_hsv(h: float, s: float, v: float) -> void:
		hue = fposmod(h, 1.0)
		sat = clampf(s, 0.0, 1.0)
		val = clampf(v, 0.0, 1.0)
		queue_redraw()

	func _ensure_tex() -> void:
		if _cached_tex != null and absf(_cached_hue - hue) < 0.003:
			return
		_cached_hue = hue
		var w := 32
		var h := 32
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for py in range(h):
			var vv := 1.0 - float(py) / float(h - 1)
			for px in range(w):
				var ss := float(px) / float(w - 1)
				img.set_pixel(px, py, Color.from_hsv(hue, ss, vv, 1.0))
		if _cached_tex == null:
			_cached_tex = ImageTexture.create_from_image(img)
		else:
			_cached_tex.update(img)

	func _draw() -> void:
		_ensure_tex()
		var rect := Rect2(Vector2.ZERO, size)
		if _cached_tex != null:
			draw_texture_rect(_cached_tex, rect, false)
		draw_rect(rect, ThemeTokens.BORDER_STRONG, false, 1.5)
		var pt := Vector2(sat * size.x, (1.0 - val) * size.y)
		draw_circle(pt, 6.5, Color(0, 0, 0, 0.72))
		draw_arc(pt, 6.5, 0.0, TAU, 20, Color.WHITE, 2.0, true)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_dragging = mb.pressed
				_pick(mb.position, not mb.pressed)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			_pick((event as InputEventMouseMotion).position, false)
			accept_event()
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			_dragging = st.pressed
			_pick(st.position, not st.pressed)
			accept_event()
		elif event is InputEventScreenDrag and _dragging:
			_pick((event as InputEventScreenDrag).position, false)
			accept_event()

	func _pick(pos: Vector2, released: bool) -> void:
		if size.x < 2.0 or size.y < 2.0:
			return
		sat = clampf(pos.x / size.x, 0.0, 1.0)
		val = clampf(1.0 - pos.y / size.y, 0.0, 1.0)
		queue_redraw()
		sv_changed.emit(sat, val, released)


class HueBarControl extends Control:
	signal hue_changed(h: float, released: bool)
	var hue: float = 0.0
	var _dragging: bool = false
	var _tex: ImageTexture = null

	func _init() -> void:
		custom_minimum_size = Vector2(0, ThemeTokens.sz(28, 24))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_hue(h: float) -> void:
		hue = fposmod(h, 1.0)
		queue_redraw()

	func _ensure_tex() -> void:
		if _tex != null:
			return
		var w := 96
		var img := Image.create(w, 2, false, Image.FORMAT_RGBA8)
		for px in range(w):
			var c := Color.from_hsv(float(px) / float(w - 1), 1.0, 1.0, 1.0)
			img.set_pixel(px, 0, c)
			img.set_pixel(px, 1, c)
		_tex = ImageTexture.create_from_image(img)

	func _draw() -> void:
		_ensure_tex()
		var rect := Rect2(Vector2.ZERO, size)
		if _tex != null:
			draw_texture_rect(_tex, rect, false)
		draw_rect(rect, ThemeTokens.BORDER_STRONG, false, 1.0)
		var x := clampf(hue * size.x, 3.0, maxf(size.x - 3.0, 3.0))
		draw_rect(Rect2(x - 3.0, 0.0, 6.0, size.y), Color.WHITE, false, 2.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_dragging = mb.pressed
				_pick(mb.position, not mb.pressed)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			_pick((event as InputEventMouseMotion).position, false)
			accept_event()
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			_dragging = st.pressed
			_pick(st.position, not st.pressed)
			accept_event()
		elif event is InputEventScreenDrag and _dragging:
			_pick((event as InputEventScreenDrag).position, false)
			accept_event()

	func _pick(pos: Vector2, released: bool) -> void:
		if size.x < 2.0:
			return
		hue = clampf(pos.x / size.x, 0.0, 0.999)
		queue_redraw()
		hue_changed.emit(hue, released)


var _color: Color = Color("F5F7F8")
var _hue: float = 0.0
var _sat: float = 0.0
var _val: float = 0.97
var _active_tab: String = "NEUTRAL" # palette category OR "CUSTOM"
var _eyedropper_open: bool = false
var _eyedropper_3d_active: bool = false
var _config_colors: Array[String] = []
var _suppress_signals: bool = false
var _preview_swatch_sb: StyleBoxFlat = null
var _fav_btn_cached_state: int = -1
var _last_palette_ring_hex: String = ""

# UI nodes
var _preview_swatch: Panel = null
var _color_name_lbl: Label = null
var _hex_input: LineEdit = null
var _copy_btn: Button = null
var _paste_btn: Button = null
var _fav_btn: Button = null
var _eyedropper_btn: Button = null
var _reset_btn: Button = null

var _tab_buttons: Dictionary = {} # tab_id -> Button
var _palette_grid: GridContainer = null
var _custom_panel: VBoxContainer = null
var _sv_pad: SVPadControl = null
var _hue_bar: HueBarControl = null
var _sat_slider: HSlider = null
var _val_slider: HSlider = null
var _sat_val_lbl: Label = null
var _val_val_lbl: Label = null
var _rgb_sliders: Dictionary = {} # "r"/"g"/"b" -> HSlider
var _rgb_labels: Dictionary = {}  # "r"/"g"/"b" -> Label

var _eyedropper_panel: VBoxContainer = null
var _eyedropper_3d_btn: Button = null
var _eyedropper_row: HFlowContainer = null
var _recent_row: HFlowContainer = null
var _fav_row: HFlowContainer = null
var _recent_hdr: Label = null
var _fav_hdr: Label = null
var _feedback_lbl: Label = null


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ThemeTokens.gap(9))
	_build_ui()


func _build_ui() -> void:
	var en := ThemeTokens.is_en()

	# 1. Active color preview + name + HEX field
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", ThemeTokens.gap(10))
	add_child(top)

	var sw_big := ThemeTokens.sz(54, 48)
	_preview_swatch = Panel.new()
	_preview_swatch.custom_minimum_size = Vector2(sw_big, sw_big)
	top.add_child(_preview_swatch)

	var meta_col := VBoxContainer.new()
	meta_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_col.add_theme_constant_override("separation", ThemeTokens.gap(4))
	top.add_child(meta_col)

	_color_name_lbl = ThemeTokens.make_label("Arctic White", ThemeTokens.fs(15), ThemeTokens.text_primary(), "bold")
	_color_name_lbl.clip_text = true
	meta_col.add_child(_color_name_lbl)

	var hex_row := HBoxContainer.new()
	hex_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	meta_col.add_child(hex_row)

	var hex_tag := ThemeTokens.make_label("HEX", ThemeTokens.fs(13), ThemeTokens.text_muted(), "mono")
	hex_row.add_child(hex_tag)

	_hex_input = LineEdit.new()
	_hex_input.name = "ColorHexInput"
	_hex_input.placeholder_text = "#F5F7F8"
	_hex_input.max_length = 7
	_hex_input.custom_minimum_size = Vector2(ThemeTokens.sz(106, 94), ThemeTokens.btn_h(38))
	_hex_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hex_input.add_theme_font_override("font", ThemeTokens.font_mono())
	_hex_input.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.style_line_edit(_hex_input)
	_hex_input.text_submitted.connect(_on_hex_submitted)
	_hex_input.focus_exited.connect(func(): _on_hex_submitted(_hex_input.text))
	hex_row.add_child(_hex_input)

	# 2. Compact action row: Copy / Paste / Eyedropper / Favorite / Reset Factory
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", ThemeTokens.gap(6))
	add_child(tools)

	_copy_btn = _make_tool_btn("CopyColorButton", "copy", "Copy HEX" if en else "Копіювати HEX")
	_copy_btn.pressed.connect(_on_copy_pressed)
	tools.add_child(_copy_btn)

	_paste_btn = _make_tool_btn("PasteColorButton", "paste", "Paste HEX" if en else "Вставити HEX")
	_paste_btn.pressed.connect(_on_paste_pressed)
	tools.add_child(_paste_btn)

	_eyedropper_btn = _make_tool_btn("EyedropperButton", "eyedropper", "Eyedropper" if en else "Піпетка")
	_eyedropper_btn.pressed.connect(_on_toggle_eyedropper)
	tools.add_child(_eyedropper_btn)

	_fav_btn = _make_tool_btn("FavoriteColorButton", "star_outline", "Favorite Color" if en else "Улюблений колір")
	_fav_btn.pressed.connect(_on_toggle_favorite)
	tools.add_child(_fav_btn)

	_reset_btn = _make_tool_btn("ResetFactoryColorButton", "reset", "Reset Factory" if en else "Заводський колір")
	_reset_btn.pressed.connect(func(): reset_factory_requested.emit())
	tools.add_child(_reset_btn)

	_feedback_lbl = ThemeTokens.make_label("", ThemeTokens.fs(13), ThemeTokens.accent(), "mono")
	_feedback_lbl.visible = false
	add_child(_feedback_lbl)

	# 3. Expandable Eyedropper panel (config colors + 3D pick toggle)
	_eyedropper_panel = VBoxContainer.new()
	_eyedropper_panel.visible = false
	_eyedropper_panel.add_theme_constant_override("separation", ThemeTokens.gap(6))
	add_child(_eyedropper_panel)

	var ed_hdr := ThemeTokens.make_label(
			ThemeTokens.tx("ПІПЕТКА КОНФІГУРАЦІЇ", "CONFIGURATION EYEDROPPER"),
			ThemeTokens.fs(13), ThemeTokens.text_muted(), "mono")
	_eyedropper_panel.add_child(ed_hdr)

	_eyedropper_3d_btn = Button.new()
	_eyedropper_3d_btn.name = "Eyedropper3DButton"
	_eyedropper_3d_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	_eyedropper_3d_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	_eyedropper_3d_btn.text = ThemeTokens.tx("Взяти колір із 3D-дрона (клік)", "Pick Color From 3D Drone")
	ThemeTokens.apply_button(_eyedropper_3d_btn, "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(_eyedropper_3d_btn, "crosshair", 18, false)
	_eyedropper_3d_btn.pressed.connect(_on_toggle_3d_eyedropper)
	_eyedropper_panel.add_child(_eyedropper_3d_btn)

	_eyedropper_row = HFlowContainer.new()
	_eyedropper_row.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_eyedropper_row.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	_eyedropper_panel.add_child(_eyedropper_row)

	# 4. Palette Category Tabs + Custom HSV/RGB Tab
	var tab_flow := HFlowContainer.new()
	tab_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	tab_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(tab_flow)

	for cat_id in PaletteScript.CATEGORY_ORDER:
		var tb := Button.new()
		tb.name = "PaletteTab_" + cat_id
		tb.text = PaletteScript.get_category_label(cat_id, en)
		tb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		tb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(tb, "selected" if cat_id == _active_tab else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		tb.pressed.connect(_on_tab_selected.bind(cat_id))
		tab_flow.add_child(tb)
		_tab_buttons[cat_id] = tb

	var custom_tb := Button.new()
	custom_tb.name = "PaletteTab_CUSTOM"
	custom_tb.text = "HSV / RGB"
	custom_tb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	custom_tb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(custom_tb, "selected" if _active_tab == "CUSTOM" else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
	custom_tb.pressed.connect(_on_tab_selected.bind("CUSTOM"))
	tab_flow.add_child(custom_tb)
	_tab_buttons["CUSTOM"] = custom_tb

	# 5. Swatch Grid for curated palettes
	_palette_grid = GridContainer.new()
	_palette_grid.name = "PaletteSwatchGrid"
	_palette_grid.columns = 5
	_palette_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_palette_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(_palette_grid)

	# 6. Custom HSV + RGB Panel
	_custom_panel = VBoxContainer.new()
	_custom_panel.name = "CustomHSVRGBPanel"
	_custom_panel.visible = false
	_custom_panel.add_theme_constant_override("separation", ThemeTokens.gap(8))
	add_child(_custom_panel)

	_sv_pad = SVPadControl.new()
	_sv_pad.sv_changed.connect(_on_sv_changed)
	_custom_panel.add_child(_sv_pad)

	_hue_bar = HueBarControl.new()
	_hue_bar.hue_changed.connect(_on_hue_changed)
	_custom_panel.add_child(_hue_bar)

	# Saturation & Brightness fine sliders
	var sat_pair := _build_slider_row(ThemeTokens.tx("Насиченість (S)", "Saturation (S)"), 0.0, 100.0, 1.0)
	_sat_slider = sat_pair["slider"] as HSlider
	_sat_val_lbl = sat_pair["val_lbl"] as Label
	_sat_slider.value_changed.connect(_on_sat_slider_changed)
	_sat_slider.drag_ended.connect(func(_ch: bool): _emit_color(true))
	_custom_panel.add_child(sat_pair["row"] as Control)

	var val_pair := _build_slider_row(ThemeTokens.tx("Яскравість (V)", "Brightness (V)"), 0.0, 100.0, 1.0)
	_val_slider = val_pair["slider"] as HSlider
	_val_val_lbl = val_pair["val_lbl"] as Label
	_val_slider.value_changed.connect(_on_val_slider_changed)
	_val_slider.drag_ended.connect(func(_ch: bool): _emit_color(true))
	_custom_panel.add_child(val_pair["row"] as Control)

	# RGB 0-255 sliders
	for ch_key in ["r", "g", "b"]:
		var ch_lbl: String = ch_key.to_upper()
		var pair := _build_slider_row("RGB · " + ch_lbl, 0.0, 255.0, 1.0)
		var sl := pair["slider"] as HSlider
		var vl := pair["val_lbl"] as Label
		sl.value_changed.connect(_on_rgb_slider_changed.bind(ch_key))
		sl.drag_ended.connect(func(_c: bool): _emit_color(true))
		_custom_panel.add_child(pair["row"] as Control)
		_rgb_sliders[ch_key] = sl
		_rgb_labels[ch_key] = vl

	# 7. Recent & Favorite color strips
	_recent_hdr = ThemeTokens.make_label(ThemeTokens.tx("ОСТАННІ КОЛЬОРИ", "RECENT COLORS"), ThemeTokens.fs(13), ThemeTokens.text_muted(), "mono")
	add_child(_recent_hdr)
	_recent_row = HFlowContainer.new()
	_recent_row.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_recent_row.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(_recent_row)

	_fav_hdr = ThemeTokens.make_label(ThemeTokens.tx("УЛЮБЛЕНІ КОЛЬОРИ", "FAVORITE COLORS"), ThemeTokens.fs(13), ThemeTokens.text_muted(), "mono")
	add_child(_fav_hdr)
	_fav_row = HFlowContainer.new()
	_fav_row.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_fav_row.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(_fav_row)

	_rebuild_palette_grid()
	_rebuild_recent_and_favorites()
	_sync_ui_from_color()


func _make_tool_btn(btn_name: String, icon_id: String, tip: String) -> Button:
	var b := Button.new()
	b.name = btn_name
	b.text = ""
	b.tooltip_text = tip
	var h := ThemeTokens.btn_h(42)
	b.custom_minimum_size = Vector2(h, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeTokens.apply_button(b, "default", 8, 6, 5)
	ThemeTokens.set_button_icon(b, icon_id, 20, true)
	return b


func _build_slider_row(label_text: String, min_v: float, max_v: float, step_v: float) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", ThemeTokens.gap(2))
	var hdr := HBoxContainer.new()
	wrap.add_child(hdr)
	var k := ThemeTokens.make_label(label_text, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(k)
	var v := ThemeTokens.make_label("0", ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	hdr.add_child(v)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.custom_minimum_size = Vector2(0, ThemeTokens.sz(30, 28))
	ThemeTokens.style_slider(sl)
	wrap.add_child(sl)
	return {"row": wrap, "slider": sl, "val_lbl": v}


func set_color(color: Color, silent: bool = true) -> void:
	_suppress_signals = silent
	_color = Color(color.r, color.g, color.b, 1.0)
	_hue = _color.h if _color.s > 0.005 else _hue
	_sat = _color.s
	_val = _color.v
	_sync_ui_from_color()
	_suppress_signals = false


func get_color() -> Color:
	return _color


func set_config_colors(hexes: Array[String]) -> void:
	if _config_colors == hexes:
		return
	_config_colors = hexes.duplicate()
	if _eyedropper_open:
		_rebuild_eyedropper_swatches()


func set_3d_eyedropper_active(active: bool) -> void:
	_eyedropper_3d_active = active
	if _eyedropper_3d_btn != null:
		ThemeTokens.apply_button(_eyedropper_3d_btn, "selected" if active else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
		ThemeTokens.set_button_icon(_eyedropper_3d_btn, "crosshair", 18, false)
		_eyedropper_3d_btn.text = ThemeTokens.tx("Клікніть по деталі дрона...", "Click a Drone Part to Pick...") if active \
				else ThemeTokens.tx("Взяти колір із 3D-дрона (клік)", "Pick Color From 3D Drone")


func _emit_color(commit_recent: bool) -> void:
	if _suppress_signals:
		return
	if commit_recent:
		PaletteScript.record_recent_color(_color)
		_rebuild_recent_and_favorites()
	color_changed.emit(_color, commit_recent)


func _sync_ui_from_color() -> void:
	var en := ThemeTokens.is_en()
	var hex_str := PaletteScript.to_hex(_color)
	if _preview_swatch != null:
		if _preview_swatch_sb == null:
			_preview_swatch_sb = ThemeTokens.style_panel(_color, ThemeTokens.BORDER_STRONG, 8, 0, 0, 2)
			_preview_swatch.add_theme_stylebox_override("panel", _preview_swatch_sb)
		else:
			_preview_swatch_sb.bg_color = _color
	if _color_name_lbl != null:
		_color_name_lbl.text = PaletteScript.find_name_for_hex(hex_str, en)
	if _hex_input != null and not _hex_input.has_focus():
		_hex_input.text = hex_str
	if _fav_btn != null:
		var is_fav := PaletteScript.is_favorite_color(_color)
		var state_i := 1 if is_fav else 0
		if state_i != _fav_btn_cached_state:
			_fav_btn_cached_state = state_i
			_fav_btn.text = ""
			ThemeTokens.apply_button(_fav_btn, "selected" if is_fav else "default", 8, 6, 5)
			ThemeTokens.set_button_icon(_fav_btn, "star_filled" if is_fav else "star_outline", 20, true)
	if _sv_pad != null:
		_sv_pad.set_hsv(_hue, _sat, _val)
	if _hue_bar != null:
		_hue_bar.set_hue(_hue)
	if _sat_slider != null:
		_sat_slider.set_value_no_signal(roundf(_sat * 100.0))
		_sat_val_lbl.text = "%d%%" % int(roundf(_sat * 100.0))
	if _val_slider != null:
		_val_slider.set_value_no_signal(roundf(_val * 100.0))
		_val_val_lbl.text = "%d%%" % int(roundf(_val * 100.0))
	var r255 := int(roundf(_color.r * 255.0))
	var g255 := int(roundf(_color.g * 255.0))
	var b255 := int(roundf(_color.b * 255.0))
	if _rgb_sliders.has("r"):
		(_rgb_sliders["r"] as HSlider).set_value_no_signal(r255)
		(_rgb_labels["r"] as Label).text = str(r255)
		(_rgb_sliders["g"] as HSlider).set_value_no_signal(g255)
		(_rgb_labels["g"] as Label).text = str(g255)
		(_rgb_sliders["b"] as HSlider).set_value_no_signal(b255)
		(_rgb_labels["b"] as Label).text = str(b255)
	if _palette_grid != null and _palette_grid.visible:
		_update_palette_selection_rings()


func _on_tab_selected(tab_id: String) -> void:
	_active_tab = tab_id
	for tid in _tab_buttons.keys():
		var tb := _tab_buttons[tid] as Button
		if tb != null:
			ThemeTokens.apply_button(tb, "selected" if str(tid) == _active_tab else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
	var is_custom := (_active_tab == "CUSTOM")
	_palette_grid.visible = not is_custom
	_custom_panel.visible = is_custom
	if not is_custom:
		_rebuild_palette_grid()


func _rebuild_palette_grid() -> void:
	if _palette_grid == null:
		return
	for ch in _palette_grid.get_children():
		ch.queue_free()
	var en := ThemeTokens.is_en()
	var items: Array = PaletteScript.get_category_swatches(_active_tab)
	var cur_hex := PaletteScript.to_hex(_color)
	var sw_h := ThemeTokens.sz(44, 38)
	for raw in items:
		var sw := raw as Dictionary
		var hex_str: String = str(sw["hex"])
		var col := PaletteScript.parse_hex(hex_str)
		var b := _create_swatch_button(col, "%s (%s)" % [PaletteScript.get_swatch_name(sw, en), hex_str],
				Vector2(sw_h, sw_h), PaletteScript.normalize_hex(hex_str) == cur_hex)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("swatch_hex", PaletteScript.normalize_hex(hex_str))
		b.set_meta("swatch_selected", PaletteScript.normalize_hex(hex_str) == cur_hex)
		b.pressed.connect(_on_swatch_clicked.bind(col))
		_palette_grid.add_child(b)
	_last_palette_ring_hex = cur_hex


func _update_palette_selection_rings() -> void:
	if _palette_grid == null:
		return
	var cur_hex := PaletteScript.to_hex(_color)
	if cur_hex == _last_palette_ring_hex:
		return
	_last_palette_ring_hex = cur_hex
	for ch in _palette_grid.get_children():
		var b := ch as Button
		if b == null or not b.has_meta("swatch_hex"):
			continue
		var h := str(b.get_meta("swatch_hex"))
		var is_sel := (h == cur_hex)
		var was_sel := bool(b.get_meta("swatch_selected", false))
		if is_sel != was_sel:
			b.set_meta("swatch_selected", is_sel)
			_style_swatch_button(b, PaletteScript.parse_hex(h), is_sel)


func _create_swatch_button(col: Color, tip: String, min_sz: Vector2, selected: bool) -> Button:
	var b := Button.new()
	b.text = ""
	b.tooltip_text = tip
	b.custom_minimum_size = min_sz
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_swatch_button(b, col, selected)
	return b


func _style_swatch_button(b: Button, col: Color, selected: bool) -> void:
	var border_col := ThemeTokens.accent() if selected else Color(1.0, 1.0, 1.0, 0.24)
	var bw := 2 if selected else 1
	var norm := ThemeTokens.style_panel(col, border_col, 7, 0, 0, bw)
	var hov := ThemeTokens.style_panel(col.lightened(0.06), Color.WHITE, 7, 0, 0, 2)
	b.add_theme_stylebox_override("normal", norm)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", hov)


func _on_swatch_clicked(col: Color) -> void:
	set_color(col, false)
	_emit_color(true)


func _on_sv_changed(s: float, v: float, released: bool) -> void:
	_sat = s
	_val = v
	_color = Color.from_hsv(_hue, _sat, _val, 1.0)
	_sync_ui_from_color()
	_emit_color(released)


func _on_hue_changed(h: float, released: bool) -> void:
	_hue = h
	_color = Color.from_hsv(_hue, _sat, _val, 1.0)
	_sync_ui_from_color()
	_emit_color(released)


func _on_sat_slider_changed(v_pct: float) -> void:
	_sat = clampf(v_pct / 100.0, 0.0, 1.0)
	_color = Color.from_hsv(_hue, _sat, _val, 1.0)
	_sync_ui_from_color()
	_emit_color(false)


func _on_val_slider_changed(v_pct: float) -> void:
	_val = clampf(v_pct / 100.0, 0.0, 1.0)
	_color = Color.from_hsv(_hue, _sat, _val, 1.0)
	_sync_ui_from_color()
	_emit_color(false)


func _on_rgb_slider_changed(v_255: float, ch_key: String) -> void:
	var c := _color
	var f := clampf(v_255 / 255.0, 0.0, 1.0)
	match ch_key:
		"r":
			c.r = f
		"g":
			c.g = f
		"b":
			c.b = f
	set_color(c, false)
	_emit_color(false)


func _on_hex_submitted(raw: String) -> void:
	var norm := PaletteScript.normalize_hex(raw)
	if norm.is_empty():
		_hex_input.text = PaletteScript.to_hex(_color)
		_show_inline_feedback(ThemeTokens.tx("Некоректний HEX (формат #RRGGBB)", "Invalid HEX (#RRGGBB)"), ThemeTokens.ERROR)
		return
	var parsed := PaletteScript.parse_hex(norm)
	set_color(parsed, false)
	_emit_color(true)


func _on_copy_pressed() -> void:
	var copied := PaletteScript.copy_color(_color)
	_show_inline_feedback(ThemeTokens.tx("Скопійовано: %s", "Copied: %s") % copied, ThemeTokens.accent())


func _on_paste_pressed() -> void:
	var pasted := PaletteScript.paste_color_hex()
	if pasted.is_empty():
		_show_inline_feedback(ThemeTokens.tx("Буфер не містить HEX-колір", "Clipboard has no valid HEX"), ThemeTokens.WARNING)
		return
	set_color(PaletteScript.parse_hex(pasted), false)
	_emit_color(true)
	_show_inline_feedback(ThemeTokens.tx("Вставлено: %s", "Pasted: %s") % pasted, ThemeTokens.SUCCESS)


func _on_toggle_favorite() -> void:
	var added := PaletteScript.toggle_favorite_color(_color)
	_sync_ui_from_color()
	_rebuild_recent_and_favorites()
	_show_inline_feedback(
		ThemeTokens.tx("Додано в улюблені", "Added to Favorites") if added
		else ThemeTokens.tx("Видалено з улюблених", "Removed from Favorites"),
		ThemeTokens.success() if added else ThemeTokens.text_secondary()
	)


func _on_toggle_eyedropper() -> void:
	_eyedropper_open = not _eyedropper_open
	_eyedropper_panel.visible = _eyedropper_open
	ThemeTokens.apply_button(_eyedropper_btn, "selected" if _eyedropper_open else "default", 8, 6, 5)
	ThemeTokens.set_button_icon(_eyedropper_btn, "eyedropper", 20, true)
	if not _eyedropper_open and _eyedropper_3d_active:
		set_3d_eyedropper_active(false)
		eyedropper_3d_toggled.emit(false)
	_rebuild_eyedropper_swatches()


func _on_toggle_3d_eyedropper() -> void:
	set_3d_eyedropper_active(not _eyedropper_3d_active)
	eyedropper_3d_toggled.emit(_eyedropper_3d_active)


func _rebuild_eyedropper_swatches() -> void:
	if _eyedropper_row == null:
		return
	for ch in _eyedropper_row.get_children():
		ch.queue_free()
	var en := ThemeTokens.is_en()
	var sz_sw := ThemeTokens.sz(36, 32)
	for h in _config_colors:
		var col := PaletteScript.parse_hex(h)
		var b := _create_swatch_button(col, "%s (%s)" % [PaletteScript.find_name_for_hex(h, en), h], Vector2(sz_sw, sz_sw), false)
		b.pressed.connect(_on_swatch_clicked.bind(col))
		_eyedropper_row.add_child(b)


func _rebuild_recent_and_favorites() -> void:
	var en := ThemeTokens.is_en()
	var sz_sw := ThemeTokens.sz(34, 30)
	var rec := PaletteScript.get_recent_colors()
	_recent_hdr.visible = not rec.is_empty()
	_recent_row.visible = not rec.is_empty()
	for ch in _recent_row.get_children():
		ch.queue_free()
	for h in rec:
		var col := PaletteScript.parse_hex(h)
		var b := _create_swatch_button(col, "%s (%s)" % [PaletteScript.find_name_for_hex(h, en), h], Vector2(sz_sw, sz_sw), false)
		b.pressed.connect(_on_swatch_clicked.bind(col))
		_recent_row.add_child(b)

	var fav := PaletteScript.get_favorite_colors()
	_fav_hdr.visible = not fav.is_empty()
	_fav_row.visible = not fav.is_empty()
	for ch in _fav_row.get_children():
		ch.queue_free()
	for h in fav:
		var col := PaletteScript.parse_hex(h)
		var b := _create_swatch_button(col, "%s (%s)" % [PaletteScript.find_name_for_hex(h, en), h], Vector2(sz_sw, sz_sw), false)
		b.pressed.connect(_on_swatch_clicked.bind(col))
		_fav_row.add_child(b)


func _show_inline_feedback(msg: String, col: Color) -> void:
	if _feedback_lbl == null:
		return
	_feedback_lbl.text = msg
	_feedback_lbl.add_theme_color_override("font_color", col)
	_feedback_lbl.visible = true
