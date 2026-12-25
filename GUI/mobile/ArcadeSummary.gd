extends VBoxContainer

const Volt := preload("res://GUI/mobile/VoltTheme.gd")
const Paint := preload("res://scripts/util/FreestylePaint.gd")


static func goal(record: Dictionary, english: bool) -> Dictionary:
	var total := int(record.get("total", 0))
	var best := float(record.get("best_time", 0.0))
	if total <= 0 or int(record.get("best_passed", 0)) != total or best <= 0:
		var shared := int(record.get("finishes", 0))
		if shared > 0:
			return {
				"badge": ("FINISHES  %d" if english else "ФІНІШІ  %d") % shared,
				"hint": "Set your first time on this route." if english else "Встановіть перший час на цій трасі.",
			}
		return {
			"badge": "BRONZE  0/1" if english else "БРОНЗА  0/1",
			"hint": "Finish the course to earn bronze." if english else "Пройдіть трасу, щоб здобути бронзу.",
		}
	var finishes := int(record.get("finishes", 1))
	var badge := "GOLD" if english else "ЗОЛОТО"
	var hint := ("Beat %s to set a new record." if english else "Покращте свій рекорд %s.") % clock(best)
	if finishes < 10:
		var target := 5 if finishes < 5 else 10
		if target == 5:
			badge = "SILVER" if english else "СРІБЛО"
		badge += "  %d/%d" % [finishes, target]
		hint = ("Best %s  ·  Finish #%d earns %d bonus coins." if english else "Рекорд %s  ·  За фініш №%d додатково %d монет.") % [
			clock(best), target, Global.COURSE_BONUSES[target]]
	return {"badge": badge, "hint": hint}


static func sprint(record: Dictionary, english: bool) -> String:
	var start := float(record.get("sprint_start", record.get("best_time", 0.0)))
	if start <= 0 or int(record.get("best_passed", 0)) != int(record.get("total", 0)):
		return ""
	match Global.sprint_tier(record):
		2:
			return "◆ COMET" if english else "◆ КОМЕТА"
		1:
			return ("◆ SPARK · Comet ≤ " if english else "◆ ІСКРА · Комета ≤ ") + clock(floori(start * 95) / 100.0)
	return ("Spark ≤ " if english else "Іскра ≤ ") + clock(floori(start * 98) / 100.0)


static func sprint_color(record: Dictionary) -> Color:
	return [Volt.TEXT, Color("59e7ff"), Color("ff92db")][Global.sprint_tier(record)]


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
	add_theme_constant_override("separation", 7)
	var detail := "%d / %d GATES     ·     %d POINTS" if english else "%d / %d ВОРІТ     ·     %d ОЧОК"
	_label(self, detail % [gates, gates, score], 24, Volt.TEXT)
	var finishes := int(record.get("finishes", 0))
	if finishes > 0:
		var tier := 2 if finishes >= 10 else (1 if finishes >= 5 else 0)
		var names := ["BRONZE", "SILVER", "GOLD"] if english else ["БРОНЗА", "СРІБЛО", "ЗОЛОТО"]
		var colors := [Color("f1b68c"), Color("d4e3f3"), Volt.YELLOW]
		var goal := str(finishes) if tier == 2 else "%d / %d" % [finishes, 5 if tier == 0 else 10]
		var line := ("%s  ·  FINISHES %s" if english else "%s  ·  ФІНІШІ %s") % [names[tier], goal]
		var bonus := int(record.get("milestone_bonus", 0))
		var previous := float(record.get("previous_best", 0.0))
		if bonus > 0:
			line += ("  ·  BONUS +%d" if english else "  ·  БОНУС +%d") % bonus
		elif coins == 0:
			line += "  ·  DAILY LIMIT" if english else "  ·  ЛІМІТ НА ДЕНЬ"
		elif previous > 0 and absf(previous - elapsed) >= 0.01:
			line += ("  ·  %+.2f s" if english else "  ·  %+.2f с") % (elapsed - previous)
		_label(self, line, 18, colors[tier])
		var reward: Variant = Paint.REWARDS.find_key(int(record.get("course_finishes", 0)))
		if reward != null:
			var unlock := "NEW PAINT  ·  %s" if english else "ВІДКРИТО КОЛІР  ·  %s"
			_label(self, unlock % Paint.REWARD_NAMES[reward][int(english)].to_upper(), 18, Paint.COLORS[reward])
		var title := sprint(record, english)
		if not title.is_empty():
			_label(self, title, 18, sprint_color(record))
