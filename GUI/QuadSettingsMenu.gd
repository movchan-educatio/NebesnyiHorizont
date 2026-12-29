extends MarginContainer


signal closed


@onready var panel := $PanelContainer
@onready var vbox := $PanelContainer/VBoxContainer

@onready var quad_grid := $PanelContainer/VBoxContainer/SettingsHBox/QuadScroll/Quad
@onready var angle_slider := $PanelContainer/VBoxContainer/SettingsHBox/QuadScroll/Quad/AngleSlider
@onready var angle_text := $PanelContainer/VBoxContainer/SettingsHBox/QuadScroll/Quad/AngleCurrent
@onready var weight_slider := $PanelContainer/VBoxContainer/SettingsHBox/QuadScroll/Quad/DryWeightSlider
@onready var weight_text := $PanelContainer/VBoxContainer/SettingsHBox/QuadScroll/Quad/DryWeightCurrent
@onready var batt_slider := $PanelContainer/VBoxContainer/SettingsHBox/QuadScroll/Quad/BatteryWeightSlider
@onready var batt_text := $PanelContainer/VBoxContainer/SettingsHBox/QuadScroll/Quad/BatteryWeightCurrent

@onready var rates := $PanelContainer/VBoxContainer/SettingsHBox/RatesScroll/Rates
@onready var rate_grid := $PanelContainer/VBoxContainer/SettingsHBox/RatesScroll/Rates/RateAdjust
@onready var pitch_slider := rate_grid.get_node("PitchSlider")
@onready var pitch_text := rate_grid.get_node("PitchRate")
@onready var pitch_expo_slider := rate_grid.get_node("PitchExpoSlider")
@onready var pitch_expo_text := rate_grid.get_node("PitchExpo")
@onready var roll_slider := rate_grid.get_node("RollSlider")
@onready var roll_text := rate_grid.get_node("RollRate")
@onready var roll_expo_slider := rate_grid.get_node("RollExpoSlider")
@onready var roll_expo_text := rate_grid.get_node("RollExpo")
@onready var yaw_slider := rate_grid.get_node("YawSlider")
@onready var yaw_text := rate_grid.get_node("YawRate")
@onready var yaw_expo_slider := rate_grid.get_node("YawExpoSlider")
@onready var yaw_expo_text := rate_grid.get_node("YawExpo")

@onready var rate_graph := $PanelContainer/VBoxContainer/SettingsHBox/RatesScroll/Rates/RateGraph

@onready var buttons := $PanelContainer/VBoxContainer/ButtonsHBox
@onready var reset_quad := $PanelContainer/VBoxContainer/ButtonsHBox/ButtonResetQuad
@onready var reset_rates := $PanelContainer/VBoxContainer/ButtonsHBox/ButtonResetRates
@onready var back := $PanelContainer/VBoxContainer/ButtonsHBox/ButtonBack

var _preset_buttons := {}
var _preset_desc: Label = null
var _summary_label: Label = null
var _header_left: Label = null
var _header_right: Label = null
var _title_label: Label = null
var _rates_title: Label = null

## Suppresses slider callbacks while the UI is refreshed from saved values.
## Without this, opening the menu (or switching language) would look like a
## pilot edit and silently mark a clean rate profile as custom.
var _syncing_ui: bool = false
var _dz_slider: HSlider = null
var _dz_val: Label = null
var _sm_slider: HSlider = null
var _sm_val: Label = null
const BetaflightTuningScript := preload("res://workshop/scripts/betaflight_tuning.gd")
var _bf_profile: Dictionary = {}
var _bf_preset_btns: Dictionary = {}
var _bf_sliders: Dictionary = {}
var _bf_code_edit: LineEdit = null


func _ui_text(uk: String, en: String) -> String:
	return en if MenuUI.is_english() else uk


func _ready() -> void:
	theme = MenuUI.theme()
	_apply_military_styling()

	var _discard = angle_slider.connect("value_changed", Callable(self, "_on_angle_changed"))
	_discard = weight_slider.connect("value_changed", Callable(self, "_on_weight_changed"))
	_discard = batt_slider.connect("value_changed", Callable(self, "_on_batt_changed"))

	_discard = pitch_slider.connect("value_changed", Callable(self, "_on_pitch_rate_changed"))
	_discard = pitch_expo_slider.connect("value_changed", Callable(self, "_on_pitch_expo_changed"))
	_discard = roll_slider.connect("value_changed", Callable(self, "_on_roll_rate_changed"))
	_discard = roll_expo_slider.connect("value_changed", Callable(self, "_on_roll_expo_changed"))
	_discard = yaw_slider.connect("value_changed", Callable(self, "_on_yaw_rate_changed"))
	_discard = yaw_expo_slider.connect("value_changed", Callable(self, "_on_yaw_expo_changed"))

	_discard = reset_quad.connect("pressed", Callable(self, "_on_reset_quad_pressed"))
	_discard = reset_rates.connect("pressed", Callable(self, "_on_reset_rates_pressed"))
	_discard = back.connect("pressed", Callable(self, "_on_back_pressed"))

	_build_flight_preset_strip()
	_build_left_telemetry_card()
	_build_stick_tuning_section()
	_build_betaflight_lab_section()
	if not Controls.settings_updated.is_connected(_sync_stick_tuning_ui):
		Controls.settings_updated.connect(_sync_stick_tuning_ui)

	# A mobile flight may own the shared Quad.cfg mirror; give the desktop its
	# own saved feel back before the sliders read it.
	GameSettings.restore_desktop_rates_if_mobile_owned()
	QuadSettings.load_quad_settings()
	update_QuadGUI()
	update_RatesGUI()
	rate_graph.set_rates(Vector3(pitch_slider.value, roll_slider.value, yaw_slider.value),
			Vector3(pitch_expo_slider.value, roll_expo_slider.value, yaw_expo_slider.value))
	MenuUI.localize_tree(self)


func _exit_tree() -> void:
	if Controls.settings_updated.is_connected(_sync_stick_tuning_ui):
		Controls.settings_updated.disconnect(_sync_stick_tuning_ui)


func _apply_military_styling() -> void:
	# Remove outer transparent margin so our Tactical C2 Backdrop covers 100% of the screen
	for side in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_%s" % side, 0)

	var bg := MenuUI.background(MenuUI.BG, false)
	add_child(bg)
	move_child(bg, 0)

	# Wrap PanelContainer inside a padded MarginContainer so it sits framed inside the C2 border
	var frame_margin := MarginContainer.new()
	var viewport_size := get_viewport_rect().size
	if MenuUI.is_mobile_ui():
		var rate_edges := MenuUI.mobile_edge_margins(viewport_size)
		frame_margin.add_theme_constant_override("margin_left", int(rate_edges.x))
		frame_margin.add_theme_constant_override("margin_right", int(rate_edges.z))
		frame_margin.add_theme_constant_override("margin_top", maxi(20, int(rate_edges.y)))
		frame_margin.add_theme_constant_override("margin_bottom", maxi(20, int(rate_edges.w)))
	else:
		for side in ["left", "right"]:
			frame_margin.add_theme_constant_override("margin_%s" % side,
					minf(48.0, viewport_size.x * 0.025))
		for side in ["top", "bottom"]:
			frame_margin.add_theme_constant_override("margin_%s" % side,
					minf(36.0, viewport_size.y * 0.04))
	remove_child(panel)
	add_child(frame_margin)
	frame_margin.add_child(panel)

	var p_sb := MenuUI._style(MenuUI.PANEL, MenuUI.BORDER_HIGHLIGHT, 2, 3, 28, 22, 5)
	panel.add_theme_stylebox_override("panel", p_sb)
	vbox.add_theme_constant_override("separation", 20)
	var settings_hbox := vbox.get_node("SettingsHBox") as HBoxContainer
	var quad_scroll := settings_hbox.get_node("QuadScroll") as ScrollContainer
	var rates_scroll := settings_hbox.get_node("RatesScroll") as ScrollContainer
	for scroll in [quad_scroll, rates_scroll]:
		scroll.custom_minimum_size.x = 0.0
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.size_flags_stretch_ratio = 1.0
	settings_hbox.add_theme_constant_override("separation", minf(32.0, viewport_size.x * 0.025))

	# Add Military C2 Top Strip above Title
	var header_strip := PanelContainer.new()
	var hs_sb := StyleBoxFlat.new()
	hs_sb.bg_color = MenuUI.PANEL_HEADER
	hs_sb.border_color = MenuUI.WARN_AMBER
	hs_sb.border_width_left = 4
	hs_sb.border_width_bottom = 1
	hs_sb.content_margin_left = 14
	hs_sb.content_margin_right = 14
	hs_sb.content_margin_top = 6
	hs_sb.content_margin_bottom = 6
	header_strip.add_theme_stylebox_override("panel", hs_sb)
	var hs_row := HBoxContainer.new()
	header_strip.add_child(hs_row)
	_header_left = MenuUI.body(_ui_text("НАЛАШТУВАННЯ ПОЛЬОТУ · FPV", "FLIGHT SETTINGS · FPV"), 14, MenuUI.WARN_AMBER)
	_header_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hs_row.add_child(_header_left)
	_header_right = MenuUI.body(_ui_text("КОНФІГУРАЦІЯ ПОЛЬОТНОГО КОНТРОЛЕРА", "FLIGHT CONTROLLER CONFIGURATION"), 13, MenuUI.MIL_GREEN_LIGHT)
	hs_row.add_child(_header_right)
	vbox.add_child(header_strip)
	vbox.move_child(header_strip, 0)

	_title_label = vbox.get_node_or_null("Title") as Label
	if _title_label != null:
		_title_label.text = _ui_text("ПАРАМЕТРИ ДРОНА", "DRONE SETTINGS")
		_title_label.add_theme_font_size_override("font_size", 28)
		_title_label.add_theme_color_override("font_color", MenuUI.FPV_TEXT)
		if MenuUI.is_mobile_ui():
			_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	# Translate Left Grid Labels
	var angle_lbl := quad_grid.get_node_or_null("AngleLabel") as Label
	if angle_lbl != null:
		angle_lbl.text = _ui_text("Кут камери FPV:", "FPV camera angle:")
		angle_lbl.add_theme_color_override("font_color", MenuUI.TEXT)
	var dry_lbl := quad_grid.get_node_or_null("DryWeightLabel") as Label
	if dry_lbl != null:
		dry_lbl.text = _ui_text("Суха маса борту:", "Dry aircraft mass:")
		dry_lbl.add_theme_color_override("font_color", MenuUI.TEXT)
	var batt_lbl := quad_grid.get_node_or_null("BatteryWeightLabel") as Label
	if batt_lbl != null:
		batt_lbl.text = _ui_text("Маса акумулятора:", "Battery mass:")
		batt_lbl.add_theme_color_override("font_color", MenuUI.TEXT)

	quad_grid.add_theme_constant_override("h_separation", 24)
	quad_grid.add_theme_constant_override("v_separation", 18)
	rate_grid.add_theme_constant_override("h_separation", 6)
	rate_grid.add_theme_constant_override("v_separation", 10)
	for slider_name in ["PitchSlider", "RollSlider", "YawSlider"]:
		(rate_grid.get_node(slider_name) as HSlider).custom_minimum_size.x = 130.0
	for slider_name in ["PitchExpoSlider", "RollExpoSlider", "YawExpoSlider"]:
		(rate_grid.get_node(slider_name) as HSlider).custom_minimum_size.x = 70.0
	for label_name in ["PitchRate", "RollRate", "YawRate"]:
		(rate_grid.get_node(label_name) as Label).custom_minimum_size.x = 82.0
	for label_name in ["PitchExpo", "RollExpo", "YawExpo"]:
		(rate_grid.get_node(label_name) as Label).custom_minimum_size.x = 74.0

	# Translate Right Rates Labels
	_rates_title = rates.get_node_or_null("RatesLabel") as Label
	if _rates_title != null:
		_rates_title.text = _ui_text("ПРОФІЛЬ РЕЙТІВ ТА ЕКСПО", "RATES & EXPO PROFILE")
		_rates_title.add_theme_font_size_override("font_size", 16)
		_rates_title.add_theme_color_override("font_color", MenuUI.FPV_GREEN)

	var p_lbl := rate_grid.get_node_or_null("PitchLabel") as Label
	if p_lbl != null:
		p_lbl.text = "Тангаж"
		p_lbl.add_theme_color_override("font_color", Color("ff6e59"))
	var r_lbl := rate_grid.get_node_or_null("RollLabel") as Label
	if r_lbl != null:
		r_lbl.text = "Крен"
		r_lbl.add_theme_color_override("font_color", MenuUI.ACCENT)
	var y_lbl := rate_grid.get_node_or_null("YawLabel") as Label
	if y_lbl != null:
		y_lbl.text = "Рискання"
		y_lbl.add_theme_color_override("font_color", Color("6bc2ff"))

	# Translate bottom action buttons
	buttons.add_theme_constant_override("separation", 18)
	reset_quad.text = _ui_text("⟲  СКИНУТИ ПАРАМЕТРИ БОРТУ", "⟲  RESET AIRCRAFT SETTINGS")
	reset_quad.custom_minimum_size = Vector2(280, 46)
	reset_rates.text = _ui_text("⟲  СКИНУТИ РЕЙТИ", "⟲  RESET RATES")
	reset_rates.custom_minimum_size = Vector2(230, 46)
	back.text = _ui_text("←  НАЗАД ДО ПАУЗИ", "←  BACK TO PAUSE")
	back.custom_minimum_size = Vector2(240, 46)


func _build_left_telemetry_card() -> void:
	var quad_scroll := quad_grid.get_parent()
	if quad_scroll == null:
		return
	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 18)

	quad_scroll.remove_child(quad_grid)
	quad_scroll.add_child(left_vbox)

	left_vbox.add_child(MenuUI.section("ФІЗИЧНІ ПАРАМЕТРИ БОРТУ", "БОРТ"))
	left_vbox.add_child(quad_grid)

	left_vbox.add_child(MenuUI.section("ТАКТИКО-ТЕХНІЧНЕ ЗВЕДЕННЯ (ТТХ)", "ТТХ"))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuUI._style(MenuUI.CARD, MenuUI.BORDER, 1, 2, 18, 14, 4))
	left_vbox.add_child(card)

	_summary_label = MenuUI.body("", 15, MenuUI.TEXT)
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(_summary_label)
	_refresh_summary_card()


func _refresh_summary_card() -> void:
	if _summary_label == null:
		return
	var p := DroneCatalog.preset(Global.drone_preset)
	var dry_g := int(round(QuadSettings.dry_weight * 1000.0))
	var batt_g := int(round(QuadSettings.battery_weight * 1000.0))
	var pay_g := int(round(QuadSettings.payload_weight * 1000.0))
	var total_g := dry_g + batt_g + pay_g
	var is_en := MenuUI.is_english()
	var drone_name := str(p.get("name_en", MenuUI.translate_text(str(p.get("name", "UAV"))))) if is_en else str(p.get("name", "БПЛА"))
	var drone_tag := MenuUI.translate_text(str(p.get("tag", "FPV"))) if is_en else str(p.get("tag", "FPV"))
	var drop_info := "Contact payload / no drop" if is_en else "Контактна БЧ / без скиду"
	if not bool(p.get("combat", false)):
		drop_info = "Training / civilian" if is_en else "Тренувальний / цивільний"
	elif is_en:
		drop_info = str(p.get("drop_name_en", "Contact payload" if not bool(p.get("has_drop", false)) else "Payload drop"))
	else:
		drop_info = str(p.get("drop_name", drop_info))
	if is_en:
		_summary_label.text = (
			"ACTIVE AIRCRAFT:  %s  [%s]\n"
			+ "DRY MASS:  %d g   •   BATTERY:  %d g   •   PAYLOAD:  %d g\n"
			+ "TAKEOFF MASS:  %d g (%.2f kg)\n"
			+ "MOTORS:  %d KV   •   PROPS:  %.1f\" × %.1f (%d blades)\n"
			+ "PAYLOAD PROFILE:  %s"
		) % [drone_name, drone_tag, dry_g, batt_g, pay_g, total_g,
			float(total_g) / 1000.0, int(p.get("kv", 1700)), float(p.get("prop_d", 7.0)),
			float(p.get("prop_p", 4.0)), int(p.get("blades", 3)), drop_info]
	else:
		_summary_label.text = (
			"АКТИВНИЙ БОРТ:  %s  [%s]\n"
			+ "СУХА МАСА:  %d г   •   АКБ:  %d г   •   БЧ:  %d г\n"
			+ "ПОВНА ЗЛІТНА МАСА:  %d г (%.2f кг)\n"
			+ "МОТОРИ:  %d KV   •   ПРОПЕЛЕРИ:  %.1f\" × %.1f (%d лоп.)\n"
			+ "БОЙОВЕ ОСНАЩЕННЯ:  %s"
		) % [drone_name, drone_tag, dry_g, batt_g, pay_g, total_g,
			float(total_g) / 1000.0, int(p.get("kv", 1700)), float(p.get("prop_d", 7.0)),
			float(p.get("prop_p", 4.0)), int(p.get("blades", 3)), drop_info]


## Compact deadband / smoothing controls in the aircraft (left) column so the
## whole flight feel can be tuned in one place.  Values live in Controls and
## are persisted with Controls.save_bindings().
func _build_stick_tuning_section() -> void:
	if quad_grid == null:
		return
	quad_grid.add_child(MenuUI.body(
			_ui_text("МЕРТВА ЗОНА / ЗГЛАДЖУВАННЯ", "DEADBAND / SMOOTHING"),
			13, MenuUI.FPV_GREEN))
	quad_grid.add_child(MenuUI.body("", 13, MenuUI.TEXT))
	quad_grid.add_child(MenuUI.body("", 13, MenuUI.TEXT))

	quad_grid.add_child(MenuUI.body(_ui_text("Мертва зона:", "Deadband:"), 13, MenuUI.TEXT))
	_dz_slider = HSlider.new()
	_dz_slider.min_value = 0.0
	_dz_slider.max_value = 0.30
	_dz_slider.step = 0.01
	_dz_slider.custom_minimum_size = Vector2(200, 0)
	_dz_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quad_grid.add_child(_dz_slider)
	_dz_val = MenuUI.body("%.2f" % Controls.stick_deadzone, 13, MenuUI.FPV_CYAN)
	_dz_val.custom_minimum_size = Vector2(70, 0)
	quad_grid.add_child(_dz_val)
	_dz_slider.value_changed.connect(_on_dz_changed)

	quad_grid.add_child(MenuUI.body(_ui_text("Згладжування:", "Smoothing:"), 13, MenuUI.TEXT))
	_sm_slider = HSlider.new()
	_sm_slider.min_value = 0.0
	_sm_slider.max_value = 0.50
	_sm_slider.step = 0.01
	_sm_slider.custom_minimum_size = Vector2(200, 0)
	_sm_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quad_grid.add_child(_sm_slider)
	_sm_val = MenuUI.body("%.2f" % Controls.stick_smoothing, 13, MenuUI.FPV_CYAN)
	_sm_val.custom_minimum_size = Vector2(70, 0)
	quad_grid.add_child(_sm_val)
	_sm_slider.value_changed.connect(_on_sm_changed)
	_sync_stick_tuning_ui()


func _build_betaflight_lab_section() -> void:
	if quad_grid == null:
		return
	_bf_profile = BetaflightTuningScript.get_profile(Global.drone_preset)
	quad_grid.add_child(MenuUI.body(
			_ui_text("BETAFLIGHT 4.5 PRO LAB", "BETAFLIGHT 4.5 PRO LAB"),
			13, MenuUI.WARN_AMBER))
	quad_grid.add_child(MenuUI.body("", 13, MenuUI.TEXT))
	quad_grid.add_child(MenuUI.body("", 13, MenuUI.TEXT))

	quad_grid.add_child(MenuUI.body(_ui_text("Профіль PID:", "PID Profile:"), 13, MenuUI.TEXT))
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	quad_grid.add_child(preset_row)
	_bf_preset_btns.clear()
	for row in BetaflightTuningScript.PRESETS:
		var pid := str(row["id"])
		var btn := Button.new()
		btn.text = str(row["en" if MenuUI.is_english() else "ua"]).split(" ")[0]
		btn.custom_minimum_size = Vector2(0, 30)
		btn.pressed.connect(func(): _apply_bf_preset(pid))
		preset_row.add_child(btn)
		_bf_preset_btns[pid] = btn
	quad_grid.add_child(MenuUI.body("BF4.5", 12, MenuUI.FPV_CYAN))

	_bf_sliders.clear()
	_add_bf_grid_slider("tpa_rate", _ui_text("TPA зниження:", "TPA Rate:"), 0.0, 0.85, 0.01, "%.2f")
	_add_bf_grid_slider("d_min_ratio", _ui_text("D-Min:", "D-Min Ratio:"), 0.15, 1.0, 0.01, "%.2f")
	_add_bf_grid_slider("anti_gravity_gain", _ui_text("Anti-Gravity:", "Anti-Gravity:"), 0.0, 5.0, 0.1, "%.1f")
	_add_bf_grid_slider("ff_gain", _ui_text("Feedforward:", "Feedforward:"), 0.0, 0.025, 0.001, "%.3f")

	quad_grid.add_child(MenuUI.body(_ui_text("Код BF1:", "BF1 Code:"), 13, MenuUI.TEXT))
	_bf_code_edit = LineEdit.new()
	_bf_code_edit.text = BetaflightTuningScript.encode_code(_bf_profile)
	_bf_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quad_grid.add_child(_bf_code_edit)
	var imp_btn := Button.new()
	imp_btn.text = _ui_text("Імп.", "Load")
	imp_btn.pressed.connect(_on_bf_import_pressed)
	quad_grid.add_child(imp_btn)


func _add_bf_grid_slider(key: String, label_txt: String, min_v: float, max_v: float, step_v: float, fmt: String) -> void:
	quad_grid.add_child(MenuUI.body(label_txt, 13, MenuUI.TEXT))
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = float(_bf_profile.get(key, min_v))
	sl.custom_minimum_size = Vector2(180, 0)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quad_grid.add_child(sl)
	var vl := MenuUI.body(fmt % sl.value, 13, MenuUI.FPV_CYAN)
	vl.custom_minimum_size = Vector2(70, 0)
	quad_grid.add_child(vl)
	sl.value_changed.connect(func(v: float):
		if _syncing_ui:
			return
		vl.text = fmt % v
		_bf_profile[key] = v
		_bf_profile["preset_id"] = "custom"
		_commit_bf_profile_live()
	)
	_bf_sliders[key] = [sl, vl, fmt]


func _apply_bf_preset(preset_id: String) -> void:
	_bf_profile = BetaflightTuningScript.get_preset_profile(preset_id)
	_syncing_ui = true
	for k in _bf_sliders.keys():
		var pair: Array = _bf_sliders[k]
		var val := float(_bf_profile.get(k, 0.0))
		(pair[0] as HSlider).set_value_no_signal(val)
		(pair[1] as Label).text = str(pair[2]) % val
	_syncing_ui = false
	_commit_bf_profile_live()
	BetaflightTuningScript.sync_rates_to_quad_settings(_bf_profile)
	update_RatesGUI()
	rate_graph.set_rates(Vector3(pitch_slider.value, roll_slider.value, yaw_slider.value),
			Vector3(pitch_expo_slider.value, roll_expo_slider.value, yaw_expo_slider.value))


func _on_bf_import_pressed() -> void:
	if _bf_code_edit == null:
		return
	var res := BetaflightTuningScript.decode_code(_bf_code_edit.text)
	if not bool(res.get("ok", false)):
		return
	_bf_profile = res["profile"] as Dictionary
	_syncing_ui = true
	for k in _bf_sliders.keys():
		var pair: Array = _bf_sliders[k]
		var val := float(_bf_profile.get(k, 0.0))
		(pair[0] as HSlider).set_value_no_signal(val)
		(pair[1] as Label).text = str(pair[2]) % val
	_syncing_ui = false
	_commit_bf_profile_live()
	BetaflightTuningScript.sync_rates_to_quad_settings(_bf_profile)
	update_RatesGUI()


func _commit_bf_profile_live() -> void:
	BetaflightTuningScript.save_profile(Global.drone_preset, _bf_profile)
	if _bf_code_edit != null and is_instance_valid(_bf_code_edit):
		_bf_code_edit.text = BetaflightTuningScript.encode_code(_bf_profile)
	var tree := get_tree()
	if tree != null:
		var d := tree.get_first_node_in_group("player_drone")
		if d != null and d.get("flight_controller") != null:
			var fc: Node = d.get("flight_controller")
			if fc != null and fc.has_method("apply_betaflight_tuning"):
				fc.call("apply_betaflight_tuning", _bf_profile)


func _sync_stick_tuning_ui() -> void:
	if _dz_slider == null or _sm_slider == null:
		return
	_dz_slider.set_value_no_signal(clampf(Controls.stick_deadzone, 0.0, 0.30))
	if _dz_val != null:
		_dz_val.text = "%.2f" % Controls.stick_deadzone
	_sm_slider.set_value_no_signal(clampf(Controls.stick_smoothing, 0.0, 0.50))
	if _sm_val != null:
		_sm_val.text = "%.2f" % Controls.stick_smoothing


func _on_dz_changed(value: float) -> void:
	if _syncing_ui:
		return
	Controls.stick_deadzone = clampf(value, 0.0, 0.30)
	if _dz_val != null:
		_dz_val.text = "%.2f" % Controls.stick_deadzone
	Controls.save_bindings()


func _on_sm_changed(value: float) -> void:
	if _syncing_ui:
		return
	Controls.stick_smoothing = clampf(value, 0.0, 0.50)
	if _sm_val != null:
		_sm_val.text = "%.2f" % Controls.stick_smoothing
	Controls.save_bindings()


func _build_flight_preset_strip() -> void:
	if rates == null:
		return
	var strip := VBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	strip.add_child(MenuUI.section("ПРЕСЕТ ПОЛЬОТУ", "РЕЖИМ"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)

	for p in QuadSettings.FLIGHT_PRESETS:
		var id := str(p["id"])
		var btn := Button.new()
		btn.text = MenuUI.translate_text(str(p["name"]))
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(0, 34)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(_on_flight_preset_pressed.bind(id))
		grid.add_child(btn)
		_preset_buttons[id] = btn
	strip.add_child(grid)

	_preset_desc = Label.new()
	_preset_desc.add_theme_font_size_override("font_size", 12)
	_preset_desc.add_theme_color_override("font_color", MenuUI.FPV_MUTED)
	_preset_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preset_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(_preset_desc)

	rates.add_child(strip)
	rates.move_child(strip, 1)


func _on_flight_preset_pressed(id: String) -> void:
	QuadSettings.apply_flight_preset(id)
	update_RatesGUI()
	save_quad_settings()


func _refresh_preset_buttons() -> void:
	for id in _preset_buttons.keys():
		var btn: Button = _preset_buttons[id]
		btn.set_pressed_no_signal(id == QuadSettings.flight_preset)
	if _preset_desc == null:
		return
	var idx := QuadSettings.flight_preset_index()
	if idx >= 0:
		var p: Dictionary = QuadSettings.FLIGHT_PRESETS[idx]
		var preset_name := MenuUI.translate_text(str(p["name"]))
		var preset_desc := MenuUI.translate_text(str(p["desc"]))
		_preset_desc.text = _ui_text(
			"%s: %s (нахил %d°, ліміт %.1f рад/с)",
			"%s: %s (bank %d°, rate limit %.1f rad/s)") % [
				preset_name, preset_desc, int(p["bank"]), float(p["rate_limit"])]
	else:
		_preset_desc.text = _ui_text("ІНДИВІДУАЛЬНИЙ ПРОФІЛЬ: ручне налаштування рейтів та експоненти",
			"CUSTOM PROFILE: adjust rates and expo manually")


func _input(event: InputEvent) -> void:
	if event.is_action("ui_cancel") and event.is_pressed() and not event.is_echo() and visible:
		accept_event()
		_on_back_pressed()


func show_menu(b: bool) -> void:
	visible = b
	if visible:
		_refresh_language_ui()
		_refresh_summary_card()
		back.grab_focus()


func _refresh_language_ui() -> void:
	if _header_left != null:
		_header_left.text = _ui_text("НАЛАШТУВАННЯ ПОЛЬОТУ · FPV", "FLIGHT SETTINGS · FPV")
	if _header_right != null:
		_header_right.text = _ui_text("КОНФІГУРАЦІЯ ПОЛЬОТНОГО КОНТРОЛЕРА", "FLIGHT CONTROLLER CONFIGURATION")
	if _title_label != null:
		_title_label.text = _ui_text("НАЛАШТУВАННЯ БОРТУ ТА ПРОФІЛЮ РЕЙТІВ", "AIRCRAFT & RATE PROFILE")
	if _rates_title != null:
		_rates_title.text = _ui_text("[ ПРОФІЛЬ КУТОВИХ ШВИДКОСТЕЙ (RATES / EXPO) ]", "[ ANGULAR RATE PROFILE (RATES / EXPO) ]")
	reset_quad.text = _ui_text("⟲  СКИНУТИ ПАРАМЕТРИ БОРТУ", "⟲  RESET AIRCRAFT SETTINGS")
	reset_rates.text = _ui_text("⟲  СКИНУТИ РЕЙТИ", "⟲  RESET RATES")
	back.text = _ui_text("←  НАЗАД ДО ПАУЗИ", "←  BACK TO PAUSE")
	MenuUI.localize_tree(self)
	update_QuadGUI()
	update_RatesGUI()


func update_QuadGUI() -> void:
	_syncing_ui = true
	angle_slider.set_value_no_signal(QuadSettings.angle)
	angle_text.text = "%d°" % [angle_slider.value]
	var dry_g := QuadSettings.dry_weight * 1000.0
	weight_slider.max_value = maxf(1500.0, ceil(dry_g * 1.4 / 500.0) * 500.0)
	weight_slider.step = 100.0 if weight_slider.max_value > 4000.0 else 10.0
	weight_slider.set_value_no_signal(clampf(dry_g, weight_slider.min_value, weight_slider.max_value))
	weight_text.text = "%d %s" % [weight_slider.value, _ui_text("г", "g")]
	var batt_g := QuadSettings.battery_weight * 1000.0
	batt_slider.max_value = maxf(1000.0, ceil(batt_g * 1.4 / 250.0) * 250.0)
	batt_slider.step = 50.0 if batt_slider.max_value > 2500.0 else 10.0
	batt_slider.set_value_no_signal(clampf(batt_g, batt_slider.min_value, batt_slider.max_value))
	batt_text.text = "%d %s" % [batt_slider.value, _ui_text("г", "g")]
	_syncing_ui = false
	_refresh_summary_card()
	_sync_stick_tuning_ui()


func update_RatesGUI() -> void:
	_syncing_ui = true
	# Ranges must match the values QuadSettings persists, otherwise merely
	# opening this menu could clamp a saved rate and fire a change callback.
	for sl in [pitch_slider, roll_slider, yaw_slider]:
		sl.min_value = 90.0
		sl.max_value = 1800.0
		sl.step = 1.0
	for sl in [pitch_expo_slider, roll_expo_slider, yaw_expo_slider]:
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.01
	pitch_slider.set_value_no_signal(clampi(QuadSettings.rate_pitch, 90, 1800))
	pitch_text.text = "%d %s" % [pitch_slider.value, _ui_text("град/с", "deg/s")]
	pitch_expo_slider.set_value_no_signal(clampf(QuadSettings.expo_pitch, 0.0, 1.0))
	pitch_expo_text.text = "%s %3.2f" % [_ui_text("Експо", "Expo"), pitch_expo_slider.value]
	roll_slider.set_value_no_signal(clampi(QuadSettings.rate_roll, 90, 1800))
	roll_text.text = "%d %s" % [roll_slider.value, _ui_text("град/с", "deg/s")]
	roll_expo_slider.set_value_no_signal(clampf(QuadSettings.expo_roll, 0.0, 1.0))
	roll_expo_text.text = "%s %3.2f" % [_ui_text("Експо", "Expo"), roll_expo_slider.value]
	yaw_slider.set_value_no_signal(clampi(QuadSettings.rate_yaw, 90, 1800))
	yaw_text.text = "%d %s" % [yaw_slider.value, _ui_text("град/с", "deg/s")]
	yaw_expo_slider.set_value_no_signal(clampf(QuadSettings.expo_yaw, 0.0, 1.0))
	yaw_expo_text.text = "%s %3.2f" % [_ui_text("Експо", "Expo"), yaw_expo_slider.value]
	_syncing_ui = false
	_refresh_preset_buttons()


func save_quad_settings() -> void:
	QuadSettings.save_quad_settings()
	_refresh_summary_card()


func _on_angle_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.angle = int(value)
	angle_text.text = "%d°" % [angle_slider.value]
	save_quad_settings()


func _on_weight_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.dry_weight = value / 1000.0
	weight_text.text = "%d г" % [weight_slider.value]
	save_quad_settings()


func _on_batt_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.battery_weight = value / 1000.0
	batt_text.text = "%d г" % [batt_slider.value]
	save_quad_settings()


func _mark_custom_rates() -> void:
	QuadSettings.flight_preset = "custom"
	QuadSettings.custom_rates = true
	GameSettings.clear_mobile_rate_source()
	_refresh_preset_buttons()


func _on_pitch_rate_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.rate_pitch = int(value)
	pitch_text.text = "%d град/с" % [pitch_slider.value]
	rate_graph.set_rates(Vector3(value, roll_slider.value, yaw_slider.value),
			Vector3(pitch_expo_slider.value, roll_expo_slider.value, yaw_expo_slider.value))
	_mark_custom_rates()
	save_quad_settings()


func _on_pitch_expo_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.expo_pitch = value
	pitch_expo_text.text = "Експо %3.2f" % [pitch_expo_slider.value]
	rate_graph.set_rates(Vector3(pitch_slider.value, roll_slider.value, yaw_slider.value),
			Vector3(value, roll_expo_slider.value, yaw_expo_slider.value))
	_mark_custom_rates()
	save_quad_settings()


func _on_roll_rate_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.rate_roll = int(value)
	roll_text.text = "%d град/с" % [roll_slider.value]
	rate_graph.set_rates(Vector3(pitch_slider.value, value, yaw_slider.value),
			Vector3(pitch_expo_slider.value, roll_expo_slider.value, yaw_expo_slider.value))
	_mark_custom_rates()
	save_quad_settings()


func _on_roll_expo_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.expo_roll = value
	roll_expo_text.text = "Експо %3.2f" % [roll_expo_slider.value]
	rate_graph.set_rates(Vector3(pitch_slider.value, roll_slider.value, yaw_slider.value),
			Vector3(pitch_expo_slider.value, value, yaw_expo_slider.value))
	_mark_custom_rates()
	save_quad_settings()


func _on_yaw_rate_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.rate_yaw = int(value)
	yaw_text.text = "%d град/с" % [yaw_slider.value]
	rate_graph.set_rates(Vector3(pitch_slider.value, roll_slider.value, value),
			Vector3(pitch_expo_slider.value, roll_expo_slider.value, yaw_expo_slider.value))
	_mark_custom_rates()
	save_quad_settings()


func _on_yaw_expo_changed(value: float) -> void:
	if _syncing_ui:
		return
	QuadSettings.expo_yaw = value
	yaw_expo_text.text = "Експо %3.2f" % [yaw_expo_slider.value]
	rate_graph.set_rates(Vector3(pitch_slider.value, roll_slider.value, yaw_slider.value),
			Vector3(pitch_expo_slider.value, roll_expo_slider.value, value))
	_mark_custom_rates()
	save_quad_settings()


func _on_reset_quad_pressed() -> void:
	QuadSettings.reset_quad()
	update_QuadGUI()
	save_quad_settings()


func _on_reset_rates_pressed() -> void:
	# Reset is the only place that clears the pilot's custom-rate flag.  Apply
	# the active airframe's factory rates so the button agrees with what a drone
	# change would do; fall back to the generic reset when no rate is catalogued.
	QuadSettings.custom_rates = false
	GameSettings.clear_mobile_rate_source()
	var p := DroneCatalog.preset(Global.drone_preset)
	if not p.is_empty() and p.has("rate"):
		DroneCatalog.apply(Global.drone_preset)
	else:
		QuadSettings.reset_rates()
	update_RatesGUI()
	rate_graph.set_rates(Vector3(pitch_slider.value, roll_slider.value, yaw_slider.value),
			Vector3(pitch_expo_slider.value, roll_expo_slider.value, yaw_expo_slider.value))
	save_quad_settings()


func _on_back_pressed() -> void:
	# The pause menu hosts this scene and listens to `closed`.  Opened as a
	# standalone screen from the mobile menu there is no listener, so return
	# to the phone shell instead of leaving an empty hidden screen.
	if get_signal_connection_list("closed").is_empty():
		if OS.has_feature("mobile"):
			get_tree().change_scene_to_file("res://GUI/mobile/MobileMenu.tscn")
			return
		get_tree().change_scene_to_file("res://GUI/MainMenu.tscn")
		return
	show_menu(false)
	emit_signal("closed")
