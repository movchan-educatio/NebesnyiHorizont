class_name WorkshopLiveryEditor
extends VBoxContainer

## Interactive 18-Style Livery & Camouflage Inspector Widget for DRONE WORKSHOP (Section 10).
## Supports:
##   - Category filtering + live colored thumbnail grid for all 18 livery styles
##   - Target zone scope selection (Body & Frame / Body & Battery / All Paintable)
##   - Independent Primary, Secondary, and Accent colors with swatches & HEX input
##   - Real-time Scale, Rotation, Offset X/Y, Intensity sliders and Symmetry toggle

signal livery_changed(livery: Dictionary, commit_history: bool)
signal livery_reset_requested()

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const LiveryManager = preload("res://workshop/scripts/drone_livery_manager.gd")

const QUICK_LIVERY_COLORS: Array[String] = [
	"#16191D", "#25282D", "#626C76", "#B9C2CA", "#F5F7F8",
	"#D92332", "#FF671D", "#FFCA28", "#1556D8", "#00E5FF",
	"#08A66C", "#555D3D", "#454F3B", "#C2AB83", "#8C7353",
	"#B7FF21", "#983DFF", "#FF2E91", "#C7AA72", "#0057B7",
]

var _livery: Dictionary = {}
var _active_cat: String = "all"
var _active_color_slot: String = "primary_color"
var _suppress: bool = false

var _cat_flow: HFlowContainer = null
var _grid: GridContainer = null
var _scope_flow: HFlowContainer = null
var _slot_btns: Dictionary = {}
var _hex_edit: LineEdit = null
var _swatches_grid: GridContainer = null
var _scale_slider: HSlider = null
var _scale_val: Label = null
var _rot_slider: HSlider = null
var _rot_val: Label = null
var _offx_slider: HSlider = null
var _offx_val: Label = null
var _offy_slider: HSlider = null
var _offy_val: Label = null
var _int_slider: HSlider = null
var _int_val: Label = null
var _sym_btn: Button = null
var _params_box: VBoxContainer = null


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ThemeTokens.gap(9))


func set_state(livery_dict: Dictionary) -> void:
	_livery = livery_dict.duplicate(true)
	if is_node_ready():
		_rebuild_all()


func _ready() -> void:
	if _livery.is_empty():
		_livery = LiveryManager.make_default_params_for_style("solid")
	_rebuild_all()


func _rebuild_all() -> void:
	for ch in get_children():
		ch.queue_free()
	_slot_btns.clear()
	_build_ui()


func _build_ui() -> void:
	var en := ThemeTokens.is_en()
	var active_sid := LiveryManager.normalize_style_id(str(_livery.get("style_id", "solid")))

	# 1. Category filter strip
	_cat_flow = HFlowContainer.new()
	_cat_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	_cat_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(_cat_flow)

	for cid in LiveryManager.CATEGORY_ORDER:
		var cb := Button.new()
		cb.name = "LivCat_" + cid
		cb.text = LiveryManager.get_category_label(cid, en)
		cb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		cb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(cb, "selected" if cid == _active_cat else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		cb.pressed.connect(func():
			_active_cat = cid
			_rebuild_all()
		)
		_cat_flow.add_child(cb)

	# 2. Style Thumbnail Grid (18 styles total)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(_grid)

	var styles := LiveryManager.get_styles_by_category(_active_cat)
	var card_h := ThemeTokens.sz(88, 78)
	var thumb_h := ThemeTokens.sz(48, 42)
	for sid in styles:
		var meta := LiveryManager.get_style_meta(sid)
		var is_sel := (sid == active_sid)
		var p_c := PaletteScript.parse_hex(str(_livery["primary_color"] if is_sel else meta["primary"]))
		var s_c := PaletteScript.parse_hex(str(_livery["secondary_color"] if is_sel else meta["secondary"]))
		var a_c := PaletteScript.parse_hex(str(_livery["accent_color"] if is_sel else meta["accent"]))
		var icon := LiveryManager.get_livery_preview_icon(sid, p_c, s_c, a_c)

		var card := Button.new()
		card.name = "LiveryCard_" + sid
		card.custom_minimum_size = Vector2(0, card_h)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = LiveryManager.get_style_label(sid, en)
		ThemeTokens.apply_button(card, "selected" if is_sel else "default", 9, 5, 5)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 6
		vb.offset_right = -6
		vb.offset_top = 5
		vb.offset_bottom = -5
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", ThemeTokens.gap(4))
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(vb)

		var tr := TextureRect.new()
		tr.texture = icon
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(0, thumb_h)
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tr)

		var nm := ThemeTokens.make_label(LiveryManager.get_style_label(sid, en), ThemeTokens.fs(13),
				ThemeTokens.accent() if is_sel else ThemeTokens.text_primary(), "bold" if is_sel else "ui")
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nm)

		card.pressed.connect(_on_style_card_pressed.bind(sid))
		_grid.add_child(card)

	# 3. Parameter editor (shown for all active patterns except "solid")
	_params_box = VBoxContainer.new()
	_params_box.add_theme_constant_override("separation", ThemeTokens.gap(9))
	_params_box.visible = (active_sid != "solid")
	add_child(_params_box)

	if active_sid != "solid":
		_build_params_section(en, active_sid)


func _build_params_section(en: bool, active_sid: String) -> void:
	_params_box.add_child(_make_sep())

	# Target Scope
	_params_box.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ЗОНА ПОКРИТТЯ ЛІВРЕЇ", "LIVERY COVERAGE SCOPE")))

	_scope_flow = HFlowContainer.new()
	_scope_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	_scope_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	_params_box.add_child(_scope_flow)

	var cur_scope := str(_livery.get("scope", "body_frame"))
	for sc_id in LiveryManager.SCOPE_ORDER:
		var sb := Button.new()
		sb.name = "LivScope_" + sc_id
		sb.text = LiveryManager.get_scope_label(sc_id, en)
		sb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		sb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(sb, "selected" if sc_id == cur_scope else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		sb.pressed.connect(func():
			_livery["scope"] = sc_id
			_emit_change(true)
			_rebuild_all()
		)
		_scope_flow.add_child(sb)

	_params_box.add_child(_make_sep())

	# 3 Color Slots (Primary / Secondary / Accent)
	_params_box.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("КОЛЬОРИ ВІЗЕРУНКА (3 КАНАЛИ)", "PATTERN COLORS (3 CHANNELS)")))

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_params_box.add_child(slot_row)

	var slots := [
		{"key": "primary_color", "ua": "Основний", "en": "Primary"},
		{"key": "secondary_color", "ua": "Другий", "en": "Secondary"},
		{"key": "accent_color", "ua": "Акцент", "en": "Accent"},
	]
	for sl in slots:
		var skey: String = str(sl["key"])
		var cur_hex := str(_livery.get(skey, "#F5F7F8"))
		var b := Button.new()
		b.name = "LivColSlot_" + skey
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
		b.text = str(sl["en" if en else "ua"])
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(b, "selected" if skey == _active_color_slot else "default", 8, ThemeTokens.gap(8), ThemeTokens.gap(6))
		# Color preview bar at bottom of button
		var bar := ColorRect.new()
		bar.color = PaletteScript.parse_hex(cur_hex)
		bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = -ThemeTokens.sz(6, 5)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bar)
		b.pressed.connect(func():
			_active_color_slot = skey
			_rebuild_all()
		)
		slot_row.add_child(b)
		_slot_btns[skey] = b

	# HEX input + Style Default Palette button
	var hex_row := HBoxContainer.new()
	hex_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_params_box.add_child(hex_row)

	var hex_lbl := ThemeTokens.make_label("HEX", ThemeTokens.fs(13), ThemeTokens.text_muted(), "mono")
	hex_row.add_child(hex_lbl)

	var hex_h := ThemeTokens.btn_h(40)
	_hex_edit = LineEdit.new()
	_hex_edit.text = str(_livery.get(_active_color_slot, "#F5F7F8"))
	_hex_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hex_edit.custom_minimum_size = Vector2(0, hex_h)
	_hex_edit.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	_hex_edit.add_theme_font_override("font", ThemeTokens.font_mono())
	ThemeTokens.style_line_edit(_hex_edit)
	_hex_edit.text_submitted.connect(func(txt: String):
		var nh := PaletteScript.normalize_hex(txt)
		if not nh.is_empty():
			_livery[_active_color_slot] = nh
			_emit_change(true)
			_rebuild_all()
	)
	hex_row.add_child(_hex_edit)

	var def_pal_btn := Button.new()
	def_pal_btn.text = ThemeTokens.tx("Палітра стилю", "Style Palette")
	def_pal_btn.custom_minimum_size = Vector2(0, hex_h)
	def_pal_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(def_pal_btn, "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
	def_pal_btn.pressed.connect(func():
		var m := LiveryManager.get_style_meta(active_sid)
		_livery["primary_color"] = str(m["primary"])
		_livery["secondary_color"] = str(m["secondary"])
		_livery["accent_color"] = str(m["accent"])
		_emit_change(true)
		_rebuild_all()
	)
	hex_row.add_child(def_pal_btn)

	# Spacious 20-color quick swatch grid (5 cols on mobile for big thumb targets)
	_swatches_grid = GridContainer.new()
	_swatches_grid.columns = 5 if ThemeTokens.is_volt_style() else 10
	_swatches_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_swatches_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	_params_box.add_child(_swatches_grid)

	var cur_slot_hex := PaletteScript.normalize_hex(str(_livery.get(_active_color_slot, "")))
	var sw_h := ThemeTokens.sz(38, 34)
	for hx in QUICK_LIVERY_COLORS:
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(sw_h, sw_h)
		sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c := PaletteScript.parse_hex(hx)
		var is_cur := (hx == cur_slot_hex)
		var sb := ThemeTokens.style_panel(c, Color.WHITE if is_cur else ThemeTokens.border_strong(), 7, 0, 0, 3 if is_cur else 1)
		sw.add_theme_stylebox_override("normal", sb)
		sw.add_theme_stylebox_override("hover", ThemeTokens.style_panel(c, ThemeTokens.accent(), 7, 0, 0, 2))
		sw.add_theme_stylebox_override("pressed", sb)
		sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		sw.pressed.connect(func():
			_livery[_active_color_slot] = hx
			_emit_change(true)
			_rebuild_all()
		)
		_swatches_grid.add_child(sw)

	_params_box.add_child(_make_sep())

	# Transform & Intensity sliders
	_params_box.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ТРАНСФОРМАЦІЯ ТА ІНТЕНСИВНІСТЬ", "TRANSFORM & INTENSITY")))

	var sc_pair := _add_slider_row(ThemeTokens.tx("Масштаб", "Scale"), 0.35, 3.0, 0.05, float(_livery.get("scale", 1.0)), "%.2fx")
	_scale_slider = sc_pair[0]
	_scale_val = sc_pair[1]
	_scale_slider.value_changed.connect(func(v: float):
		if _suppress: return
		_livery["scale"] = v
		_scale_val.text = "%.2fx" % v
		_emit_change(false)
	)
	_scale_slider.drag_ended.connect(func(_ch: bool): _emit_change(true))

	var rot_pair := _add_slider_row(ThemeTokens.tx("Поворот", "Rotation"), -180.0, 180.0, 1.0, float(_livery.get("rotation_deg", 0.0)), "%d°")
	_rot_slider = rot_pair[0]
	_rot_val = rot_pair[1]
	_rot_slider.value_changed.connect(func(v: float):
		if _suppress: return
		_livery["rotation_deg"] = v
		_rot_val.text = "%d°" % int(roundf(v))
		_emit_change(false)
	)
	_rot_slider.drag_ended.connect(func(_ch: bool): _emit_change(true))

	var ox_pair := _add_slider_row(ThemeTokens.tx("Зміщення X", "Offset X"), -1.0, 1.0, 0.02, float(_livery.get("offset_x", 0.0)), "%.2f")
	_offx_slider = ox_pair[0]
	_offx_val = ox_pair[1]
	_offx_slider.value_changed.connect(func(v: float):
		if _suppress: return
		_livery["offset_x"] = v
		_offx_val.text = "%.2f" % v
		_emit_change(false)
	)
	_offx_slider.drag_ended.connect(func(_ch: bool): _emit_change(true))

	var oy_pair := _add_slider_row(ThemeTokens.tx("Зміщення Y", "Offset Y"), -1.0, 1.0, 0.02, float(_livery.get("offset_y", 0.0)), "%.2f")
	_offy_slider = oy_pair[0]
	_offy_val = oy_pair[1]
	_offy_slider.value_changed.connect(func(v: float):
		if _suppress: return
		_livery["offset_y"] = v
		_offy_val.text = "%.2f" % v
		_emit_change(false)
	)
	_offy_slider.drag_ended.connect(func(_ch: bool): _emit_change(true))

	var int_pair := _add_slider_row(ThemeTokens.tx("Інтенсивність", "Intensity"), 0.0, 1.0, 0.02, float(_livery.get("intensity", 0.92)), "%.0f%%", 100.0)
	_int_slider = int_pair[0]
	_int_val = int_pair[1]
	_int_slider.value_changed.connect(func(v: float):
		if _suppress: return
		_livery["intensity"] = v
		_int_val.text = "%.0f%%" % (v * 100.0)
		_emit_change(false)
	)
	_int_slider.drag_ended.connect(func(_ch: bool): _emit_change(true))

	# Symmetry + Clear Livery row
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_params_box.add_child(act_row)

	var sym_on := bool(_livery.get("symmetry", true))
	_sym_btn = Button.new()
	_sym_btn.name = "LiverySymmetryButton"
	_sym_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sym_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	_sym_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	_sym_btn.text = (ThemeTokens.tx("Симетрія: УВІМК", "Symmetry: ON") if sym_on
			else ThemeTokens.tx("Симетрія: ВИМК", "Symmetry: OFF"))
	ThemeTokens.apply_button(_sym_btn, "selected" if sym_on else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(_sym_btn, "symmetry", 18, false)
	_sym_btn.pressed.connect(func():
		_livery["symmetry"] = not bool(_livery.get("symmetry", true))
		_emit_change(true)
		_rebuild_all()
	)
	act_row.add_child(_sym_btn)

	var reset_btn := Button.new()
	reset_btn.name = "LiveryResetButton"
	reset_btn.text = ThemeTokens.tx("Прибрати", "Clear")
	reset_btn.custom_minimum_size = Vector2(ThemeTokens.sz(116, 100), ThemeTokens.btn_h(42))
	reset_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(reset_btn, "danger", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(reset_btn, "close", 17, false)
	reset_btn.pressed.connect(func():
		livery_reset_requested.emit()
	)
	act_row.add_child(reset_btn)


func _on_style_card_pressed(style_id: String) -> void:
	var cur_scope := str(_livery.get("scope", "body_frame"))
	_livery = LiveryManager.make_default_params_for_style(style_id, cur_scope)
	_emit_change(true)
	_rebuild_all()


func _emit_change(commit: bool) -> void:
	livery_changed.emit(_livery.duplicate(true), commit)


func _add_slider_row(title: String, min_v: float, max_v: float, step_v: float,
		cur_v: float, fmt: String, disp_mult: float = 1.0) -> Array:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", ThemeTokens.gap(2))
	_params_box.add_child(wrap)

	var hdr := HBoxContainer.new()
	wrap.add_child(hdr)
	var lbl := ThemeTokens.make_label(title, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)
	var v_lbl := ThemeTokens.make_label(fmt % (cur_v * disp_mult), ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	hdr.add_child(v_lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0, ThemeTokens.sz(30, 28))
	ThemeTokens.style_slider(sl)
	_suppress = true
	sl.set_value_no_signal(cur_v)
	_suppress = false
	wrap.add_child(sl)
	return [sl, v_lbl]


func _make_sep() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeTokens.border()
	sb.content_margin_top = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep
