extends VBoxContainer

const Volt := preload("res://GUI/mobile/VoltTheme.gd")


static func clock(seconds: float) -> String:
	var ticks := maxi(0, roundi(seconds * 100.0))
	return "%02d:%02d.%02d" % [ticks / 6000, (ticks / 100) % 60, ticks % 100]


func _label(parent: Control, caption: String, size_px: int, color: Color) -> void:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Volt.font_ui())
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


func configure(english: bool, elapsed: float, record: Dictionary, gates: int, score: int, coins: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	var best := float(record.get("best_time", 0.0))
	var improved := bool(record.get("new_best", false))
	var best_title := "PERSONAL BEST" if english else "ОСОБИСТИЙ РЕКОРД"
	if improved:
		best_title = "NEW RECORD" if english else "НОВИЙ РЕКОРД"
	for pair in [
		["TIME" if english else "ЧАС", clock(elapsed)],
		[best_title, clock(best) if best > 0 else "—"],
		["COINS" if english else "МОНЕТИ", "+%d" % coins],
	]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		_label(column, pair[0], 21, Volt.TEXT)
		_label(column, pair[1], 42, Volt.YELLOW)
	add_theme_constant_override("separation", 14)
	var detail := "%d / %d GATES     ·     %d POINTS" if english else "%d / %d ВОРІТ     ·     %d ОЧОК"
	_label(self, detail % [gates, gates, score], 24, Volt.TEXT)
