extends Label

const Volt := preload("res://GUI/mobile/VoltTheme.gd")

func update_text(english: bool) -> void:
	var selected := str(Global.menu_settings.get("selected_map", "oilrig"))
	var record := Global.get_training_record(selected)
	var best := float(record.get("best_time", 0))
	if not Global.is_tutorial_completed():
		text = "Learn to take off and hover with touch controls." if english else "Навчіться злітати й зависати за допомогою сенсорних стиків."
	elif best > 0 and record.get("completed", false):
		text = ("Best time  %.2f s" if english else "Найкращий час  %.2f с") % best
	else:
		var daily := Global.get_daily_challenge()
		var caption := str(daily.get("title_en" if english else "title_ua", daily.get("title_uk", "")))
		text = ("Today  " if english else "Сьогодні  ") + caption


func _ready() -> void:
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_override("font", Volt.font_ui())
	add_theme_color_override("font_color", Volt.TEXT)
	update_text(MenuUI.is_english())
