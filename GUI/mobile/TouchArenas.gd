extends Control

## Offline touch time trials. These never change flight, controller or map state.
const Volt := preload("res://GUI/mobile/VoltTheme.gd")
const Summary := preload("res://GUI/mobile/ArcadeSummary.gd")
const TRACKS := [
	[Vector2(.13,.55), Vector2(.32,.22), Vector2(.66,.22), Vector2(.87,.55), Vector2(.65,.78), Vector2(.34,.78)],
	[Vector2(.11,.25), Vector2(.23,.75), Vector2(.37,.25), Vector2(.50,.75), Vector2(.63,.25), Vector2(.77,.75), Vector2(.89,.25)],
	[Vector2(.11,.50), Vector2(.24,.19), Vector2(.41,.35), Vector2(.59,.65), Vector2(.76,.81), Vector2(.89,.50), Vector2(.76,.19), Vector2(.59,.35), Vector2(.41,.65), Vector2(.24,.81)]
]
const COLORS := [Color("ffdc23"), Color("46dfce"), Color("fb8c55"), Color("c6a3ff")]
const NAMES := [["ОРБІТА", "СЛАЛОМ", "ВІСІМКА"], ["ORBIT", "SLALOM", "FIGURE EIGHT"]]
const SKINS := [["СОНЦЕ", "М’ЯТА", "МІДЬ", "БУЗОК"], ["SUN", "MINT", "COPPER", "LILAC"]]
var profile := "user://touch_arenas.cfg"
var data := ConfigFile.new()
var course := 0
var gate := 0
var elapsed := 0.0
var english := false
var choices: Array[Button] = []
var color_button: Button
var retry: Button
var status: Label
var field: Control
var skin := 0
var save_ok := true
var earned := false


func _button(row: HBoxContainer, caption: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 78
	b.add_theme_font_override("font", Volt.font_ui())
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(action)
	row.add_child(b)
	return b


func _ready() -> void:
	english = MenuUI.is_english()
	if FileAccess.file_exists(profile):
		save_ok = data.load(profile) == OK
	skin = clampi(int(data.get_value("style", "color", 0)), 0, _unlocked())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	layout.add_child(row)
	for i in range(TRACKS.size()):
		var name_text := "%d  /  %s" % [i + 1, NAMES[int(english)][i]]
		choices.append(_button(row, name_text, select_course.bind(i)))
	field = Control.new()
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.clip_contents = true
	layout.add_child(field)
	field.draw.connect(_paint)
	field.gui_input.connect(_input_field)
	field.resized.connect(field.queue_redraw)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_override("font", Volt.font_ui())
	status.add_theme_font_size_override("font_size", 21)
	layout.add_child(status)
	var footer := HBoxContainer.new()
	layout.add_child(footer)
	footer.add_theme_constant_override("separation", 12)
	color_button = _button(footer, "", _next_color)
	retry = _button(footer, "RETRY" if english else "ЩЕ РАЗ", select_course.bind(-1))
	Volt.apply_button_variant(retry, "primary", 10)
	visibility_changed.connect(_sync_running)
	select_course(0)


func _unlocked() -> int:
	var count := 0
	for i in range(TRACKS.size()):
		if float(data.get_value(str(i), "best", 0.0)) > 0:
			count += 1
	return count


func _save() -> void:
	if save_ok and not OS.has_environment("DRONE_NO_RECORD"):
		save_ok = data.save(profile) == OK


func _next_color() -> void:
	skin = (skin + 1) % (_unlocked() + 1)
	data.set_value("style", "color", skin)
	_save()
	_refresh()


func select_course(index: int) -> void:
	if index >= 0:
		course = index
	gate = 0
	earned = false
	elapsed = 0.0
	for i in range(choices.size()):
		Volt.apply_button_variant(choices[i], "primary" if i == course else "secondary", 10)
	_sync_running()
	_refresh()


func _sync_running() -> void:
	set_process(is_visible_in_tree() and gate > 0 and gate < TRACKS[course].size())


func _process(delta: float) -> void:
	elapsed += delta
	_update_status()
	if course != 0:
		field.queue_redraw()


func _center(index: int) -> Vector2:
	var p: Vector2 = TRACKS[course][index] * field.size
	if gate > 0 and gate < TRACKS[course].size() and index == gate:
		p.y += sin(elapsed * 3.0) * field.size.y * (0.08 if course == 2 else 0.05 if course == 1 else 0.0)
	return p


func _radius() -> float:
	return maxf(34, minf(field.size.x * 0.055, field.size.y * (0.115 - course * 0.014)))


func _input_field(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_hit(event.position)
		field.accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_hit(event.position)
		field.accept_event()


func _hit(point: Vector2) -> void:
	if gate >= TRACKS[course].size() or point.distance_to(_center(gate)) > _radius() + 10:
		return
	gate += 1
	if gate == TRACKS[course].size():
		var best := float(data.get_value(str(course), "best", 0.0))
		if best <= 0 or elapsed < best:
			data.set_value(str(course), "best", maxf(0.01, elapsed))
		if best <= 0:
			earned = true
			skin = _unlocked()
			data.set_value("style", "color", skin)
		_save()
	_sync_running()
	_refresh()


func _refresh() -> void:
	var count := _unlocked()
	color_button.text = ("STYLE  " if english else "СТИЛЬ  ") + SKINS[int(english)][skin] + "   %d/4" % (count + 1)
	color_button.disabled = count == 0
	_update_status()
	field.queue_redraw()


func _update_status() -> void:
	var best := float(data.get_value(str(course), "best", 0.0))
	var hint := "Tap the glowing gates in order" if english else "Торкайтеся підсвічених воріт по черзі"
	if gate > 0:
		hint = "%d / %d   ·   %s" % [gate, TRACKS[course].size(), Summary.clock(elapsed)]
	if gate == TRACKS[course].size():
		hint += ("   ·   Finished %d/3" if english else "   ·   Пройдено %d/3") % _unlocked()
		if earned:
			hint += "   +   New style!" if english else "   +   Новий стиль!"
	var pb := Summary.clock(best) if best > 0 else "—"
	status.text = hint + ("     /     Best  " if english else "     /     Рекорд  ") + pb
	if not save_ok:
		status.text += "  (unsaved)" if english else "  (не збережено)"


func _paint() -> void:
	var accent: Color = COLORS[skin]
	var r := _radius()
	field.draw_rect(Rect2(Vector2.ZERO, field.size), Color("101620"))
	for x in range(0, int(field.size.x), 48):
		for y in range(0, int(field.size.y), 48):
			field.draw_circle(Vector2(x, y), 1.5, Color("2c3948"))
	for i in range(1, TRACKS[course].size()):
		field.draw_line(_center(i - 1), _center(i), accent if i < gate else Color("465569"), 5, true)
	for i in range(TRACKS[course].size()):
		var p := _center(i)
		var active := i == gate
		var col := accent if i <= gate else Color("8998aa")
		if active:
			field.draw_circle(p, r + 14, Color(accent, 0.2), true, -1, true)
		field.draw_circle(p, r, accent if active else Color("151f2b"), true, -1, true)
		field.draw_arc(p, r, 0, TAU, 48, col, 6 if active else 3, true)
		field.draw_string(Volt.font_display(), p + Vector2(-r, 9), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, r * 2, 26, Color.BLACK if active else col)
