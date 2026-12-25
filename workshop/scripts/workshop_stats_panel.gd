class_name WorkshopStatsPanel
extends VBoxContainer

## Telemetry & Before/After Comparison Panel for DRONE WORKSHOP (Section 18).
## Displays real drone metrics derived from DroneCatalog + DronePartDefinition,
## color-coded green (improved) / amber (degraded), plus compatibility status
## and a clear separation between zero-physics cosmetics and modular parts.

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")

var _preset_idx: int = 11
var _saved_parts: Dictionary = {}
var _working_parts: Dictionary = {}
var _stickers_count: int = 0
var _compact: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ThemeTokens.gap(7))


func set_comparison_data(preset_idx: int, saved_parts: Dictionary,
		working_parts: Dictionary, stickers_count: int = 0, compact: bool = false) -> void:
	_preset_idx = preset_idx
	_saved_parts = saved_parts.duplicate(true)
	_working_parts = working_parts.duplicate(true)
	_stickers_count = stickers_count
	_compact = compact
	_rebuild()


func _rebuild() -> void:
	for ch in get_children():
		ch.queue_free()

	var en := ThemeTokens.is_en()
	add_child(ThemeTokens.make_section_header(
		ThemeTokens.tx("ХАРАКТЕРИСТИКИ ТА ПОРІВНЯННЯ", "TELEMETRY & COMPARISON")
	))

	var rows := StatsCalc.build_comparison_rows(_preset_idx, _saved_parts, _working_parts, en)
	var keys_to_show := ["weight_g", "twr", "top_speed_kmh", "agility", "flight_time_min", "durability"] if _compact \
			else ["weight_g", "twr", "top_speed_kmh", "acceleration", "agility", "stability", "flight_time_min", "durability"]

	for r in rows:
		var k := str(r["key"])
		if not (k in keys_to_show):
			continue
		var st := str(r["status"])
		var row_box := VBoxContainer.new()
		row_box.add_theme_constant_override("separation", ThemeTokens.gap(3))
		add_child(row_box)

		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", ThemeTokens.gap(8))
		row_box.add_child(hdr)

		var lbl := ThemeTokens.make_label(str(r["label"]), ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_child(lbl)

		var val_col := ThemeTokens.text_primary()
		var bar_col := ThemeTokens.accent()
		if st == "improved":
			val_col = ThemeTokens.success()
			bar_col = ThemeTokens.success()
		elif st == "degraded":
			val_col = ThemeTokens.warning()
			bar_col = ThemeTokens.warning()

		var val_txt := str(r["new_str"])
		if st != "same":
			val_txt = "%s (%s)" % [str(r["new_str"]), str(r["delta_str"])]
		var v_lbl := ThemeTokens.make_label(val_txt, ThemeTokens.fs(14), val_col, "mono")
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hdr.add_child(v_lbl)

		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.value = clampf(float(r["ratio"]), 0.06, 1.0)
		bar.custom_minimum_size = Vector2(0, ThemeTokens.sz(7, 6))
		ThemeTokens.style_progress_bar(bar, bar_col)
		row_box.add_child(bar)

	# Build compatibility summary pill
	var val := StatsCalc.validate_build(_preset_idx, _working_parts, _stickers_count)
	var errs: Array = val.get("errors", [])
	var warns: Array = val.get("warnings", [])

	var badge_col := ThemeTokens.success() if errs.is_empty() and warns.is_empty() else (
		ThemeTokens.error() if not errs.is_empty() else ThemeTokens.warning()
	)
	var badge_icon_id := "check" if errs.is_empty() and warns.is_empty() else (
		"close" if not errs.is_empty() else "warning"
	)
	var badge_txt := ThemeTokens.tx("Усі деталі сумісні · перетинів немає", "All parts compatible · zero clearance issues")
	if not errs.is_empty():
		badge_txt = str(errs[0])
	elif not warns.is_empty():
		badge_txt = str(warns[0])

	var badge_panel := PanelContainer.new()
	badge_panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
		ThemeTokens.bg_secondary(), badge_col, 8, ThemeTokens.gap(10), ThemeTokens.gap(7), 1
	))
	add_child(badge_panel)

	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", ThemeTokens.gap(7))
	badge_panel.add_child(badge_row)

	badge_row.add_child(ThemeTokens.make_icon_rect(badge_icon_id, 17, badge_col))

	var b_lbl := ThemeTokens.make_label(badge_txt, ThemeTokens.fs(13), badge_col, "ui")
	b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	badge_row.add_child(b_lbl)

	if not _compact:
		var note := ThemeTokens.make_label(
			ThemeTokens.tx(
				"Косметика (фарба, матеріали, лівреї, наклейки, LED) не змінює фізику польоту.",
				"Cosmetics (paint, materials, liveries, stickers, LEDs) have zero effect on flight physics."
			),
			ThemeTokens.fs(13), ThemeTokens.text_muted(), "ui"
		)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(note)
