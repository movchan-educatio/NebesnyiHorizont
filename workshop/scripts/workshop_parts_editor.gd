class_name WorkshopPartsEditor
extends VBoxContainer

## Unified Modular Parts Inspector Widget for DRONE WORKSHOP (Stage 5, Sections 11-16).
## Handles: FRAME, PROPELLERS, MOTORS, BATTERY, CAMERA, ANTENNA, ACCESSORIES.
## Features:
##   - Cached vector SVG thumbnails (zero SubViewport overhead)
##   - Live compatibility validation + pre-apply cascade confirmation banner on frame changes
##   - Authentic per-category styling (7 prop materials, CW/CCW spin preview, motor bell/crown/nut/band
##     with copper protection, 5 battery SVG labels + strap text, camera tilt + protected lens,
##     8 toggleable freestyle accessories + pilot nameplate)

signal parts_changed(parts_dict: Dictionary, commit_history: bool)
signal spin_mode_requested(mode: int)
signal camera_tilt_changed(tilt_deg: float)
signal fpv_view_requested()
signal compatibility_message(msg: String, is_error: bool)
signal reset_category_requested(category_id: String)
signal part_favorite_toggled(part_id: String, is_favorite: bool)

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const FavoritesScript = preload("res://workshop/scripts/workshop_favorites.gd")

const QUICK_SWATCHES: Array[String] = [
	"#16191D", "#25282D", "#89939D", "#F5F7F8",
	"#FFE100", "#FF671D", "#D92332", "#00E5FF",
	"#168AFF", "#42F568", "#B7FF21", "#FF2E91",
	"#983DFF", "#C7AA72", "#B66B43", "#79A58A",
]

var _category: String = "frame"
var _preset_idx: int = 11
var _parts: Dictionary = {}
var _active_stickers_count: int = 0
var _spin_mode: int = PreviewScript.SpinMode.IDLE
var _active_prop_corner: String = "FL"
var _favorites_only: bool = false

# Pending frame change requiring player confirmation (auto-adjustments / sticker notice)
var _pending_part_id: String = ""
var _pending_compat: Dictionary = {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)


func set_state(category_id: String, preset_idx: int, parts_dict: Dictionary,
		active_stickers_count: int = 0, spin_mode: int = PreviewScript.SpinMode.IDLE) -> void:
	_category = category_id
	_preset_idx = preset_idx
	_parts = PartsManager.sanitize_parts_config(parts_dict)
	_active_stickers_count = active_stickers_count
	_spin_mode = spin_mode
	_pending_part_id = ""
	_pending_compat = {}
	_rebuild()


func _emit_parts(commit_hist: bool = true) -> void:
	parts_changed.emit(_parts.duplicate(true), commit_hist)


func _rebuild() -> void:
	for ch in get_children():
		ch.queue_free()

	var en := ThemeTokens.is_en()
	_build_parts_catalog_grid(en)

	if not _pending_part_id.is_empty():
		_build_pending_confirmation_banner(en)

	add_child(_make_sep())

	match _category:
		"frame":
			_build_frame_controls(en)
		"propellers":
			_build_propeller_controls(en)
		"motors":
			_build_motor_controls(en)
		"battery":
			_build_battery_controls(en)
		"camera":
			_build_camera_controls(en)
		"antenna":
			_build_antenna_controls(en)
		"accessories":
			_build_accessories_controls(en)

	add_child(_make_sep())

	var reset_btn := Button.new()
	reset_btn.name = "ResetCategoryPartsBtn"
	reset_btn.text = ThemeTokens.tx("↺  Заводська комплектація категорії", "↺  Reset Category to Factory")
	reset_btn.custom_minimum_size = Vector2(0, 32)
	reset_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(reset_btn, "ghost", 7, 10, 4)
	reset_btn.pressed.connect(func(): reset_category_requested.emit(_category))
	add_child(reset_btn)


# ==============================================================================
# PART CATALOG CARDS WITH CACHED VECTOR THUMBNAILS & COMPATIBILITY CHECKS
# ==============================================================================
func _build_parts_catalog_grid(en: bool) -> void:
	var list := PartDefScript.get_parts_for_category(_category)
	var hdr_txt := ThemeTokens.tx("ДОСТУПНІ ДЕТАЛІ (%d)", "AVAILABLE PARTS (%d)") % list.size()
	if _category == "accessories":
		var equipped_cnt := (_parts.get("accessories", []) as Array).size()
		hdr_txt = ThemeTokens.tx("МОДУЛЬНІ АКСЕСУАРИ (%d/%d)", "MODULAR ACCESSORIES (%d/%d)") % [equipped_cnt, list.size()]

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 6)
	add_child(hdr_row)

	var hdr_lbl := ThemeTokens.make_section_header(hdr_txt)
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(hdr_lbl)

	var fav_filter := Button.new()
	fav_filter.name = "PartsFavFilterBtn"
	var cat_fav_cnt := FavoritesScript.get_favorite_parts(_category).size()
	fav_filter.text = "★ (%d)" % cat_fav_cnt if cat_fav_cnt > 0 else "★"
	fav_filter.tooltip_text = ThemeTokens.tx("Показати лише улюблені деталі", "Filter favorite parts")
	fav_filter.custom_minimum_size = Vector2(44, 24)
	fav_filter.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(fav_filter, "selected" if _favorites_only else "ghost", 6, 6, 2)
	fav_filter.pressed.connect(func():
		_favorites_only = not _favorites_only
		_rebuild()
	)
	hdr_row.add_child(fav_filter)

	var is_multi := (_category == "accessories")
	var equipped_id := str(_parts.get(_category, PartDefScript.get_default_part_id(_category)))
	var equipped_accs: Array = _parts.get("accessories", [])
	var accent_c := ThemeTokens.accent()
	var shown := 0

	for raw_p in list:
		var part := raw_p as PartDefScript
		if part == null:
			continue
		var is_fav := FavoritesScript.is_part_favorite(part.id)
		if _favorites_only and not is_fav:
			continue
		shown += 1
		var is_equipped := equipped_accs.has(part.id) if is_multi else (part.id == equipped_id)
		var compat := StatsCalc.check_part_compatibility(_preset_idx, _parts, part.id, _active_stickers_count)
		var is_ok := bool(compat.get("compatible", true))

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		add_child(row)

		var card := Button.new()
		card.name = "PartCard_" + part.id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 56)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.clip_text = true
		card.disabled = not is_ok and not is_equipped
		card.tooltip_text = part.get_description(en)

		var status_prefix := ""
		if is_equipped:
			status_prefix = "✓ "
		elif not is_ok:
			status_prefix = "✕ "

		var sub_line := part.get_description(en)
		if not is_ok:
			var errs: Array = compat.get("errors", [])
			if not errs.is_empty():
				sub_line = str(errs[0])
		elif sub_line.length() > 50:
			sub_line = sub_line.substr(0, 48) + "…"

		card.text = "%s%s\n%s" % [status_prefix, part.get_label(en), sub_line]
		card.icon = PartDefScript.get_part_thumbnail(part.id, accent_c if is_equipped else ThemeTokens.text_secondary())
		card.expand_icon = true
		card.add_theme_constant_override("icon_max_width", 36)
		card.add_theme_constant_override("h_separation", 10)
		card.add_theme_font_size_override("font_size", 11)
		ThemeTokens.apply_button(card, "selected" if is_equipped else ("ghost" if not is_ok else "default"), 8, 8, 5)
		card.pressed.connect(_on_part_card_pressed.bind(part.id, is_multi))
		row.add_child(card)

		var fb := Button.new()
		fb.name = "PartFav_" + part.id
		fb.text = "★" if is_fav else "☆"
		fb.tooltip_text = ThemeTokens.tx("Додати деталь в улюблені", "Bookmark favorite part")
		fb.custom_minimum_size = Vector2(32, 56)
		fb.add_theme_font_size_override("font_size", 14)
		ThemeTokens.apply_button(fb, "accent_orange" if is_fav else "ghost", 8, 4, 4)
		fb.pressed.connect(func():
			var added := FavoritesScript.toggle_part(part.id)
			part_favorite_toggled.emit(part.id, added)
			_rebuild()
		)
		row.add_child(fb)

	if shown == 0 and _favorites_only:
		var empty_lbl := ThemeTokens.make_label(
			ThemeTokens.tx("У цій категорії ще немає улюблених деталей. Натисніть ☆ на будь-якій картці.", "No favorite parts in this category yet. Tap ☆ on any part card."),
			11, ThemeTokens.text_muted(), "ui"
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(empty_lbl)


func _on_part_card_pressed(part_id: String, is_multi: bool) -> void:
	if is_multi:
		var accs: Array = (_parts.get("accessories", []) as Array).duplicate()
		if accs.has(part_id):
			accs.erase(part_id)
			_parts["accessories"] = accs
			_emit_parts(true)
			_rebuild()
			return
		var compat := StatsCalc.check_part_compatibility(_preset_idx, _parts, part_id, _active_stickers_count)
		if not bool(compat.get("compatible", true)):
			var errs: Array = compat.get("errors", [])
			compatibility_message.emit(str(errs[0]) if not errs.is_empty() else "Incompatible", true)
			return
		accs.append(part_id)
		_parts["accessories"] = accs
		var warns: Array = compat.get("warnings", [])
		if not warns.is_empty():
			compatibility_message.emit(str(warns[0]), false)
		_emit_parts(true)
		_rebuild()
		return

	# Single-slot replacement
	if str(_parts.get(_category, "")) == part_id:
		return
	var compat := StatsCalc.check_part_compatibility(_preset_idx, _parts, part_id, _active_stickers_count)
	if not bool(compat.get("compatible", true)):
		var errs: Array = compat.get("errors", [])
		compatibility_message.emit(str(errs[0]) if not errs.is_empty() else "Incompatible", true)
		return

	var auto_adj: Array = compat.get("auto_adjustments", [])
	var stk_warn := bool(compat.get("sticker_warning", false))
	if not auto_adj.is_empty() or stk_warn:
		# Show pre-apply confirmation listing required adjustments (Section 11)
		_pending_part_id = part_id
		_pending_compat = compat
		_rebuild()
		return

	_apply_part_selection(part_id, [])


func _build_pending_confirmation_banner(en: bool) -> void:
	var pdef := PartDefScript.get_part(_pending_part_id) as PartDefScript
	if pdef == null:
		return
	var panel := PanelContainer.new()
	panel.name = "CompatibilityConfirmBanner"
	panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
		ThemeTokens.bg_secondary(), ThemeTokens.warning(), 8, 10, 8, 1
	))
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	panel.add_child(vb)

	var hdr := ThemeTokens.make_label(
		ThemeTokens.tx("▲ ПІДТВЕРДЖЕННЯ ЗАМІНИ РАМИ: %s", "▲ CONFIRM FRAME SWAP: %s") % pdef.get_label(en),
		10, ThemeTokens.warning(), "mono"
	)
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hdr)

	for w in _pending_compat.get("warnings", []):
		var wl := ThemeTokens.make_label("• " + str(w), 10, ThemeTokens.text_secondary(), "ui")
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(wl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vb.add_child(row)

	var ok_btn := Button.new()
	ok_btn.name = "ConfirmFrameSwapBtn"
	ok_btn.text = ThemeTokens.tx("✓ Застосувати зміни", "✓ Apply Changes")
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.custom_minimum_size = Vector2(0, 30)
	ok_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(ok_btn, "primary", 6, 8, 3)
	ok_btn.pressed.connect(func():
		var pid := _pending_part_id
		var adjs: Array = _pending_compat.get("auto_adjustments", [])
		_pending_part_id = ""
		_pending_compat = {}
		_apply_part_selection(pid, adjs)
	)
	row.add_child(ok_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = ThemeTokens.tx("Скасувати", "Cancel")
	cancel_btn.custom_minimum_size = Vector2(84, 30)
	cancel_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(cancel_btn, "ghost", 6, 8, 3)
	cancel_btn.pressed.connect(func():
		_pending_part_id = ""
		_pending_compat = {}
		_rebuild()
	)
	row.add_child(cancel_btn)


func _apply_part_selection(part_id: String, auto_adjustments: Array) -> void:
	_parts[_category] = part_id
	for raw_adj in auto_adjustments:
		var adj := raw_adj as Dictionary
		var cat := str(adj.get("category", ""))
		if cat == "accessory_remove":
			var accs: Array = (_parts.get("accessories", []) as Array).duplicate()
			accs.erase(str(adj.get("from_id", "")))
			_parts["accessories"] = accs
		elif not cat.is_empty():
			_parts[cat] = str(adj.get("to_id", ""))
	_emit_parts(true)
	_rebuild()


# ==============================================================================
# 1. FRAME CONTROLS (Section 12)
# ==============================================================================
func _build_frame_controls(en: bool) -> void:
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("НАЛАШТУВАННЯ РАМИ", "FRAME STYLING")))

	_add_chip_selector(
		ThemeTokens.tx("Тип карбону та покриття", "Carbon Weave & Finish"),
		[
			{"id": "carbon_matte", "ua": "Матовий карбон", "en": "Matte Carbon"},
			{"id": "carbon_gloss", "ua": "Глянцевий карбон", "en": "Gloss Carbon"},
			{"id": "forged_carbon", "ua": "Кований карбон", "en": "Forged Carbon"},
			{"id": "matte_paint", "ua": "Матова фарба", "en": "Matte Paint"},
		],
		str(_parts.get("frame_carbon_material", "carbon_matte")),
		en,
		func(val: String):
			_parts["frame_carbon_material"] = val
			_parts["frame_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір верхньої пластини", "Top Plate Color"),
		str(_parts.get("frame_top_color", "#16191D")),
		func(hx: String):
			_parts["frame_top_color"] = hx
			_parts["frame_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір нижньої пластини / променів", "Bottom Plate & Arms Color"),
		str(_parts.get("frame_bottom_color", "#16191D")),
		func(hx: String):
			_parts["frame_bottom_color"] = hx
			_parts["frame_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір алюмінієвих стійок", "Aluminum Standoffs Color"),
		str(_parts.get("frame_standoff_color", "#FFE100")),
		func(hx: String):
			_parts["frame_standoff_color"] = hx
			_parts["frame_customized"] = true
			_emit_parts(true)
			_rebuild()
	)


