class_name WorkshopMaterialSelector
extends VBoxContainer

## PBR Material & Coating Selector widget for DRONE WORKSHOP (Section 8).
## Independently configures the surface coating across all 15 PBR definitions:
## Matte/Satin/Gloss/Metallic/Pearlescent Paint, Matte/Gloss/Forged Carbon,
## Anodized Aluminum, Brushed Metal, Chrome, ABS Plastic, TPU Rubber,
## Translucent Plastic, and Fabric — plus fine surface sliders.

signal material_selected(material_id: String)
signal material_params_changed(params: Dictionary, commit_history: bool)
signal reset_material_requested()
signal material_favorite_toggled(material_id: String, is_favorite: bool)

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const TexLibScript = preload("res://workshop/scripts/workshop_texture_library.gd")
const FavoritesScript = preload("res://workshop/scripts/workshop_favorites.gd")

var _active_category: String = "all"
var _selected_mat_id: String = "satin_paint"
var _preview_color: Color = Color("F5F7F8")
var _params: Dictionary = {
	"roughness_offset": 0.0,
	"clearcoat_offset": 0.0,
	"scale": 1.0,
	"opacity": 0.54,
	"pearl_color": "#00E5FF",
	"preserve_detail": 0.26,
}

var _cat_buttons: Dictionary = {}
var _mat_grid: GridContainer = null
var _desc_lbl: Label = null

# Fine sliders
var _rough_slider: HSlider = null
var _rough_lbl: Label = null
var _coat_slider: HSlider = null
var _coat_lbl: Label = null
var _scale_row: VBoxContainer = null
var _scale_slider: HSlider = null
var _scale_lbl: Label = null
var _opacity_row: VBoxContainer = null
var _opacity_slider: HSlider = null
var _opacity_lbl: Label = null
var _pearl_row: VBoxContainer = null
var _detail_slider: HSlider = null
var _detail_lbl: Label = null


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ThemeTokens.gap(9))
	_build_ui()


func _build_ui() -> void:
	var en := ThemeTokens.is_en()

	# 1. Category filter chips
	var cat_flow := HFlowContainer.new()
	cat_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	cat_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(cat_flow)

	for cid in MaterialDefScript.CATEGORY_ORDER:
		var b := Button.new()
		b.name = "MatCat_" + cid
		b.text = MaterialDefScript.get_category_label(cid, en)
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(b, "selected" if cid == _active_category else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		b.pressed.connect(_on_category_pressed.bind(cid))
		cat_flow.add_child(b)
		_cat_buttons[cid] = b

	var fav_h := ThemeTokens.btn_h(40)
	var fav_tb := Button.new()
	fav_tb.name = "MatCat_favorites"
	fav_tb.text = ""
	fav_tb.tooltip_text = ThemeTokens.tx("Улюблені матеріали", "Favorite Materials")
	fav_tb.custom_minimum_size = Vector2(fav_h, fav_h)
	ThemeTokens.apply_button(fav_tb, "selected" if _active_category == "favorites" else "ghost", 8, 6, 4)
	ThemeTokens.set_button_icon(fav_tb, "star_filled" if _active_category == "favorites" else "star_outline", 19, true)
	fav_tb.pressed.connect(_on_category_pressed.bind("favorites"))
	cat_flow.add_child(fav_tb)
	_cat_buttons["favorites"] = fav_tb

	# 2. 2-column PBR material finish cards with live sphere swatch previews
	_mat_grid = GridContainer.new()
	_mat_grid.name = "MaterialCardsGrid"
	_mat_grid.columns = 2
	_mat_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_mat_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(_mat_grid)

	# 3. Active finish description
	_desc_lbl = ThemeTokens.make_label("", ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_desc_lbl)

	# 4. Fine PBR parameter sliders
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ТОНКІ НАЛАШТУВАННЯ ПОКРИТТЯ", "FINISH FINE-TUNING")))

	var r_pair := _make_slider_row(ThemeTokens.tx("Шорсткість (Roughness)", "Roughness"), -0.35, 0.35, 0.01)
	_rough_slider = r_pair["slider"] as HSlider
	_rough_lbl = r_pair["val_lbl"] as Label
	_rough_slider.value_changed.connect(func(v: float):
		_params["roughness_offset"] = v
		_sync_slider_labels()
		material_params_changed.emit(_params.duplicate(), false)
	)
	_rough_slider.drag_ended.connect(func(changed: bool):
		if changed:
			material_params_changed.emit(_params.duplicate(), true)
	)
	add_child(r_pair["row"] as Control)

	var c_pair := _make_slider_row(ThemeTokens.tx("Лак (Clearcoat)", "Clearcoat"), -0.50, 0.50, 0.02)
	_coat_slider = c_pair["slider"] as HSlider
	_coat_lbl = c_pair["val_lbl"] as Label
	_coat_slider.value_changed.connect(func(v: float):
		_params["clearcoat_offset"] = v
		_sync_slider_labels()
		material_params_changed.emit(_params.duplicate(), false)
	)
	_coat_slider.drag_ended.connect(func(changed: bool):
		if changed:
			material_params_changed.emit(_params.duplicate(), true)
	)
	add_child(c_pair["row"] as Control)

	var s_pair := _make_slider_row(ThemeTokens.tx("Масштаб фактури", "Texture Scale"), 0.40, 2.40, 0.05)
	_scale_row = s_pair["row"] as VBoxContainer
	_scale_slider = s_pair["slider"] as HSlider
	_scale_lbl = s_pair["val_lbl"] as Label
	_scale_slider.value_changed.connect(func(v: float):
		_params["scale"] = v
		_sync_slider_labels()
		material_params_changed.emit(_params.duplicate(), false)
	)
	_scale_slider.drag_ended.connect(func(changed: bool):
		if changed:
			material_params_changed.emit(_params.duplicate(), true)
	)
	add_child(_scale_row)

	var o_pair := _make_slider_row(ThemeTokens.tx("Щільність / Прозорість", "Opacity"), 0.22, 0.92, 0.02)
	_opacity_row = o_pair["row"] as VBoxContainer
	_opacity_slider = o_pair["slider"] as HSlider
	_opacity_lbl = o_pair["val_lbl"] as Label
	_opacity_slider.value_changed.connect(func(v: float):
		_params["opacity"] = v
		_sync_slider_labels()
		material_params_changed.emit(_params.duplicate(), false)
	)
	_opacity_slider.drag_ended.connect(func(changed: bool):
		if changed:
			material_params_changed.emit(_params.duplicate(), true)
	)
	add_child(_opacity_row)

	# Pearlescent secondary shift selector (only visible when Pearlescent is selected)
	_pearl_row = VBoxContainer.new()
	_pearl_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	var pearl_hdr := ThemeTokens.make_label(
			ThemeTokens.tx("Відтінок переливу (Pearl Shift)", "Pearlescent Shift Tint"),
			ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	_pearl_row.add_child(pearl_hdr)
	var pearl_swatches := HBoxContainer.new()
	pearl_swatches.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_pearl_row.add_child(pearl_swatches)
	var psw_h := ThemeTokens.sz(38, 34)
	for ps in PaletteScript.PEARL_SHIFTS:
		var hex_str: String = str(ps["hex"])
		var col := PaletteScript.parse_hex(hex_str)
		var pb := Button.new()
		pb.text = ""
		pb.tooltip_text = str(ps["name_en" if en else "name_ua"]) + " (" + hex_str + ")"
		pb.custom_minimum_size = Vector2(psw_h, psw_h)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := ThemeTokens.style_panel(col, ThemeTokens.border_strong(), 7, 0, 0, 1)
		pb.add_theme_stylebox_override("normal", sb)
		pb.add_theme_stylebox_override("hover", ThemeTokens.style_panel(col.lightened(0.08), Color.WHITE, 7, 0, 0, 2))
		pb.add_theme_stylebox_override("pressed", sb)
		pb.pressed.connect(func():
			_params["pearl_color"] = hex_str
			_rebuild_material_grid()
			material_params_changed.emit(_params.duplicate(), true)
		)
		pearl_swatches.add_child(pb)
	add_child(_pearl_row)

	var d_pair := _make_slider_row(ThemeTokens.tx("Заводська фактура", "Factory Detail"), 0.0, 1.0, 0.05)
	_detail_slider = d_pair["slider"] as HSlider
	_detail_lbl = d_pair["val_lbl"] as Label
	_detail_slider.value_changed.connect(func(v: float):
		_params["preserve_detail"] = v
		_sync_slider_labels()
		material_params_changed.emit(_params.duplicate(), false)
	)
	_detail_slider.drag_ended.connect(func(changed: bool):
		if changed:
			material_params_changed.emit(_params.duplicate(), true)
	)
	add_child(d_pair["row"] as Control)

	var reset_btn := Button.new()
	reset_btn.name = "ResetMaterialParamsButton"
	reset_btn.text = ThemeTokens.tx("Скинути покриття до базового", "Reset Coating to Default")
	reset_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	reset_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(reset_btn, "ghost", 8, ThemeTokens.gap(12), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(reset_btn, "reset", 18, false)
	reset_btn.pressed.connect(func(): reset_material_requested.emit())
	add_child(reset_btn)

	_rebuild_material_grid()
	_sync_controls_from_state()


func _make_slider_row(label_text: String, min_v: float, max_v: float, step_v: float) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", ThemeTokens.gap(2))
	var hdr := HBoxContainer.new()
	wrap.add_child(hdr)
	var k := ThemeTokens.make_label(label_text, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(k)
	var v := ThemeTokens.make_label("", ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	hdr.add_child(v)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.custom_minimum_size = Vector2(0, ThemeTokens.sz(30, 28))
	ThemeTokens.style_slider(sl)
	wrap.add_child(sl)
	return {"row": wrap, "slider": sl, "val_lbl": v}


func set_state(material_id: String, preview_color: Color, style_dict: Dictionary) -> void:
	_selected_mat_id = MaterialDefScript.normalize_id(material_id)
	_preview_color = preview_color
	var def := MaterialDefScript.get_definition(_selected_mat_id) as MaterialDefScript
	_params["roughness_offset"] = clampf(float(style_dict.get("roughness_offset", 0.0)), -0.35, 0.35)
	_params["clearcoat_offset"] = clampf(float(style_dict.get("clearcoat_offset", 0.0)), -0.50, 0.50)
	_params["scale"] = clampf(float(style_dict.get("scale", 1.0)), 0.40, 2.40)
	_params["opacity"] = clampf(float(style_dict.get("opacity", def.default_opacity)), 0.22, 0.92)
	_params["pearl_color"] = str(style_dict.get("pearl_color", def.default_pearl_hex))
	_params["preserve_detail"] = clampf(float(style_dict.get("preserve_detail", def.preserve_source_detail_default)), 0.0, 1.0)
	_rebuild_material_grid()
	_sync_controls_from_state()


func _on_category_pressed(cat_id: String) -> void:
	_active_category = cat_id
	for cid in _cat_buttons.keys():
		var b := _cat_buttons[cid] as Button
		if b != null:
			var is_fav_tab := (str(cid) == "favorites")
			ThemeTokens.apply_button(b, "selected" if str(cid) == _active_category else "ghost", 8, 6 if is_fav_tab else ThemeTokens.gap(10), ThemeTokens.gap(4))
			if is_fav_tab:
				ThemeTokens.set_button_icon(b, "star_filled" if _active_category == "favorites" else "star_outline", 19, true)
	_rebuild_material_grid()


func _rebuild_material_grid() -> void:
	if _mat_grid == null:
		return
	for ch in _mat_grid.get_children():
		ch.queue_free()

	var en := ThemeTokens.is_en()
	var defs: Array = []
	if _active_category == "favorites":
		for mid in FavoritesScript.get_favorite_materials():
			defs.append(MaterialDefScript.get_definition(mid))
	else:
		defs = MaterialDefScript.get_definitions_by_category(_active_category)
	var pearl_col := PaletteScript.parse_hex(str(_params.get("pearl_color", "#00E5FF")), Color("00E5FF"))

	if defs.is_empty():
		var empty_lbl := ThemeTokens.make_label(
			ThemeTokens.tx("Натисніть зірочку біля матеріалу, щоб додати його в улюблені.", "Tap the star beside any material to bookmark it."),
			ThemeTokens.fs(14), ThemeTokens.text_muted(), "ui"
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mat_grid.add_child(empty_lbl)
		return

	var card_h := ThemeTokens.btn_h(46)
	var sw_px := ThemeTokens.icon_px(26)
	var fav_w := ThemeTokens.sz(38, 34)
	for raw_def in defs:
		var def := raw_def as MaterialDefScript
		var slot := HBoxContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_constant_override("separation", ThemeTokens.gap(4))

		var btn := Button.new()
		btn.name = "MatCard_" + def.id
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, card_h)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.text = def.get_short_label(en)
		btn.tooltip_text = "%s — %s" % [def.get_label(en), def.get_description(en)]
		btn.icon = TexLibScript.get_material_swatch_icon(def, _preview_color, pearl_col, sw_px)
		btn.expand_icon = false
		btn.add_theme_constant_override("h_separation", ThemeTokens.gap(7))
		btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(btn, "selected" if def.id == _selected_mat_id else "default", 8, ThemeTokens.gap(7), ThemeTokens.gap(5))
		# Material swatch icons carry full color and must NOT be re-tinted by button icon color overrides
		btn.remove_theme_color_override("icon_normal_color")
		btn.remove_theme_color_override("icon_hover_color")
		btn.remove_theme_color_override("icon_pressed_color")
		btn.remove_theme_color_override("icon_focus_color")
		btn.pressed.connect(_on_material_card_pressed.bind(def.id))
		slot.add_child(btn)

		var is_fav := FavoritesScript.is_material_favorite(def.id)
		var fb := Button.new()
		fb.name = "MatFav_" + def.id
		fb.text = ""
		fb.tooltip_text = ThemeTokens.tx("Улюблений матеріал", "Favorite material")
		fb.custom_minimum_size = Vector2(fav_w, card_h)
		ThemeTokens.apply_button(fb, "accent_orange" if is_fav else "ghost", 8, 4, 4)
		ThemeTokens.set_button_icon(fb, "star_filled" if is_fav else "star_outline", 18, true)
		fb.pressed.connect(func():
			var added := FavoritesScript.toggle_material(def.id)
			material_favorite_toggled.emit(def.id, added)
			_rebuild_material_grid()
		)
		slot.add_child(fb)
		_mat_grid.add_child(slot)


func _on_material_card_pressed(mat_id: String) -> void:
	_selected_mat_id = mat_id
	var def := MaterialDefScript.get_definition(mat_id) as MaterialDefScript
	_params["roughness_offset"] = 0.0
	_params["clearcoat_offset"] = 0.0
	_params["opacity"] = def.default_opacity
	_params["preserve_detail"] = def.preserve_source_detail_default
	_rebuild_material_grid()
	_sync_controls_from_state()
	material_selected.emit(mat_id)


func _sync_controls_from_state() -> void:
	var en := ThemeTokens.is_en()
	var def := MaterialDefScript.get_definition(_selected_mat_id) as MaterialDefScript
	if _desc_lbl != null:
		_desc_lbl.text = "%s — %s" % [def.get_label(en), def.get_description(en)]
	if _rough_slider != null:
		_rough_slider.set_value_no_signal(float(_params["roughness_offset"]))
	if _coat_slider != null:
		_coat_slider.set_value_no_signal(float(_params["clearcoat_offset"]))
	if _scale_slider != null:
		_scale_slider.set_value_no_signal(float(_params["scale"]))
		_scale_row.visible = (def.detail_kind != "micro_grain" and def.detail_kind != "none")
	if _opacity_slider != null:
		_opacity_slider.set_value_no_signal(float(_params["opacity"]))
		_opacity_row.visible = def.is_translucent
	if _pearl_row != null:
		_pearl_row.visible = (def.pearl_strength > 0.1)
	if _detail_slider != null:
		_detail_slider.set_value_no_signal(float(_params["preserve_detail"]))
	_sync_slider_labels()


func _sync_slider_labels() -> void:
	var def := MaterialDefScript.get_definition(_selected_mat_id) as MaterialDefScript
	if _rough_lbl != null:
		var eff_r := clampf(def.roughness + float(_params["roughness_offset"]), 0.04, 0.98)
		_rough_lbl.text = "%.2f" % eff_r
	if _coat_lbl != null:
		var eff_c := clampf(def.clearcoat + float(_params["clearcoat_offset"]), 0.0, 1.0)
		_coat_lbl.text = "%d%%" % int(roundf(eff_c * 100.0))
	if _scale_lbl != null:
		_scale_lbl.text = "%.2fx" % float(_params["scale"])
	if _opacity_lbl != null:
		_opacity_lbl.text = "%d%%" % int(roundf(float(_params["opacity"]) * 100.0))
	if _detail_lbl != null:
		_detail_lbl.text = "%d%%" % int(roundf(float(_params["preserve_detail"]) * 100.0))
