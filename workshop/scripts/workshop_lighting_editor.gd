class_name WorkshopLightingEditor
extends VBoxContainer

## 6-Zone, 7-Mode Emission LED Editor Widget for DRONE WORKSHOP (Section 17).
## Controls:
##   - Master LED power ON/OFF + quick NIGHT/STUDIO preview toggle
##   - 7 smooth GPU emission modes (Static, Breathing, Pulse, Wave, Rainbow, Alternating, Two Colors)
##   - Brightness & Animation Speed sliders (safely clamped against harsh strobe)
##   - Sync All Zones & Front/Rear Split toggles
##   - Per-zone enable toggles & independent color pickers for all 6 zones:
##     Front LEDs, Rear LEDs, Arms LEDs, Motor LEDs, Underglow, Status LEDs.

signal lighting_changed(led_dict: Dictionary, commit_history: bool)
signal env_night_toggle_requested()
signal lighting_reset_requested()

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")

const LED_SWATCHES: Array[String] = [
	"#FFE100", "#00E5FF", "#FF2E91", "#42F568",
	"#FF671D", "#983DFF", "#168AFF", "#F5F7F8",
	"#B7FF21", "#D92332", "#FFCA28", "#79A58A",
]

var _led: Dictionary = {}
var _is_night_env: bool = false
var _selected_zone: String = "arms"


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)


func set_state(led_dict: Dictionary, is_night_env: bool) -> void:
	_led = LEDController.sanitize_led_config(led_dict)
	_is_night_env = is_night_env
	_rebuild()


func _emit_led(commit_hist: bool = true) -> void:
	_led["customized"] = true
	lighting_changed.emit(_led.duplicate(true), commit_hist)


func _rebuild() -> void:
	for ch in get_children():
		ch.queue_free()

	var en := ThemeTokens.is_en()
	var is_custom := bool(_led.get("customized", false))
	var master_on := bool(_led.get("enabled", true)) and is_custom

	# Top action bar: Master LED Power + NIGHT Preview Toggle
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	add_child(top_row)

	var pwr_btn := Button.new()
	pwr_btn.name = "LEDMasterToggleBtn"
	pwr_btn.text = ThemeTokens.tx("☼ LED: УВІМК", "☼ LEDs: ON") if master_on \
			else ThemeTokens.tx("☼ Увімкнути LED", "☼ Enable LEDs")
	pwr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pwr_btn.custom_minimum_size = Vector2(0, 34)
	pwr_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(pwr_btn, "primary" if master_on else "default", 7, 10, 4)
	pwr_btn.pressed.connect(func():
		if not is_custom:
			_led["customized"] = true
			_led["enabled"] = true
		else:
			_led["enabled"] = not bool(_led["enabled"])
		_emit_led(true)
		_rebuild()
	)
	top_row.add_child(pwr_btn)

	var night_btn := Button.new()
	night_btn.name = "LEDNightEnvBtn"
	night_btn.text = ThemeTokens.tx("☀ Студія", "☀ Studio") if _is_night_env \
			else ThemeTokens.tx("☾ Ніч", "☾ Night")
	night_btn.custom_minimum_size = Vector2(92, 34)
	night_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(night_btn, "selected" if _is_night_env else "ghost", 7, 8, 4)
	night_btn.pressed.connect(func(): env_night_toggle_requested.emit())
	top_row.add_child(night_btn)

	var perf_lbl := ThemeTokens.make_label(
		ThemeTokens.tx("⚡ Emission-шейдер без динамічних ламп — 60 FPS на мобільних.", "⚡ Pure GPU emission shader (0 dynamic lights) — 60 FPS mobile-ready."),
		10, ThemeTokens.text_muted(), "ui"
	)
	perf_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(perf_lbl)

	add_child(_make_sep())

	# 7 Animation Modes
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("РЕЖИМ СВІТІННЯ (7)", "ANIMATION MODE (7)")))
	var mode_flow := HFlowContainer.new()
	mode_flow.add_theme_constant_override("h_separation", 4)
	mode_flow.add_theme_constant_override("v_separation", 4)
	add_child(mode_flow)
	var cur_mode := str(_led.get("mode", "static"))
	for mid in LEDController.MODE_ORDER:
		var mb := Button.new()
		mb.name = "LEDMode_" + mid
		mb.text = LEDController.get_mode_label(mid, en)
		mb.custom_minimum_size = Vector2(0, 28)
		mb.add_theme_font_size_override("font_size", 10)
		ThemeTokens.apply_button(mb, "selected" if mid == cur_mode else "ghost", 6, 8, 3)
		mb.pressed.connect(func():
			_led["mode"] = mid
			_led["enabled"] = true
			_emit_led(true)
			_rebuild()
		)
		mode_flow.add_child(mb)

	# Brightness & Speed sliders
	_add_slider_row(
		ThemeTokens.tx("Яскравість (Emission)", "Brightness"),
		0.20, 2.20, 0.05, float(_led.get("brightness", 1.35)),
		func(v: float) -> String: return "%d%%" % int(roundf(v / 2.20 * 100.0)),
		func(v: float, commit: bool):
			_led["brightness"] = v
			_led["enabled"] = true
			_emit_led(commit)
	)
	if cur_mode != "static" and cur_mode != "custom_two":
		_add_slider_row(
			ThemeTokens.tx("Швидкість ефекту", "Effect Speed"),
			0.25, 2.60, 0.05, float(_led.get("speed", 1.0)),
			func(v: float) -> String: return "%.1fx" % v,
			func(v: float, commit: bool):
				_led["speed"] = v
				_led["enabled"] = true
				_emit_led(commit)
		)

	add_child(_make_sep())

	# Sync / Split Controls
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("КОЛЬОРИ ТА СИНХРОНІЗАЦІЯ", "COLORS & ZONE SYNC")))
	var sync_all := bool(_led.get("sync_zones", true))
	var fr_split := bool(_led.get("front_rear_split", false))

	var sync_row := HBoxContainer.new()
	sync_row.add_theme_constant_override("separation", 5)
	add_child(sync_row)

	var sync_btn := Button.new()
	sync_btn.name = "LEDSyncAllBtn"
	sync_btn.text = ThemeTokens.tx("⇄ Синхронно", "⇄ Sync All")
	sync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sync_btn.custom_minimum_size = Vector2(0, 28)
	sync_btn.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(sync_btn, "selected" if (sync_all and not fr_split) else "ghost", 6, 8, 3)
	sync_btn.pressed.connect(func():
		_led["sync_zones"] = true
		_led["front_rear_split"] = false
		_emit_led(true)
		_rebuild()
	)
	sync_row.add_child(sync_btn)

	var fr_btn := Button.new()
	fr_btn.name = "LEDFrontRearBtn"
	fr_btn.text = ThemeTokens.tx("▲▼ Перед / Зад", "▲▼ Front / Rear")
	fr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fr_btn.custom_minimum_size = Vector2(0, 28)
	fr_btn.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(fr_btn, "selected" if fr_split else "ghost", 6, 8, 3)
	fr_btn.pressed.connect(func():
		_led["front_rear_split"] = true
		_led["sync_zones"] = false
		_emit_led(true)
		_rebuild()
	)
	sync_row.add_child(fr_btn)

	var indep_btn := Button.new()
	indep_btn.name = "LEDPerZoneBtn"
	indep_btn.text = ThemeTokens.tx("◈ По зонах", "◈ Per Zone")
	indep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	indep_btn.custom_minimum_size = Vector2(0, 28)
	indep_btn.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(indep_btn, "selected" if (not sync_all and not fr_split) else "ghost", 6, 8, 3)
	indep_btn.pressed.connect(func():
		_led["sync_zones"] = false
		_led["front_rear_split"] = false
		_emit_led(true)
		_rebuild()
	)
	sync_row.add_child(indep_btn)

	if fr_split:
		_add_swatch_row(ThemeTokens.tx("Колір передніх LED", "Front LEDs Color"),
			str(_led.get("front_color", "#00E5FF")),
			func(hx: String):
				_led["front_color"] = hx
				_led["enabled"] = true
				_emit_led(true)
				_rebuild()
		)
		_add_swatch_row(ThemeTokens.tx("Колір задніх LED", "Rear LEDs Color"),
			str(_led.get("rear_color", "#FF2E91")),
			func(hx: String):
				_led["rear_color"] = hx
				_led["enabled"] = true
				_emit_led(true)
				_rebuild()
		)
	elif sync_all:
		_add_swatch_row(ThemeTokens.tx("Основний колір LED", "Primary LED Color"),
			str(_led.get("primary_color", "#FFE100")),
			func(hx: String):
				_led["primary_color"] = hx
				_led["enabled"] = true
				_emit_led(true)
				_rebuild()
		)
		if cur_mode in ["wave", "alternating", "custom_two"]:
			_add_swatch_row(ThemeTokens.tx("Другий колір (для ефекту)", "Secondary Effect Color"),
				str(_led.get("secondary_color", "#00E5FF")),
				func(hx: String):
					_led["secondary_color"] = hx
					_led["enabled"] = true
					_emit_led(true)
					_rebuild()
			)

	add_child(_make_sep())

	# 6 Independent Zones Grid
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("6 ЗОН ПІДСВІЧУВАННЯ", "6 LIGHTING ZONES")))
	var zones_dict: Dictionary = _led.get("zones", {})
	for zid in LEDController.ZONE_ORDER:
		var zc: Dictionary = zones_dict.get(zid, {"enabled": true, "color": "#FFE100"})
		var z_on := bool(zc.get("enabled", true))
		var z_hex := str(zc.get("color", "#FFE100"))

		var zrow := HBoxContainer.new()
		zrow.add_theme_constant_override("separation", 5)
		add_child(zrow)

		var tbtn := Button.new()
		tbtn.name = "LEDZoneToggle_" + zid
		tbtn.text = ("● " if z_on else "○ ") + LEDController.get_zone_label(zid, en)
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tbtn.custom_minimum_size = Vector2(0, 30)
		tbtn.add_theme_font_size_override("font_size", 11)
		ThemeTokens.apply_button(tbtn, "selected" if z_on else "ghost", 6, 8, 3)
		tbtn.pressed.connect(func():
			var nz: Dictionary = (_led["zones"] as Dictionary).duplicate(true)
			var entry: Dictionary = (nz[zid] as Dictionary).duplicate()
			entry["enabled"] = not z_on
			nz[zid] = entry
			_led["zones"] = nz
			_led["enabled"] = true
			_emit_led(true)
			_rebuild()
		)
		zrow.add_child(tbtn)

		if not sync_all and not fr_split:
			var cbtn := Button.new()
			cbtn.name = "LEDZoneColor_" + zid
			cbtn.custom_minimum_size = Vector2(36, 30)
			cbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var zcol := PaletteScript.parse_hex(z_hex, Color("FFE100"))
			var is_sel_z := (_selected_zone == zid)
			cbtn.add_theme_stylebox_override("normal", ThemeTokens.style_panel(zcol, ThemeTokens.accent() if is_sel_z else ThemeTokens.border(), 6, 0, 0, 2 if is_sel_z else 1))
			cbtn.add_theme_stylebox_override("hover", ThemeTokens.style_panel(zcol.lightened(0.08), Color.WHITE, 6, 0, 0, 2))
			cbtn.pressed.connect(func():
				_selected_zone = zid
				_rebuild()
			)
			zrow.add_child(cbtn)

	if not sync_all and not fr_split:
		var sel_zc: Dictionary = zones_dict.get(_selected_zone, {"color": "#FFE100"})
		_add_swatch_row(
			ThemeTokens.tx("Колір зони: %s", "Zone Color: %s") % LEDController.get_zone_label(_selected_zone, en),
			str(sel_zc.get("color", "#FFE100")),
			func(hx: String):
				var nz: Dictionary = (_led["zones"] as Dictionary).duplicate(true)
				var entry: Dictionary = (nz[_selected_zone] as Dictionary).duplicate()
				entry["color"] = hx
				entry["enabled"] = true
				nz[_selected_zone] = entry
				_led["zones"] = nz
				_led["enabled"] = true
				_emit_led(true)
				_rebuild()
		)

	add_child(_make_sep())

	var rst := Button.new()
	rst.name = "ResetLightingBtn"
	rst.text = ThemeTokens.tx("↺  Скинути LED до заводського стану", "↺  Reset LEDs to Factory")
	rst.custom_minimum_size = Vector2(0, 32)
	rst.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(rst, "ghost", 7, 10, 4)
	rst.pressed.connect(func(): lighting_reset_requested.emit())
	add_child(rst)


func _add_swatch_row(title: String, active_hex: String, on_pick: Callable) -> void:
	var norm_active := PaletteScript.normalize_hex(active_hex)
	var hdr := HBoxContainer.new()
	add_child(hdr)
	var lbl := ThemeTokens.make_label(title, 10, ThemeTokens.text_secondary(), "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)
	hdr.add_child(ThemeTokens.make_label(norm_active, 10, ThemeTokens.accent(), "mono"))

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)

	for hx in LED_SWATCHES:
		var c := PaletteScript.parse_hex(hx)
		var is_cur := (hx == norm_active)
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(28, 24)
		sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sb := ThemeTokens.style_panel(c, ThemeTokens.accent() if is_cur else ThemeTokens.border(), 5, 0, 0, 2 if is_cur else 1)
		sw.add_theme_stylebox_override("normal", sb)
		sw.add_theme_stylebox_override("hover", ThemeTokens.style_panel(c.lightened(0.10), Color.WHITE, 5, 0, 0, 2))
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


func _make_sep() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeTokens.border()
	sb.content_margin_top = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep
