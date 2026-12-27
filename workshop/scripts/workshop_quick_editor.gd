class_name WorkshopQuickEditor
extends VBoxContainer

## Quick Customization, 6 Workshop Environments, Wear & Dirt + CLEAN DRONE, and Unified
## Favorites Hub Inspector for DRONE WORKSHOP (Stage 8-D, 8-E, 8-G).
## Lets any player style a complete cohesive drone in 3-4 taps:
##   1. Style Archetype (8 curated fast styles)
##   2. 3 Core Colors (Primary 60% / Secondary 30% / Accent 10%)
##   3. Quick Propellers (Blade count + translucent/solid finish)
##   4. 6 Workshop Environments (Pro Studio / Home Garage / Racing Pit / Industrial / Cyber Lab / Outdoor Table)
##   5. Wear & Dirt (5 presets + fine sliders + dirt tint + CLEAN DRONE)
##   6. Unified Favorites Hub (Colors, Materials, Parts, Presets, Saved Builds)

signal quick_style_requested(preset_id: String)
signal quick_color_changed(role: String, color: Color)
signal quick_prop_changed(prop_part_id: String, prop_material: String)
signal quick_apply_requested()
signal environment_style_selected(style_id: String)
signal wear_changed(wear_dict: Dictionary, commit_history: bool)
signal clean_drone_requested()
signal favorite_color_applied(color: Color)
signal favorite_material_applied(mat_id: String)
signal favorite_part_applied(part_id: String)
signal favorite_preset_applied(preset_id: String)
signal favorite_build_applied(build_id: String)

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const PresetDefScript = preload("res://workshop/resources/drone_preset_definition.gd")
const WearDefScript = preload("res://workshop/resources/drone_wear_definition.gd")
const EnvScript = preload("res://workshop/scripts/workshop_environment.gd")
const FavoritesScript = preload("res://workshop/scripts/workshop_favorites.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")

const QUICK_STYLES: Array[String] = [
	"stealth", "racing_red", "cyberpunk", "arctic",
	"royal_gold", "toxic", "forest", "lava"
]

const QUICK_SWATCHES_PRIMARY: Array[String] = [
	"#16191D", "#25282D", "#F5F7F8", "#D92332", "#1556D8", "#555D3D", "#C2AB83", "#112844"
]

const QUICK_SWATCHES_SECONDARY: Array[String] = [
	"#16191D", "#343B43", "#E9E9E5", "#A2CFE8", "#495449", "#8C7353", "#631C32", "#42265F"
]

const QUICK_SWATCHES_ACCENT: Array[String] = [
	"#FF671D", "#FFE100", "#00E5FF", "#B7FF21", "#FF2E91", "#C7AA72", "#D92332", "#42F568"
]

var _preset_idx: int = 11
var _config: ConfigScript = null
var _env_style: String = "studio"
var _active_subtab: String = "quick" # "quick" | "wear" | "env" | "favorites"


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ThemeTokens.gap(9))


func set_state(preset_idx: int, config: ConfigScript, env_style: String, subtab: String = "") -> void:
	_preset_idx = preset_idx
	_config = config
	_env_style = env_style
	if subtab in ["quick", "wear", "env", "favorites"]:
		_active_subtab = subtab
	_rebuild()


func get_active_subtab() -> String:
	return _active_subtab


func _rebuild() -> void:
	for ch in get_children():
		ch.queue_free()

	var en := ThemeTokens.is_en()

	# 4-way compact subtab bar
	var tabs := GridContainer.new()
	tabs.name = "QuickSubTabRow"
	tabs.columns = 2
	tabs.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	tabs.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(tabs)

	var fav_total := FavoritesScript.get_total_count()
	var tab_defs := [
		{"id": "quick", "icon_id": "cat_quick", "ua": "Тюнінг", "en": "Quick"},
		{"id": "wear", "icon_id": "wear", "ua": "Знос", "en": "Wear"},
		{"id": "env", "icon_id": "scene", "ua": "Студія", "en": "Scene"},
		{"id": "favorites", "icon_id": "star_filled", "ua": "Улюблене (%d)" % fav_total, "en": "Favs (%d)" % fav_total},
	]
	for td in tab_defs:
		var tid: String = str(td["id"])
		var tb := Button.new()
		tb.name = "QuickTab_" + tid
		tb.text = str(td["en" if en else "ua"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		tb.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(tb, "selected" if tid == _active_subtab else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
		ThemeTokens.set_button_icon(tb, str(td["icon_id"]), 17, false)
		tb.pressed.connect(func():
			_active_subtab = tid
			_rebuild()
		)
		tabs.add_child(tb)

	match _active_subtab:
		"quick":
			_build_quick_tab(en)
		"wear":
			_build_wear_tab(en)
		"env":
			_build_env_tab(en)
		"favorites":
			_build_favorites_tab(en)


# ==============================================================================
# TAB 1: QUICK CUSTOMIZATION (STYLE + 3 COLORS + PROPELLERS + APPLY)
# ==============================================================================
func _build_quick_tab(en: bool) -> void:
	var intro := ThemeTokens.make_label(
		ThemeTokens.tx("Швидке оформлення за 3 кроки: стиль, 3 головні кольори та пропелери.", "Complete cohesive look in 3 taps: style archetype, 3 core colors & propellers."),
		ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui"
	)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)

	# Step 1: Style Archetype
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("1. ВИБІР СТИЛЮ", "1. PICK A STYLE")))
	var s_grid := GridContainer.new()
	s_grid.name = "QuickStyleGrid"
	s_grid.columns = 2
	s_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	s_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(s_grid)

	for pid in QUICK_STYLES:
		var pdef := PresetDefScript.get_preset(pid) as PresetDefScript
		if pdef == null:
			continue
		var b := Button.new()
		b.name = "QuickStyle_" + pid
		b.text = pdef.get_label(en)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(b, "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
		if not FullVersion.style_allowed(pid == "factory"):
			ThemeTokens.set_button_icon(b, "lock", 16, false)
		b.pressed.connect(func(): quick_style_requested.emit(pid))
		s_grid.add_child(b)

	add_child(_make_sep())

	# Step 2: 3 Core Colors (60% / 30% / 10%)
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("2. ТРИ ГОЛОВНІ КОЛЬОРИ (60/30/10)", "2. THREE MAIN COLORS (60/30/10)")))
	var sc: Dictionary = _config.scheme_colors if _config != null else {}
	_add_quick_color_row(ThemeTokens.tx("Основний (60%)", "Primary (60%)"), "primary", str(sc.get("primary", "#F5F7F8")), QUICK_SWATCHES_PRIMARY)
	_add_quick_color_row(ThemeTokens.tx("Додатковий (30%)", "Secondary (30%)"), "secondary", str(sc.get("secondary", "#16191D")), QUICK_SWATCHES_SECONDARY)
	_add_quick_color_row(ThemeTokens.tx("Акцент (10%)", "Accent (10%)"), "accent", str(sc.get("accent", "#FF671D")), QUICK_SWATCHES_ACCENT)

	add_child(_make_sep())

	# Step 3: Propellers Quick Pick
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("3. ПРОПЕЛЕРИ", "3. PROPELLERS")))
	var parts: Dictionary = _config.get_parts() if _config != null else {}
	var cur_prop := str(parts.get("propellers", "prop_stock"))
	var cur_pmat := str(parts.get("prop_material", "solid_plastic"))

	var prop_flow := HFlowContainer.new()
	prop_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	prop_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(prop_flow)

	for raw_p in PartDefScript.get_parts_for_category("propellers"):
		var pdef := raw_p as PartDefScript
		if pdef == null:
			continue
		var compat := StatsCalc.check_part_compatibility(_preset_idx, parts, pdef.id, 0)
		var ok := bool(compat.get("compatible", true))
		var pb := Button.new()
		pb.name = "QuickProp_" + pdef.id
		pb.text = pdef.get_label(en)
		pb.disabled = not ok
		pb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		pb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(pb, "selected" if pdef.id == cur_prop else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		pb.pressed.connect(func(): quick_prop_changed.emit(pdef.id, cur_pmat))
		prop_flow.add_child(pb)

	var mat_flow := HFlowContainer.new()
	mat_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	mat_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(mat_flow)

	for pmk in ["solid_plastic", "transparent", "smoked_transparent", "gradient", "carbon_style"]:
		var mb := Button.new()
		mb.name = "QuickPropMat_" + pmk
		mb.text = PartDefScript.get_prop_material_label(pmk, en)
		mb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		mb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(mb, "selected" if pmk == cur_pmat else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		mb.pressed.connect(func(): quick_prop_changed.emit(cur_prop, pmk))
		mat_flow.add_child(mb)

	add_child(_make_sep())

	# Step 4: Instant Apply CTA
	var apply_btn := Button.new()
	apply_btn.name = "QuickApplyButton"
	apply_btn.text = ThemeTokens.tx("ЗАСТОСУВАТИ ТА ЗБЕРЕГТИ", "APPLY & SAVE DESIGN")
	apply_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(46))
	apply_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	ThemeTokens.apply_button(apply_btn, "primary", 9, ThemeTokens.gap(14), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(apply_btn, "check", 19, false)
	apply_btn.pressed.connect(func(): quick_apply_requested.emit())
	add_child(apply_btn)


func _add_quick_color_row(label_text: String, role: String, active_hex: String, swatches: Array[String]) -> void:
	var norm_active := PaletteScript.normalize_hex(active_hex)
	var lbl := ThemeTokens.make_label("%s · %s" % [label_text, norm_active], ThemeTokens.fs(13), ThemeTokens.text_secondary(), "mono")
	add_child(lbl)

	var grid := GridContainer.new()
	grid.columns = 4 if ThemeTokens.is_volt_style() else 8
	grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(grid)

	var sw_h := ThemeTokens.sz(38, 34)
	for hx in swatches:
		var col := PaletteScript.parse_hex(hx)
		var is_sel := (PaletteScript.normalize_hex(hx) == norm_active)
		var b := Button.new()
		b.name = "QuickCol_%s_%s" % [role, hx.replace("#", "")]
		b.text = ""
		b.tooltip_text = "%s (%s)" % [PaletteScript.find_name_for_hex(hx, ThemeTokens.is_en()), hx]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(sw_h, sw_h)
		var sb := ThemeTokens.style_panel(col, ThemeTokens.accent() if is_sel else Color(1, 1, 1, 0.25), 7, 0, 0, 3 if is_sel else 1)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", ThemeTokens.style_panel(col.lightened(0.08), Color.WHITE, 7, 0, 0, 2))
		b.add_theme_stylebox_override("pressed", sb)
		b.pressed.connect(func(): quick_color_changed.emit(role, col))
		grid.add_child(b)


# ==============================================================================
# TAB 2: WEAR & DIRT + CLEAN DRONE (Section 26-D)
# ==============================================================================
func _build_wear_tab(en: bool) -> void:
	var wear: Dictionary = _config.get_wear() if _config != null else WearDefScript.make_default_wear()
	var cur_preset := str(wear.get("preset", "factory_new"))
	var has_any := WearDefScript.has_active_wear(wear)
	var flight_grime := float(wear.get("flight_grime", 0.0))

	var info := ThemeTokens.make_label(
		ThemeTokens.tx(
			"Природні потертості граней, подряпини пропелерів/TPU, польовий пил і сліди експлуатації. Лінзи камер і мідь моторів завжди чисті.",
			"Natural edge wear, prop/TPU scratches, field dust & post-flight grime. Camera optics & copper windings stay spotless."
		),
		ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui"
	)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(info)

	# CLEAN DRONE hero button
	var clean_btn := Button.new()
	clean_btn.name = "CleanDroneButton"
	clean_btn.text = ThemeTokens.tx("ОЧИСТИТИ ДРОН (CLEAN DRONE)", "CLEAN DRONE (RESTORE NEW)") if has_any \
			else ThemeTokens.tx("Дрон ідеально чистий", "Drone is Spotless")
	clean_btn.disabled = not has_any
	clean_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(46))
	clean_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(clean_btn, "primary" if has_any else "ghost", 9, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(clean_btn, "clean" if has_any else "check", 19, false)
	clean_btn.pressed.connect(func(): clean_drone_requested.emit())
	add_child(clean_btn)

	if flight_grime > 0.01:
		var grime_lbl := ThemeTokens.make_label(
			ThemeTokens.tx("Наліт після польотів: %d%% (натисніть CLEAN DRONE для очищення)", "Post-flight grime: %d%% (tap CLEAN DRONE to wash)") % int(roundf(flight_grime * 100.0)),
			ThemeTokens.fs(13), ThemeTokens.warning(), "mono"
		)
		grime_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(grime_lbl)

	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("СТАН ЗНОШЕННЯ (5 ПРЕСЕТІВ)", "WEAR CONDITION (5 PRESETS)")))
	var p_flow := HFlowContainer.new()
	p_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	p_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(p_flow)

	for pid in WearDefScript.PRESET_ORDER:
		var pb := Button.new()
		pb.name = "WearPreset_" + pid
		pb.text = WearDefScript.get_preset_label(pid, en)
		pb.tooltip_text = WearDefScript.get_preset_description(pid, en)
		pb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		pb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(pb, "selected" if pid == cur_preset else "default", 8, ThemeTokens.gap(11), ThemeTokens.gap(5))
		pb.pressed.connect(func():
			var next_w := WearDefScript.make_preset_wear(pid, str(wear.get("dirt_tint", "#74624E")), flight_grime)
			wear_changed.emit(next_w, true)
		)
		p_flow.add_child(pb)

	var desc_lbl := ThemeTokens.make_label(WearDefScript.get_preset_description(cur_preset, en), ThemeTokens.fs(13), ThemeTokens.text_muted(), "ui")
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(desc_lbl)

	add_child(_make_sep())
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ТОНКЕ НАЛАШТУВАННЯ", "FINE WEAR SLIDERS")))

	_add_wear_slider(ThemeTokens.tx("Потертості граней", "Edge Wear & Scuffs"), float(wear.get("wear_amount", 0.0)),
		func(v: float, commit: bool):
			var nw := wear.duplicate(true)
			nw["wear_amount"] = v
			nw["preset"] = "custom"
			wear_changed.emit(WearDefScript.sanitize_wear(nw), commit)
	)
	_add_wear_slider(ThemeTokens.tx("Пил та польовий бруд", "Field Dust & Dirt"), float(wear.get("dirt_amount", 0.0)),
		func(v: float, commit: bool):
			var nw := wear.duplicate(true)
			nw["dirt_amount"] = v
			nw["preset"] = "custom"
			wear_changed.emit(WearDefScript.sanitize_wear(nw), commit)
	)
	_add_wear_slider(ThemeTokens.tx("Подряпини гвинтів і рами", "Prop & Frame Scratches"), float(wear.get("scratch_amount", 0.0)),
		func(v: float, commit: bool):
			var nw := wear.duplicate(true)
			nw["scratch_amount"] = v
			nw["preset"] = "custom"
			wear_changed.emit(WearDefScript.sanitize_wear(nw), commit)
	)

	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ВІДТІНОК ПИЛУ / БРУДУ", "DUST & DIRT TINT")))
	var tint_grid := GridContainer.new()
	tint_grid.columns = 2
	tint_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	tint_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(tint_grid)
	var cur_tint := PaletteScript.normalize_hex(str(wear.get("dirt_tint", "#74624E")))
	for tid in WearDefScript.DIRT_TINT_ORDER:
		var tmeta: Dictionary = WearDefScript.DIRT_TINTS[tid]
		var hx: String = str(tmeta["hex"])
		var is_t := (PaletteScript.normalize_hex(hx) == cur_tint)
		var tb := Button.new()
		tb.name = "WearTint_" + tid
		tb.text = WearDefScript.get_dirt_tint_label(tid, en)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		tb.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(tb, "selected" if is_t else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
		tb.pressed.connect(func():
			var nw := wear.duplicate(true)
			nw["dirt_tint"] = hx
			if not WearDefScript.has_active_wear(nw):
				nw["dirt_amount"] = 0.45
				nw["preset"] = "custom"
			wear_changed.emit(WearDefScript.sanitize_wear(nw), true)
		)
		tint_grid.add_child(tb)


func _add_wear_slider(label_text: String, val: float, cb: Callable) -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", ThemeTokens.gap(2))
	add_child(wrap)

	var hdr := HBoxContainer.new()
	wrap.add_child(hdr)
	var k := ThemeTokens.make_label(label_text, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(k)
	var v_lbl := ThemeTokens.make_label("%d%%" % int(roundf(val * 100.0)), ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	hdr.add_child(v_lbl)

	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.02
	sl.custom_minimum_size = Vector2(0, ThemeTokens.sz(30, 28))
	ThemeTokens.style_slider(sl)
	sl.set_value_no_signal(clampf(val, 0.0, 1.0))
	sl.value_changed.connect(func(v: float):
		v_lbl.text = "%d%%" % int(roundf(v * 100.0))
		cb.call(v, false)
	)
	sl.drag_ended.connect(func(changed: bool):
		if changed:
			cb.call(sl.value, true)
	)
	wrap.add_child(sl)


# ==============================================================================
# TAB 3: 6 WORKSHOP ENVIRONMENT STYLES (Section 26-G / Recommendation #4)
# ==============================================================================
func _build_env_tab(en: bool) -> void:
	var info := ThemeTokens.make_label(
		ThemeTokens.tx(
			"Оберіть стиль оточення майстерні. Оптимізовано для мобільних і LOWSPEC без зайвих витрат VRAM.",
			"Choose your workshop showcase environment. Optimized for mobile & LOWSPEC with zero extra texture bloat."
		),
		ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui"
	)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(info)

	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("6 СТИЛІВ ОТОЧЕННЯ МАЙСТЕРНІ", "6 WORKSHOP ENVIRONMENTS")))

	for sid in EnvScript.ENV_STYLE_ORDER:
		var is_sel := (sid == _env_style)
		var card_panel := PanelContainer.new()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		add_child(card_panel)

		var btn := Button.new()
		btn.name = "EnvStyleBtn_" + sid
		btn.text = ""
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = EnvScript.get_style_description(sid, en)
		ThemeTokens.apply_button(btn, "selected" if is_sel else "default", 9, 0, 0)
		btn.pressed.connect(func():
			_env_style = sid
			environment_style_selected.emit(sid)
			_rebuild()
		)
		card_panel.add_child(btn)

		var mg := MarginContainer.new()
		mg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mg.add_theme_constant_override("margin_left", ThemeTokens.gap(11))
		mg.add_theme_constant_override("margin_right", ThemeTokens.gap(11))
		mg.add_theme_constant_override("margin_top", ThemeTokens.gap(8))
		mg.add_theme_constant_override("margin_bottom", ThemeTokens.gap(8))
		card_panel.add_child(mg)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", ThemeTokens.gap(3))
		mg.add_child(vb)

		var tr := HBoxContainer.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.add_theme_constant_override("separation", ThemeTokens.gap(6))
		vb.add_child(tr)
		tr.add_child(ThemeTokens.make_icon_rect("check" if is_sel else "scene", 16, ThemeTokens.accent() if is_sel else ThemeTokens.text_secondary()))
		var tl := ThemeTokens.make_label(EnvScript.get_style_label(sid, en), ThemeTokens.fs(15), ThemeTokens.accent() if is_sel else ThemeTokens.text_primary(), "bold")
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.add_child(tl)

		var dl := ThemeTokens.make_label(EnvScript.get_style_description(sid, en), ThemeTokens.fs(13), ThemeTokens.text_secondary(), "ui")
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(dl)


# ==============================================================================
# TAB 4: UNIFIED FAVORITES HUB (COLORS, MATERIALS, PARTS, PRESETS, BUILDS)
# ==============================================================================
func _build_favorites_tab(en: bool) -> void:
	var summary := FavoritesScript.get_all_favorites_summary()
	var fav_cols: Array = summary["colors"]
	var fav_mats: Array = summary["materials"]
	var fav_parts: Array = summary["parts"]
	var fav_presets: Array = summary["presets"]
	var fav_builds: Array = summary["builds"]

	var total := fav_cols.size() + fav_mats.size() + fav_parts.size() + fav_presets.size() + fav_builds.size()
	if total == 0:
		var emp := ThemeTokens.make_label(
			ThemeTokens.tx(
				"Список улюбленого поки порожній.\nНатискайте зірочку у Палітрі кольорів, Матеріалах, Деталях, Пресетах чи Моїх Збірках — усе збережеться тут для миттєвого доступу!",
				"No favorites bookmarked yet.\nTap the star in Color Picker, PBR Materials, Modular Parts, Presets or My Builds — they will appear here for 1-tap access!"
			),
			ThemeTokens.fs(14), ThemeTokens.text_muted(), "ui"
		)
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(emp)
		return

	if not fav_cols.is_empty():
		add_child(ThemeTokens.make_section_header(ThemeTokens.tx("УЛЮБЛЕНІ КОЛЬОРИ (%d)", "FAVORITE COLORS (%d)") % fav_cols.size()))
		var cf := HFlowContainer.new()
		cf.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
		cf.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
		add_child(cf)
		var fsw := ThemeTokens.sz(40, 36)
		for hx in fav_cols:
			var col := PaletteScript.parse_hex(str(hx))
			var b := Button.new()
			b.text = ""
			b.tooltip_text = "%s (%s)" % [PaletteScript.find_name_for_hex(str(hx), en), str(hx)]
			b.custom_minimum_size = Vector2(fsw, fsw)
			var sb := ThemeTokens.style_panel(col, ThemeTokens.border_strong(), 7, 0, 0, 1)
			b.add_theme_stylebox_override("normal", sb)
			b.add_theme_stylebox_override("hover", ThemeTokens.style_panel(col.lightened(0.08), Color.WHITE, 7, 0, 0, 2))
			b.pressed.connect(func(): favorite_color_applied.emit(col))
			cf.add_child(b)

	if not fav_mats.is_empty():
		add_child(ThemeTokens.make_section_header(ThemeTokens.tx("УЛЮБЛЕНІ МАТЕРІАЛИ (%d)", "FAVORITE MATERIALS (%d)") % fav_mats.size()))
		var mf := HFlowContainer.new()
		mf.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
		mf.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
		add_child(mf)
		for mid in fav_mats:
			var def := MaterialDefScript.get_definition(str(mid)) as MaterialDefScript
			var mb := Button.new()
			mb.text = def.get_label(en)
			mb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
			mb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
			ThemeTokens.apply_button(mb, "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
			ThemeTokens.set_button_icon(mb, "cat_materials", 17, false)
			mb.pressed.connect(func(): favorite_material_applied.emit(str(mid)))
			mf.add_child(mb)

	if not fav_parts.is_empty():
		add_child(ThemeTokens.make_section_header(ThemeTokens.tx("УЛЮБЛЕНІ ДЕТАЛІ (%d)", "FAVORITE PARTS (%d)") % fav_parts.size()))
		for pid in fav_parts:
			var pdef := PartDefScript.get_part(str(pid)) as PartDefScript
			if pdef == null:
				continue
			var pb := Button.new()
			pb.text = pdef.get_label(en)
			pb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			pb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
			pb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
			ThemeTokens.apply_button(pb, "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
			ThemeTokens.set_button_icon(pb, "star_filled", 17, false)
			pb.pressed.connect(func(): favorite_part_applied.emit(str(pid)))
			add_child(pb)

	if not fav_presets.is_empty():
		add_child(ThemeTokens.make_section_header(ThemeTokens.tx("УЛЮБЛЕНІ СТИЛІ (%d)", "FAVORITE PRESETS (%d)") % fav_presets.size()))
		var pf := HFlowContainer.new()
		pf.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
		pf.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
		add_child(pf)
		for pr_id in fav_presets:
			var pr := PresetDefScript.get_preset(str(pr_id)) as PresetDefScript
			var prb := Button.new()
			prb.text = pr.get_label(en)
			prb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
			prb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
			ThemeTokens.apply_button(prb, "selected", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
			ThemeTokens.set_button_icon(prb, "cat_presets", 17, false)
			prb.pressed.connect(func(): favorite_preset_applied.emit(str(pr_id)))
			pf.add_child(prb)

	if not fav_builds.is_empty():
		add_child(ThemeTokens.make_section_header(ThemeTokens.tx("УЛЮБЛЕНІ ЗБІРКИ (%d)", "FAVORITE BUILDS (%d)") % fav_builds.size()))
		for rec in fav_builds:
			var bid := str(rec["id"])
			var bb := Button.new()
			bb.text = "%s · %s" % [str(rec["name"]), DroneCatalog.get_drone_name(int(rec.get("drone_preset_index", 11)))]
			bb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			bb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
			bb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
			ThemeTokens.apply_button(bb, "selected", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
			ThemeTokens.set_button_icon(bb, "star_filled", 17, false)
			bb.pressed.connect(func(): favorite_build_applied.emit(bid))
			add_child(bb)


func _make_sep() -> HSeparator:
	var s := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeTokens.border()
	sb.content_margin_top = 1
	s.add_theme_stylebox_override("separator", sb)
	return s