# ==============================================================================
# 2. PROPELLER CONTROLS (Section 13)
# ==============================================================================
func _build_propeller_controls(en: bool) -> void:
	# Spin Preview (Stopped / Slow / Idle / High Speed)
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ОБЕРТАННЯ (SPIN PREVIEW)", "SPIN PREVIEW")))
	var spin_grid := GridContainer.new()
	spin_grid.columns = 2
	spin_grid.add_theme_constant_override("h_separation", 5)
	spin_grid.add_theme_constant_override("v_separation", 5)
	add_child(spin_grid)
	for mode in [PreviewScript.SpinMode.STOPPED, PreviewScript.SpinMode.SLOW,
			PreviewScript.SpinMode.IDLE, PreviewScript.SpinMode.HIGH_SPEED]:
		var sb := Button.new()
		sb.name = "SpinMode_%d" % mode
		sb.text = PreviewScript.get_spin_mode_label(mode, en)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 30)
		sb.add_theme_font_size_override("font_size", 10)
		ThemeTokens.apply_button(sb, "selected" if mode == _spin_mode else "default", 6, 8, 3)
		sb.pressed.connect(func():
			_spin_mode = mode
			spin_mode_requested.emit(mode)
			_rebuild()
		)
		spin_grid.add_child(sb)

	add_child(_make_sep())
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("МАТЕРІАЛ І КОЛІР ЛОПАТЕЙ", "BLADE MATERIAL & COLOR")))

	# 7 propeller material presets
	var pmat_items: Array = []
	for pmk in PartDefScript.PROP_MATERIAL_ORDER:
		pmat_items.append({
			"id": pmk,
			"ua": PartDefScript.get_prop_material_label(pmk, false),
			"en": PartDefScript.get_prop_material_label(pmk, true),
		})
	var cur_pmat := str(_parts.get("prop_material", "solid_plastic"))
	_add_chip_selector(
		ThemeTokens.tx("Тип пластику / прозорість", "Propeller Material"),
		pmat_items, cur_pmat, en,
		func(val: String):
			_parts["prop_material"] = val
			var meta := PartDefScript.get_prop_material_meta(val)
			if float(meta.get("opacity", 1.0)) < 0.99:
				_parts["prop_opacity"] = float(meta["opacity"])
			_parts["prop_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	# Opacity slider when transparent/smoked/frosted is active
	var pm_meta := PartDefScript.get_prop_material_meta(cur_pmat)
	if float(pm_meta.get("opacity", 1.0)) < 0.99:
		_add_slider_row(
			ThemeTokens.tx("Прозорість лопатей", "Blade Opacity"),
			0.22, 0.92, 0.02, float(_parts.get("prop_opacity", 0.50)),
			func(v: float) -> String: return "%d%%" % int(roundf(v * 100.0)),
			func(v: float, commit: bool):
				_parts["prop_opacity"] = v
				_parts["prop_customized"] = true
				_emit_parts(commit)
		)

	# Color mode: All / Front-Rear / Individual FL-FR-BL-BR
	var cur_cm := str(_parts.get("prop_color_mode", "all"))
	_add_chip_selector(
		ThemeTokens.tx("Режим фарбування пропелерів", "Prop Color Layout"),
		[
			{"id": "all", "ua": "Усі разом", "en": "All Props"},
			{"id": "front_rear", "ua": "Перед / Зад", "en": "Front / Rear"},
			{"id": "individual", "ua": "Кожен окремо", "en": "Per Propeller"},
		],
		cur_cm, en,
		func(val: String):
			_parts["prop_color_mode"] = val
			_parts["prop_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	if cur_cm == "all":
		_add_swatch_row(ThemeTokens.tx("Колір лопатей", "Blade Color"),
			str(_parts.get("prop_all_color", "#FFE100")),
			func(hx: String):
				_parts["prop_all_color"] = hx
				_parts["prop_customized"] = true
				_emit_parts(true)
				_rebuild()
		)
	elif cur_cm == "front_rear":
		_add_swatch_row(ThemeTokens.tx("Передні пропелери (FL / FR)", "Front Props (FL / FR)"),
			str(_parts.get("prop_front_color", "#FFE100")),
			func(hx: String):
				_parts["prop_front_color"] = hx
				_parts["prop_customized"] = true
				_emit_parts(true)
				_rebuild()
		)
		_add_swatch_row(ThemeTokens.tx("Задні пропелери (BL / BR)", "Rear Props (BL / BR)"),
			str(_parts.get("prop_rear_color", "#25282D")),
			func(hx: String):
				_parts["prop_rear_color"] = hx
				_parts["prop_customized"] = true
				_emit_parts(true)
				_rebuild()
		)
	else:
		# Corner selector FL / FR / BL / BR
		_add_chip_selector(
			ThemeTokens.tx("Вибір ротора (CW / CCW)", "Select Rotor (CW / CCW)"),
			[
				{"id": "FL", "ua": "FL (CW)", "en": "FL (CW)"},
				{"id": "FR", "ua": "FR (CCW)", "en": "FR (CCW)"},
				{"id": "BL", "ua": "BL (CCW)", "en": "BL (CCW)"},
				{"id": "BR", "ua": "BR (CW)", "en": "BR (CW)"},
			],
			_active_prop_corner, en,
			func(val: String):
				_active_prop_corner = val
				_rebuild()
		)
		var cc: Dictionary = _parts.get("prop_corner_colors", {})
		_add_swatch_row(
			ThemeTokens.tx("Колір ротора %s", "Rotor %s Color") % _active_prop_corner,
			str(cc.get(_active_prop_corner, "#FFE100")),
			func(hx: String):
				var nd: Dictionary = (_parts.get("prop_corner_colors", {}) as Dictionary).duplicate()
				nd[_active_prop_corner] = hx
				_parts["prop_corner_colors"] = nd
				_parts["prop_customized"] = true
				_emit_parts(true)
				_rebuild()
		)

	_add_swatch_row(ThemeTokens.tx("Кінчики лопатей (двоколірний)", "Blade Tips / Gradient Tip"),
		str(_parts.get("prop_tip_color", "#F5F7F8")),
		func(hx: String):
			_parts["prop_tip_color"] = hx
			_parts["prop_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Центральна втулка (Hub)", "Center Hub Color"),
		str(_parts.get("prop_hub_color", "#16191D")),
		func(hx: String):
			_parts["prop_hub_color"] = hx
			_parts["prop_customized"] = true
			_emit_parts(true)
			_rebuild()
	)


# ==============================================================================
# 3. MOTOR CONTROLS (Section 14 — Copper Windings ALWAYS Protected!)
# ==============================================================================
func _build_motor_controls(en: bool) -> void:
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ОЗДОБЛЕННЯ МОТОРІВ", "MOTOR FINISH & TRIM")))

	var prot_lbl := ThemeTokens.make_label(
		ThemeTokens.tx("🔒 Мідні обмотки статора та сталевий вал збережені у природному металі.", "🔒 Internal copper stator windings & steel shaft remain natural metal."),
		10, ThemeTokens.warning(), "ui"
	)
	prot_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(prot_lbl)

	_add_chip_selector(
		ThemeTokens.tx("Покриття корпусу (дзвону)", "Bell Metal Finish"),
		[
			{"id": "anodized_aluminum", "ua": "Анодований алюміній", "en": "Anodized Alloy"},
			{"id": "brushed_metal", "ua": "Шліфований метал", "en": "Brushed Metal"},
			{"id": "chrome", "ua": "Хром", "en": "Chrome"},
			{"id": "matte_paint", "ua": "Матове покриття", "en": "Matte Blackout"},
		],
		str(_parts.get("motor_bell_material", "anodized_aluminum")), en,
		func(val: String):
			_parts["motor_bell_material"] = val
			_parts["motor_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір дзвону мотора", "Motor Bell Color"),
		str(_parts.get("motor_bell_color", "#C7AA72")),
		func(hx: String):
			_parts["motor_bell_color"] = hx
			_parts["motor_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Верхня корона ротора", "Top Crown Color"),
		str(_parts.get("motor_crown_color", "#16191D")),
		func(hx: String):
			_parts["motor_crown_color"] = hx
			_parts["motor_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Центральна гайка пропелера", "Center Prop Locknut"),
		str(_parts.get("motor_nut_color", "#B9C2CA")),
		func(hx: String):
			_parts["motor_nut_color"] = hx
			_parts["motor_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	var band_on := bool(_parts.get("motor_band_enabled", true))
	var band_btn := Button.new()
	band_btn.text = ThemeTokens.tx("✦ Декоративна смуга: УВІМК", "✦ Accent Trim Band: ON") if band_on \
			else ThemeTokens.tx("✦ Декоративна смуга: ВИМК", "✦ Accent Trim Band: OFF")
	band_btn.custom_minimum_size = Vector2(0, 30)
	band_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(band_btn, "selected" if band_on else "ghost", 7, 10, 4)
	band_btn.pressed.connect(func():
		_parts["motor_band_enabled"] = not band_on
		_parts["motor_customized"] = true
		_emit_parts(true)
		_rebuild()
	)
	add_child(band_btn)

	if band_on:
		_add_swatch_row(ThemeTokens.tx("Колір декоративної смуги", "Trim Band Color"),
			str(_parts.get("motor_band_color", "#FFE100")),
			func(hx: String):
				_parts["motor_band_color"] = hx
				_parts["motor_customized"] = true
				_emit_parts(true)
				_rebuild()
		)


# ==============================================================================
# 4. BATTERY CONTROLS (Section 15)
# ==============================================================================
func _build_battery_controls(en: bool) -> void:
	var m := StatsCalc.compute_metrics(_preset_idx, _parts)
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ПАРАМЕТРИ БАТАРЕЇ", "PACK SPECIFICATIONS")))
	_add_kv(ThemeTokens.tx("Ємність / Схема", "Capacity / Cells"), "%d mAh · %dS (%.1fV)" % [
		int(roundf(float(m["capacity_mah"]))), int(m["cells"]), float(m["voltage_v"])
	])
	_add_kv(ThemeTokens.tx("Вага батареї", "Pack Weight"), "%.0f %s" % [float(m["battery_g"]), "g" if en else "г"])
	_add_kv(ThemeTokens.tx("Орієнтовний час польоту", "Est. Flight Time"), "%.1f %s" % [float(m["flight_time_min"]), "min" if en else "хв"])

	add_child(_make_sep())
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ОБОЛОНКА, ЕТИКЕТКА ТА РЕМІНЕЦЬ", "WRAP, LABEL & STRAP")))

	var is_gloss := bool(_parts.get("batt_wrap_gloss", false))
	_add_chip_selector(
		ThemeTokens.tx("Покриття термоусадки", "Heat-Shrink Finish"),
		[
			{"id": "matte", "ua": "Матова оболонка", "en": "Matte Shrink"},
			{"id": "gloss", "ua": "Глянцева оболонка", "en": "Gloss Shrink"},
		],
		"gloss" if is_gloss else "matte", en,
		func(val: String):
			_parts["batt_wrap_gloss"] = (val == "gloss")
			_parts["batt_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір термоусадки", "Heat-Shrink Color"),
		str(_parts.get("batt_wrap_color", "#16191D")),
		func(hx: String):
			_parts["batt_wrap_color"] = hx
			_parts["batt_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	# 5 SVG factory label designs
	var lbl_items: Array = []
	for lid in PartDefScript.BATTERY_LABEL_ORDER:
		lbl_items.append({
			"id": lid,
			"ua": PartDefScript.get_battery_label_name(lid, false),
			"en": PartDefScript.get_battery_label_name(lid, true),
		})
	_add_chip_selector(
		ThemeTokens.tx("Дизайн заводської етикетки", "Factory Label Design"),
		lbl_items, str(_parts.get("batt_label_style", "volt_pro")), en,
		func(val: String):
			_parts["batt_label_style"] = val
			_parts["batt_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір смуг / акценту етикетки", "Label Accent & Stripe"),
		str(_parts.get("batt_stripe_color", "#FFE100")),
		func(hx: String):
			_parts["batt_stripe_color"] = hx
			_parts["batt_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_text_input_row(
		ThemeTokens.tx("Серійний номер батареї", "Battery Serial ID"),
		str(_parts.get("batt_serial", "FS-6S-01")),
		"FS-6S-01",
		func(txt: String):
			_parts["batt_serial"] = txt.strip_edges().substr(0, 16)
			_parts["batt_customized"] = true
			_emit_parts(true)
	)

	_add_swatch_row(ThemeTokens.tx("Колір тканинного ремінця", "Fabric Strap Color"),
		str(_parts.get("batt_strap_color", "#16191D")),
		func(hx: String):
			_parts["batt_strap_color"] = hx
			_parts["batt_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_text_input_row(
		ThemeTokens.tx("Напис на ремінці", "Custom Strap Lettering"),
		str(_parts.get("batt_strap_text", "FREESTYLE")),
		"FREESTYLE",
		func(txt: String):
			_parts["batt_strap_text"] = txt.strip_edges().substr(0, 16)
			_parts["batt_customized"] = true
			_emit_parts(true)
	)

	_add_swatch_row(ThemeTokens.tx("Захисні TPU-торці батареї", "Protective TPU End Caps"),
		str(_parts.get("batt_cap_color", "#25282D")),
		func(hx: String):
			_parts["batt_cap_color"] = hx
			_parts["batt_customized"] = true
			_emit_parts(true)
			_rebuild()
	)


# ==============================================================================
# 5. CAMERA CONTROLS (Section 16 — Optical Lens STRICTLY Protected!)
# ==============================================================================
func _build_camera_controls(en: bool) -> void:
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ОПТИКА ТА КУТ НАХИЛУ FPV", "FPV OPTICS & TILT")))

	var prot_lbl := ThemeTokens.make_label(
		ThemeTokens.tx("🔒 Скло лінзи має окремий оптичний шейдер із темним відблиском і не фарбується.", "🔒 Optical glass lens uses dedicated dark multi-coat optics and never takes paint."),
		10, ThemeTokens.warning(), "ui"
	)
	prot_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(prot_lbl)

	# Live FPV camera tilt slider
	var cur_tilt := float(GameSettings.get_camera_tilt(_preset_idx))
	_add_slider_row(
		ThemeTokens.tx("Кут нахилу камери (Tilt)", "Camera Tilt Angle"),
		GameSettings.MIN_CAMERA_TILT, GameSettings.MAX_CAMERA_TILT, 1.0, cur_tilt,
		func(v: float) -> String: return "%d°" % int(roundf(v)),
		func(v: float, _commit: bool):
			GameSettings.set_camera_tilt(_preset_idx, v, true)
			camera_tilt_changed.emit(v)
	)

	var fpv_btn := Button.new()
	fpv_btn.name = "CameraFpvPreviewBtn"
	fpv_btn.text = ThemeTokens.tx("◎  Попередній перегляд з FPV-камери", "◎  Preview Through FPV Camera")
	fpv_btn.custom_minimum_size = Vector2(0, 34)
	fpv_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(fpv_btn, "selected", 7, 10, 5)
	fpv_btn.pressed.connect(func(): fpv_view_requested.emit())
	add_child(fpv_btn)

	add_child(_make_sep())
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("КОРПУС І ЗАХИСТ КАМЕРИ", "HOUSING & GUARD")))

	_add_swatch_row(ThemeTokens.tx("Колір корпусу камери", "Camera Housing Color"),
		str(_parts.get("cam_housing_color", "#25282D")),
		func(hx: String):
			_parts["cam_housing_color"] = hx
			_parts["cam_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір алюмінієвої рамки (Bezel)", "Lens Bezel Ring Color"),
		str(_parts.get("cam_bezel_color", "#FFE100")),
		func(hx: String):
			_parts["cam_bezel_color"] = hx
			_parts["cam_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	var guard_on := bool(_parts.get("cam_guard_enabled", true))
	var g_btn := Button.new()
	g_btn.text = ThemeTokens.tx("🛡 TPU-захист / бленда: УВІМК", "🛡 TPU Hood / Guard: ON") if guard_on \
			else ThemeTokens.tx("🛡 TPU-захист / бленда: ВИМК", "🛡 TPU Hood / Guard: OFF")
	g_btn.custom_minimum_size = Vector2(0, 30)
	g_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(g_btn, "selected" if guard_on else "ghost", 7, 10, 4)
	g_btn.pressed.connect(func():
		_parts["cam_guard_enabled"] = not guard_on
		_parts["cam_customized"] = true
		_emit_parts(true)
		_rebuild()
	)
	add_child(g_btn)

	if guard_on:
		_add_swatch_row(ThemeTokens.tx("Колір захисту камери", "Camera Guard Color"),
			str(_parts.get("cam_guard_color", "#16191D")),
			func(hx: String):
				_parts["cam_guard_color"] = hx
				_parts["cam_customized"] = true
				_emit_parts(true)
				_rebuild()
		)


# ==============================================================================
# 6. ANTENNA CONTROLS (Section 16)
# ==============================================================================
func _build_antenna_controls(en: bool) -> void:
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ОЗДОБЛЕННЯ АНТЕНИ", "ANTENNA STYLING")))

	_add_chip_selector(
		ThemeTokens.tx("Матеріал кріплення", "Mount Material"),
		[
			{"id": "tpu_rubber", "ua": "Гума TPU", "en": "TPU Rubber"},
			{"id": "abs_plastic", "ua": "ABS пластик", "en": "ABS Plastic"},
			{"id": "anodized_aluminum", "ua": "Анодований метал", "en": "Anodized Alloy"},
		],
		str(_parts.get("ant_mount_material", "tpu_rubber")), en,
		func(val: String):
			_parts["ant_mount_material"] = val
			_parts["ant_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір основи та щогли", "Base & Mast Color"),
		str(_parts.get("ant_color", "#16191D")),
		func(hx: String):
			_parts["ant_color"] = hx
			_parts["ant_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Колір захисного ковпачка", "Protective Cap Color"),
		str(_parts.get("ant_cap_color", "#FFE100")),
		func(hx: String):
			_parts["ant_cap_color"] = hx
			_parts["ant_customized"] = true
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Декоративне кільце маркування", "Decorative Trim Band"),
		str(_parts.get("ant_band_color", "#F5F7F8")),
		func(hx: String):
			_parts["ant_band_color"] = hx
			_parts["ant_customized"] = true
			_emit_parts(true)
			_rebuild()
	)


# ==============================================================================
# 7. ACCESSORIES CONTROLS (Section 16)
# ==============================================================================
func _build_accessories_controls(en: bool) -> void:
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("СТИЛЬ АКСЕСУАРІВ", "ACCESSORY FINISH")))

	_add_chip_selector(
		ThemeTokens.tx("Матеріал TPU / накладок", "Accessory Material"),
		[
			{"id": "tpu_rubber", "ua": "Гума TPU", "en": "TPU Rubber"},
			{"id": "abs_plastic", "ua": "ABS пластик", "en": "ABS Plastic"},
			{"id": "carbon_matte", "ua": "Карбон", "en": "Carbon Fiber"},
			{"id": "anodized_aluminum", "ua": "Анодований", "en": "Anodized"},
		],
		str(_parts.get("acc_material", "tpu_rubber")), en,
		func(val: String):
			_parts["acc_material"] = val
			_emit_parts(true)
			_rebuild()
	)

	_add_swatch_row(ThemeTokens.tx("Акцентний колір аксесуарів", "Accessory Accent Color"),
		str(_parts.get("acc_color", "#FFE100")),
		func(hx: String):
			_parts["acc_color"] = hx
			_emit_parts(true)
			_rebuild()
	)

	_add_text_input_row(
		ThemeTokens.tx("Текст персональної таблички", "Pilot Nameplate Callsign"),
		str(_parts.get("nameplate_text", "ACRO-01")),
		"ACRO-01",
		func(txt: String):
			_parts["nameplate_text"] = txt.strip_edges().substr(0, 16)
			_emit_parts(true)
	)


# ==============================================================================
# REUSABLE UI HELPERS (100% Main Menu ThemeTokens)
# ==============================================================================
func _add_chip_selector(title: String, items: Array, active_id: String,
		en: bool, on_pick: Callable) -> void:
	var lbl := ThemeTokens.make_label(title, 10, ThemeTokens.text_secondary(), "ui")
	add_child(lbl)

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	add_child(flow)

	for item in items:
		var iid := str(item["id"])
		var btn := Button.new()
		btn.text = str(item["en" if en else "ua"])
		btn.custom_minimum_size = Vector2(0, 26)
		btn.add_theme_font_size_override("font_size", 10)
		ThemeTokens.apply_button(btn, "selected" if iid == active_id else "ghost", 6, 8, 2)
		btn.pressed.connect(func(): on_pick.call(iid))
		flow.add_child(btn)


func _add_swatch_row(title: String, active_hex: String, on_pick: Callable) -> void:
	var norm_active := PaletteScript.normalize_hex(active_hex)
	var hdr := HBoxContainer.new()
	add_child(hdr)
	var lbl := ThemeTokens.make_label(title, 10, ThemeTokens.text_secondary(), "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)
	var h_lbl := ThemeTokens.make_label(norm_active, 10, ThemeTokens.accent(), "mono")
	hdr.add_child(h_lbl)

	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)

	for hx in QUICK_SWATCHES:
		var c := PaletteScript.parse_hex(hx)
		var is_cur := (hx == norm_active)
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(24, 22)
		sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sb := ThemeTokens.style_panel(c, ThemeTokens.accent() if is_cur else ThemeTokens.border(), 5, 0, 0, 2 if is_cur else 1)
		sw.add_theme_stylebox_override("normal", sb)
		sw.add_theme_stylebox_override("hover", ThemeTokens.style_panel(c.lightened(0.08), Color.WHITE, 5, 0, 0, 2))
		sw.add_theme_stylebox_override("pressed", sb)
		sw.pressed.connect(func(): on_pick.call(hx))
		grid.add_child(sw)


func _add_slider_row(title: String, min_v: float, max_v: float, step_v: float,
		cur_v: float, formatter: Callable, on_change: Callable) -> void:
	var hdr := HBoxContainer.new()
	add_child(hdr)
	var lbl := ThemeTokens.make_label(title, 10, ThemeTokens.text_secondary(), "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)
	var v_lbl := ThemeTokens.make_label(str(formatter.call(cur_v)), 10, ThemeTokens.accent(), "mono")
	hdr.add_child(v_lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0, 22)
	ThemeTokens.style_slider(sl)
	sl.set_value_no_signal(cur_v)
	sl.value_changed.connect(func(v: float):
		v_lbl.text = str(formatter.call(v))
		on_change.call(v, false)
	)
	sl.drag_ended.connect(func(changed: bool):
		if changed:
			on_change.call(sl.value, true)
	)
	add_child(sl)


func _add_text_input_row(title: String, cur_val: String, placeholder: String, on_commit: Callable) -> void:
	var lbl := ThemeTokens.make_label(title, 10, ThemeTokens.text_secondary(), "ui")
	add_child(lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	add_child(row)

	var le := LineEdit.new()
	le.text = cur_val
	le.placeholder_text = placeholder
	le.max_length = 16
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size = Vector2(0, 30)
	le.add_theme_font_override("font", ThemeTokens.font_mono())
	le.add_theme_font_size_override("font_size", 11)
	ThemeTokens.style_line_edit(le)
	le.text_submitted.connect(func(t: String): on_commit.call(t))
	le.focus_exited.connect(func(): on_commit.call(le.text))
	row.add_child(le)

	var apply_b := Button.new()
	apply_b.text = "✓"
	apply_b.custom_minimum_size = Vector2(34, 30)
	ThemeTokens.apply_button(apply_b, "default", 6, 6, 2)
	apply_b.pressed.connect(func(): on_commit.call(le.text))
	row.add_child(apply_b)


func _add_kv(k_txt: String, v_txt: String) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var k := ThemeTokens.make_label(k_txt, 10, ThemeTokens.text_secondary(), "ui")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(k)
	var v := ThemeTokens.make_label(v_txt, 10, ThemeTokens.text_primary(), "mono")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)


func _make_sep() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeTokens.border()
	sb.content_margin_top = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep
