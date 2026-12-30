class_name WorkshopTuningEditor
extends VBoxContainer

## Workshop Pro inspector tab:
##  1) Functional Hardware Engineering (Stock vs Custom physics, Motors, Props,
##     Battery LiPo/Li-Ion, VTX/Link with live TWR / Mass / Flight Time / CoG deltas)
##  2) Betaflight 4.5 PID & Rates Lab (4 curated presets, Roll/Pitch/Yaw P/I/D,
##     TPA, D-Min, Anti-Gravity, Feedforward, Horizon, Actual/BF/Quick Rates,
##     and compact CRC-validated "BF1-..." code copy/import).

signal status_message(text: String, color: Color)
signal hardware_preview(spec: Dictionary, category: String)
signal readout_changed(text: String)

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const EngineeringSpec = preload("res://workshop/scripts/drone_engineering_spec.gd")
const BetaflightTuning = preload("res://workshop/scripts/betaflight_tuning.gd")

var _preset_idx: int = 11
var _eng_spec: Dictionary = {}
var _bf_profile: Dictionary = {}
var _subtab: String = "hardware" # "hardware" | "betaflight"

var _subtab_btns: Dictionary = {}
var _body_box: VBoxContainer = null
var _code_edit: LineEdit = null
var _preset_buttons: Dictionary = {}
var _bf_summary: Label
var _mounted_preview := true
var _dragging_slider := false
var _pending_save := false


func setup(preset_index: int, mounted_preview := true) -> void:
	_preset_idx = preset_index
	_mounted_preview = mounted_preview
	_eng_spec = EngineeringSpec.get_spec(preset_index)
	_bf_profile = BetaflightTuning.get_profile(preset_index)
	_build_ui()


func _build_ui() -> void:
	for ch in get_children():
		ch.hide()
		ch.queue_free()
	_preset_buttons.clear()
	_code_edit = null
	_bf_summary = null
	add_theme_constant_override("separation", ThemeTokens.gap(8))

	var en := ThemeTokens.is_en()
	var title := ThemeTokens.make_label(
			"WORKSHOP PRO · TUNING" if en else "WORKSHOP PRO · ТЮНІНГ",
			ThemeTokens.fs(17), ThemeTokens.text_primary(), "display")
	add_child(title)

	var sub := ThemeTokens.make_label(
			"Real hardware engineering & Betaflight 4.5 PID Lab." if en \
					else "Функціональне залізо дрона та лабораторія Betaflight 4.5.",
			ThemeTokens.fs(12), ThemeTokens.text_secondary(), "ui")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(sub)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", ThemeTokens.gap(6))
	add_child(tabs)
	_subtab_btns.clear()
	for entry in [
		{"id": "hardware", "ua": "ЗАЛІЗО (ТТХ)", "en": "HARDWARE"},
		{"id": "betaflight", "ua": "BETAFLIGHT 4.5", "en": "BETAFLIGHT 4.5"},
	]:
		var tid := str(entry["id"])
		var b := Button.new()
		b.text = str(entry["en" if en else "ua"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(36))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(12))
		ThemeTokens.apply_button(b, "selected" if tid == _subtab else "default", 8, 8, 4)
		b.pressed.connect(func():
			_subtab = tid
			_build_ui()
		)
		tabs.add_child(b)
		_subtab_btns[tid] = b

	_body_box = VBoxContainer.new()
	_body_box.add_theme_constant_override("separation", ThemeTokens.gap(8))
	add_child(_body_box)

	if _subtab == "hardware":
		if not _mounted_preview:
			var info := ThemeTokens.make_label(ThemeTokens.tx(
					"Для цієї рами доступний розрахунок ТТХ. Для 3D-перегляду деталей виберіть сумісний коптер.",
					"Performance estimates only for this frame. Select a compatible multicopter to preview parts in 3D."),
					ThemeTokens.fs(12), ThemeTokens.warning(), "ui")
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_body_box.add_child(info)
		_build_hardware_section()
		_update_hardware_readout()
	else:
		_build_betaflight_section()
		_update_bf_readout()


func _build_hardware_section() -> void:
	var en := ThemeTokens.is_en()
	var custom_on := bool(_eng_spec.get("enabled", false))

	# Stock vs Custom mode switch
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_body_box.add_child(mode_row)

	var stock_btn := Button.new()
	stock_btn.text = "STOCK (FAIR)" if en else "СТОК (БАЛАНС)"
	stock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(36))
	stock_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(12))
	ThemeTokens.apply_button(stock_btn, "selected" if not custom_on else "ghost", 8, 8, 4)
	stock_btn.pressed.connect(func():
		_eng_spec["enabled"] = false
		_persist_engineering()
		_build_ui()
	)
	mode_row.add_child(stock_btn)

	var custom_btn := Button.new()
	custom_btn.text = "CUSTOM BUILD" if en else "КАСТОМНЕ ЗАЛІЗО"
	custom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(36))
	custom_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(12))
	ThemeTokens.apply_button(custom_btn, "primary" if custom_on else "ghost", 8, 8, 4)
	custom_btn.pressed.connect(func():
		_eng_spec["enabled"] = true
		_persist_engineering()
		_build_ui()
	)
	mode_row.add_child(custom_btn)

	# Live telemetry comparison vs Stock
	var stock_m := EngineeringSpec.compute_metrics(_preset_idx, EngineeringSpec.make_default_spec())
	var cur_m := EngineeringSpec.compute_metrics(_preset_idx, _eng_spec)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.13, 0.92)
	sb.border_color = ThemeTokens.accent() if custom_on else Color(0.24, 0.28, 0.34, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)
	_body_box.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	cv.add_child(ThemeTokens.make_section_header(
			"LIVE ENGINEERING TELEMETRY" if en else "РОЗРАХУНОК ФІЗИКИ ПОЛЬОТУ"))
	_add_delta_row(cv, "Total Mass" if en else "Повна маса",
			"%.0f g" % float(cur_m["total_g"]),
			float(cur_m["total_g"]) - float(stock_m["total_g"]), "g", true)
	_add_delta_row(cv, "Thrust / Weight (TWR)" if en else "Тягоозброєність (TWR)",
			"%.2f : 1" % float(cur_m["twr"]),
			float(cur_m["twr"]) - float(stock_m["twr"]), "", false)
	_add_delta_row(cv, "Hover Throttle" if en else "Газ зависання",
			"%.0f%%" % float(cur_m["hover_pct"]),
			float(cur_m["hover_pct"]) - float(stock_m["hover_pct"]), "%", true)
	_add_delta_row(cv, "Est. Flight Time" if en else "Час польоту",
			"%.1f %s" % [float(cur_m["flight_time_min"]), "min" if en else "хв"],
			float(cur_m["flight_time_min"]) - float(stock_m["flight_time_min"]), "m", false)
	_add_delta_row(cv, "Top Speed" if en else "Макс. швидкість",
			"%.0f %s" % [float(cur_m["top_speed_kmh"]), "km/h" if en else "км/год"],
			float(cur_m["top_speed_kmh"]) - float(stock_m["top_speed_kmh"]), "", false)
	_add_delta_row(cv, "Link Range" if en else "Дальність зв'язку",
			("FIBER 2.5 km" if bool(cur_m["ew_immune"]) else "%.0f m" % float(cur_m["vtx_range_m"])),
			float(cur_m["vtx_range_m"]) - float(stock_m["vtx_range_m"]), "m", false)

	# Component tier selectors
	_add_tier_selector("motors", "MOTORS (KV / TORQUE)" if en else "МОТОРИ (KV / МОМЕНТ)", EngineeringSpec.MOTOR_TIERS)
	_add_tier_selector("props", "PROPELLERS (BLADES / GRIP)" if en else "ПРОПЕЛЕРИ (ЛОПАТІ / ХВАТ)", EngineeringSpec.PROP_TIERS)
	_add_tier_selector("battery", "BATTERY PACK (LiPo / Li-Ion)" if en else "АКУМУЛЯТОР (LiPo / Li-Ion)", EngineeringSpec.BATTERY_TIERS)
	_add_tier_selector("vtx_link", "VIDEO / LINK MODULE" if en else "ВІДЕО / ЗВ'ЯЗОК / РЕБ", EngineeringSpec.VTX_TIERS)

	var reset_btn := Button.new()
	reset_btn.text = "RESET HARDWARE TO STOCK" if en else "СКИНУТИ ЗАЛІЗО НА СТОК"
	reset_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(36))
	reset_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(12))
	ThemeTokens.apply_button(reset_btn, "ghost", 8, 10, 4)
	reset_btn.pressed.connect(func():
		_eng_spec = EngineeringSpec.make_default_spec()
		_persist_engineering()
		_build_ui()
	)
	_body_box.add_child(reset_btn)


func _add_tier_selector(slot_key: String, title_txt: String, table: Array[Dictionary]) -> void:
	var en := ThemeTokens.is_en()
	_body_box.add_child(ThemeTokens.make_section_header(title_txt))
	var current_id := str(_eng_spec.get(slot_key, "stock")) if _eng_spec.enabled else "stock"
	var active_desc := ""
	for row in table:
		var tid := str(row["id"])
		var is_sel := tid == current_id
		if is_sel:
			active_desc = str(row["desc_en" if en else "desc_ua"])
		var b := Button.new()
		b.name = slot_key + "_" + tid
		b.text = ("✓  " if is_sel else "") + str(row["en" if en else "ua"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(34))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(12))
		ThemeTokens.apply_button(b, "selected" if is_sel else "default", 7, 10, 4)
		b.pressed.connect(func():
			_eng_spec["enabled"] = true
			_eng_spec[slot_key] = tid
			_persist_engineering(slot_key, str(row["en" if en else "ua"]))
			_build_ui()
		)
		_body_box.add_child(b)
	if not active_desc.is_empty():
		var dl := ThemeTokens.make_label(active_desc, ThemeTokens.fs(11), ThemeTokens.text_muted(), "ui")
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(dl)


func _add_delta_row(parent: VBoxContainer, label_txt: String, val_txt: String,
		delta: float, unit: String, lower_is_better: bool) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := ThemeTokens.make_label(label_txt, ThemeTokens.fs(12), ThemeTokens.text_secondary(), "ui")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var v := ThemeTokens.make_label(val_txt, ThemeTokens.fs(12), ThemeTokens.text_primary(), "mono")
	row.add_child(v)
	if absf(delta) >= 0.05:
		var improved := (delta < 0.0) if lower_is_better else (delta > 0.0)
		var sign_s := "+" if delta > 0.0 else ""
		var d_str := " (%s%.1f%s)" % [sign_s, delta, unit] if absf(delta) < 10.0 else " (%s%.0f%s)" % [sign_s, delta, unit]
		var dl := ThemeTokens.make_label(d_str, ThemeTokens.fs(11),
				ThemeTokens.success() if improved else ThemeTokens.warning(), "mono")
		row.add_child(dl)


func _update_hardware_readout() -> void:
	var metrics := EngineeringSpec.compute_metrics(_preset_idx, _eng_spec)
	var label := "CUSTOM" if _eng_spec.enabled else "STOCK"
	readout_changed.emit("%s  ·  %.0f g  ·  TWR %.2f  ·  %.1f %s" % [
		label, metrics.total_g, metrics.twr, metrics.flight_time_min, "min" if ThemeTokens.is_en() else "хв"])


func _persist_engineering(slot: String = "", title: String = "") -> void:
	var en := ThemeTokens.is_en()
	var category := slot
	if slot == "props":
		category = "propellers"
	elif slot == "vtx_link":
		category = "camera" if _eng_spec.vtx_link == "thermal_flir" else "antenna"
	hardware_preview.emit(_eng_spec, category)
	var err := EngineeringSpec.save_spec(_preset_idx, _eng_spec)
	if err == ERR_UNAUTHORIZED:
		FullVersion.show_offer()
		status_message.emit(
				"Full Version required to save custom hardware" if en \
						else "Збереження кастомного заліза доступне в Повній версії",
				ThemeTokens.warning())
		return
	if err != OK:
		status_message.emit("Preview only · save failed" if en else "Лише перегляд · помилка збереження", ThemeTokens.error())
		return
	if title.is_empty():
		title = "CUSTOM" if _eng_spec.enabled else "STOCK"
	status_message.emit(
			title + (" · Saved" if en else " · Збережено"),
			ThemeTokens.success())


func _build_betaflight_section() -> void:
	var en := ThemeTokens.is_en()

	# 4 curated Betaflight 4.5 presets
	_body_box.add_child(ThemeTokens.make_section_header(
			"BETAFLIGHT 4.5 PRESETS" if en else "ПРЕСЕТИ BETAFLIGHT 4.5"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_body_box.add_child(grid)
	var active_pid := str(_bf_profile.get("preset_id", "default"))
	for row in BetaflightTuning.PRESETS:
		var pid := str(row["id"])
		var b := Button.new()
		b.name = "Preset_" + pid
		_preset_buttons[pid] = b
		b.text = str(row["en" if en else "ua"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(34))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(12))
		ThemeTokens.apply_button(b, "selected" if pid == active_pid else "default", 7, 8, 4)
		b.pressed.connect(func():
			_bf_profile = BetaflightTuning.get_preset_profile(pid)
			_persist_betaflight()
			_build_ui()
		)
		grid.add_child(b)
	_bf_summary = ThemeTokens.make_label("", ThemeTokens.fs(12), ThemeTokens.accent(), "mono")
	_bf_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(_bf_summary)

	# Rate Curve Model selector
	_body_box.add_child(ThemeTokens.make_section_header(
			"RATE MODEL (ACTUAL / BF / QUICK)" if en else "МОДЕЛЬ РЕЙТІВ (ACTUAL / BF / QUICK)"))
	var rt_row := HBoxContainer.new()
	rt_row.add_theme_constant_override("separation", 6)
	_body_box.add_child(rt_row)
	var cur_rt := int(_bf_profile.get("rate_type", 0))
	for rt_entry in [[0, "ACTUAL"], [1, "BETAFLIGHT"], [2, "QUICK"]]:
		var idx: int = int(rt_entry[0])
		var rb := Button.new()
		rb.text = str(rt_entry[1])
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(32))
		rb.add_theme_font_size_override("font_size", ThemeTokens.fs(11))
		ThemeTokens.apply_button(rb, "selected" if idx == cur_rt else "ghost", 7, 6, 4)
		rb.pressed.connect(func():
			_bf_profile["rate_type"] = idx
			_bf_profile["preset_id"] = "custom"
			_persist_betaflight()
			_build_ui()
		)
		rt_row.add_child(rb)

	# Core PID Sliders
	_body_box.add_child(ThemeTokens.make_section_header("PID GAINS (ROLL / PITCH / YAW)"))
	var pr: Array = _bf_profile["pid_roll"]
	var pp: Array = _bf_profile["pid_pitch"]
	var py: Array = _bf_profile["pid_yaw"]
	_add_bf_slider("Roll P", float(pr[0]), 20.0, 160.0, 1.0, "%.0f", func(v: float): _set_pid("pid_roll", 0, v))
	_add_bf_slider("Roll I", float(pr[1]), 5.0, 120.0, 1.0, "%.0f", func(v: float): _set_pid("pid_roll", 1, v))
	_add_bf_slider("Roll D", float(pr[2]), 10.0, 110.0, 1.0, "%.0f", func(v: float): _set_pid("pid_roll", 2, v))
	_add_bf_slider("Pitch P", float(pp[0]), 20.0, 160.0, 1.0, "%.0f", func(v: float): _set_pid("pid_pitch", 0, v))
	_add_bf_slider("Pitch I", float(pp[1]), 5.0, 120.0, 1.0, "%.0f", func(v: float): _set_pid("pid_pitch", 1, v))
	_add_bf_slider("Pitch D", float(pp[2]), 10.0, 110.0, 1.0, "%.0f", func(v: float): _set_pid("pid_pitch", 2, v))
	_add_bf_slider("Yaw P", float(py[0]), 20.0, 160.0, 1.0, "%.0f", func(v: float): _set_pid("pid_yaw", 0, v))
	_add_bf_slider("Yaw I", float(py[1]), 10.0, 160.0, 1.0, "%.0f", func(v: float): _set_pid("pid_yaw", 1, v))
	_add_bf_slider("Yaw D", float(py[2]), 5.0, 100.0, 1.0, "%.0f", func(v: float): _set_pid("pid_yaw", 2, v))

	# Betaflight 4.5 Extras
	_body_box.add_child(ThemeTokens.make_section_header("TPA · D-MIN · ANTI-GRAVITY · FF"))
	_add_bf_slider("TPA Breakpoint", float(_bf_profile["tpa_breakpoint"]), 0.40, 0.95, 0.01, "%.2f", func(v: float): _set_bf_scalar("tpa_breakpoint", v))
	_add_bf_slider("TPA Rate", float(_bf_profile["tpa_rate"]), 0.0, 0.85, 0.01, "%.2f", func(v: float): _set_bf_scalar("tpa_rate", v))
	_add_bf_slider("D-Min Ratio", float(_bf_profile["d_min_ratio"]), 0.15, 1.0, 0.01, "%.2f", func(v: float): _set_bf_scalar("d_min_ratio", v))
	_add_bf_slider("Anti-Gravity", float(_bf_profile["anti_gravity_gain"]), 0.0, 5.0, 0.1, "%.1f", func(v: float): _set_bf_scalar("anti_gravity_gain", v))
	_add_bf_slider("Feedforward", float(_bf_profile["ff_gain"]) * 1000.0, 0.0, 25.0, 0.5, "%.1f", func(v: float): _set_bf_scalar("ff_gain", v / 1000.0))
	_add_bf_slider("Horizon Bank", float(_bf_profile["horizon_bank_deg"]), 25.0, 75.0, 1.0, "%.0f°", func(v: float): _set_bf_scalar("horizon_bank_deg", v))

	# Shareable BF1-... tuning code
	_body_box.add_child(ThemeTokens.make_section_header(
			"TUNE CODE (BF1-...)" if en else "КОД НАЛАШТУВАНЬ (BF1-...)"))
	_code_edit = LineEdit.new()
	_code_edit.text = BetaflightTuning.encode_code(_bf_profile)
	_code_edit.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(34))
	_body_box.add_child(_code_edit)

	var code_btns := HBoxContainer.new()
	code_btns.add_theme_constant_override("separation", 6)
	_body_box.add_child(code_btns)

	var copy_btn := Button.new()
	copy_btn.text = "COPY CODE" if en else "КОПІЮВАТИ"
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(34))
	ThemeTokens.apply_button(copy_btn, "default", 7, 8, 4)
	copy_btn.pressed.connect(func():
		var c := BetaflightTuning.encode_code(_bf_profile)
		_code_edit.text = c
		DisplayServer.clipboard_set(c)
		status_message.emit("BF1 code copied" if en else "Код BF1 скопійовано", ThemeTokens.accent())
	)
	code_btns.add_child(copy_btn)

	var imp_btn := Button.new()
	imp_btn.text = "IMPORT" if en else "ІМПОРТ"
	imp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imp_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(34))
	ThemeTokens.apply_button(imp_btn, "selected", 7, 8, 4)
	imp_btn.pressed.connect(func():
		var res := BetaflightTuning.decode_code(_code_edit.text)
		if bool(res.get("ok", false)):
			_bf_profile = res["profile"] as Dictionary
			var saved := _persist_betaflight()
			_build_ui()
			if saved:
				status_message.emit("BF1 tune imported!" if en else "Тюнінг BF1 імпортовано!", ThemeTokens.success())
		else:
			status_message.emit("Invalid BF1 code" if en else "Невірний код BF1", ThemeTokens.error())
	)
	code_btns.add_child(imp_btn)

	var rst_btn := Button.new()
	rst_btn.text = "RESET PID TO DEFAULT" if en else "СКИНУТИ PID ЗА ЗАМОВЧ."
	rst_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(34))
	ThemeTokens.apply_button(rst_btn, "ghost", 7, 8, 4)
	rst_btn.pressed.connect(func():
		if BetaflightTuning.reset_profile(_preset_idx) != OK:
			status_message.emit("Reset failed" if en else "Помилка скидання", ThemeTokens.error())
			return
		_bf_profile = BetaflightTuning.make_default_profile()
		BetaflightTuning.sync_rates_to_quad_settings(_bf_profile)
		_build_ui()
		status_message.emit("PID profile reset" if en else "PID профіль скинуто", ThemeTokens.text_secondary())
	)
	_body_box.add_child(rst_btn)


func _add_bf_slider(label_txt: String, cur_val: float, min_v: float, max_v: float,
		step_v: float, fmt: String, on_change: Callable) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_body_box.add_child(box)
	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var l := ThemeTokens.make_label(label_txt, ThemeTokens.fs(12), ThemeTokens.text_secondary(), "ui")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(l)
	var vl := ThemeTokens.make_label(fmt % cur_val, ThemeTokens.fs(12), ThemeTokens.accent(), "mono")
	hdr.add_child(vl)
	var sl := HSlider.new()
	sl.custom_minimum_size.y = ThemeTokens.btn_h(32)
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = cur_val
	sl.drag_started.connect(func(): _dragging_slider = true)
	sl.drag_ended.connect(func(_changed: bool): _flush_slider())
	sl.value_changed.connect(func(nv: float):
		vl.text = fmt % nv
		on_change.call(nv)
		readout_changed.emit("BF 4.5  ·  %s  %s" % [label_txt, vl.text])
	)
	box.add_child(sl)


func _set_pid(key: String, axis_idx: int, val: float) -> void:
	var arr: Array = (_bf_profile.get(key, [75.0, 30.0, 45.0]) as Array).duplicate()
	arr[axis_idx] = val
	_bf_profile[key] = arr
	_bf_profile["preset_id"] = "custom"
	_persist_betaflight()


func _set_bf_scalar(key: String, val: float) -> void:
	_bf_profile[key] = val
	_bf_profile["preset_id"] = "custom"
	_persist_betaflight()


func _update_bf_readout() -> void:
	var en := ThemeTokens.is_en()
	var profile_name := str(_bf_profile.preset_id).to_upper()
	for row in BetaflightTuning.PRESETS:
		if row.id == _bf_profile.preset_id:
			profile_name = str(row["en" if en else "ua"])
	var model: String = ["ACTUAL", "BETAFLIGHT", "QUICK"][int(_bf_profile.rate_type)]
	var rates: Array = _bf_profile.rates
	_bf_summary.text = "%s · %s\nRoll / Pitch / Yaw   %.0f / %.0f / %.0f °/s" % [
		profile_name, model, rates[0], rates[1], rates[2]]
	readout_changed.emit("%s  ·  %s  ·  %.0f °/s" % [profile_name, model, rates[0]])


func _exit_tree() -> void:
	_flush_slider()


func _flush_slider() -> void:
	_dragging_slider = false
	if _pending_save:
		_save_betaflight()


func _persist_betaflight() -> bool:
	if _bf_profile.preset_id == "custom" and not _preset_buttons.is_empty():
		for button in _preset_buttons.values():
			ThemeTokens.apply_button(button, "default", 7, 8, 4)
		_preset_buttons.clear()
	_update_bf_readout()
	if _code_edit != null and is_instance_valid(_code_edit):
		_code_edit.text = BetaflightTuning.encode_code(_bf_profile)
	# Keep touch feedback live without rewriting two files for every drag event.
	if _dragging_slider:
		_pending_save = true
		return true
	return _save_betaflight()


func _save_betaflight() -> bool:
	_pending_save = false
	if BetaflightTuning.save_profile(_preset_idx, _bf_profile) != OK:
		status_message.emit(ThemeTokens.tx("Помилка збереження PID", "PID save failed"), ThemeTokens.error())
		return false
	BetaflightTuning.sync_rates_to_quad_settings(_bf_profile)
	return true
