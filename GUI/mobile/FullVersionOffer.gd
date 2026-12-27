extends CanvasLayer
## Single modal shared by the menu, flight results and workshop.
const V := preload("res://GUI/mobile/VoltTheme.gd")
const Icons := preload("res://GUI/ui/MenuIcons.gd")
var _en := false
var _title: Label
var _summary: Label
var _status: Label
var _buy: Button
var _restore: Button
var _close: Button
var _previous_focus: Control


func _ready() -> void:
	layer = 125
	_en = MenuUI.is_english()
	_previous_focus = get_viewport().gui_get_focus_owner()
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.012, 0.02, 0.78)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 1110
	panel.add_theme_stylebox_override("panel", V.panel_box(V.SURFACE_SOLID, V.BORDER_STRONG, 2, 26, 52, 40, 28))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var brand := _label(top, "SKY HORIZON   /   1.0", 24, V.YELLOW, V.font_mono())
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if FullVersion.backend.has_method("add_controls"):
		FullVersion.backend.add_controls(top, _en)
	_close = _button(top, "Close", "", "ghost", queue_free)
	_close.icon = Icons.icon_close(V.STONE, 28)
	_close.custom_minimum_size = Vector2(74, 68)
	_close.tooltip_text = "Close" if _en else "Закрити"
	_title = _label(v, "", 55, V.TEXT, V.font_display())
	_summary = _label(v, "", 28, V.STONE, V.font_ui())
	var contents := PanelContainer.new()
	contents.add_theme_stylebox_override("panel", V.panel_box(V.SURFACE_2, V.BORDER, 1, 16, 26, 24, 0))
	v.add_child(contents)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 18)
	contents.add_child(list)
	_feature(list, "All drones and maps" if _en else "Усі дрони й карти")
	_feature(list, "Every campaign mission and special operation" if _en else "Усі місії кампанії та спецоперації")
	_feature(list, "All styles and custom builds in the workshop" if _en else "Усі стилі та власні збірки в майстерні")
	_label(v, "Free   /   FPV 5″  ·  Freestyle 3″  ·  Ruins  ·  2 missions  ·  Factory" if _en else
			"Безкоштовно   /   FPV 5″  ·  Freestyle 3″  ·  Руїни  ·  2 місії  ·  Factory", 24, V.STONE, V.font_ui())
	_status = _label(v, "", 23, V.YELLOW, V.font_ui_bold())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	v.add_child(actions)
	_restore = _button(actions, "Restore", "Restore purchases" if _en else "Відновити покупки",
			"secondary", FullVersion.request.bind("restore"))
	_buy = _button(actions, "Purchase", "", "primary", _purchase)
	_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FullVersion.store_changed.connect(_refresh)
	_refresh()
	_close.grab_focus()


func _feature(parent: Control, caption: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Icons.icon_check(V.YELLOW, 32)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(icon)
	_label(row, caption, 29, V.TEXT, V.font_ui_bold())


func _label(parent: Control, caption: String, size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, id: String, caption: String, variant: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 90
	V.apply_button_variant(button, variant, 14, 28, 10)
	button.add_theme_font_size_override("font_size", 27)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _purchase() -> void:
	if FullVersion.owned:
		queue_free()
	else:
		FullVersion.request("refresh" if FullVersion.price.is_empty() else "buy")


func _refresh() -> void:
	var full := FullVersion.owned
	_title.text = "Full Version" if _en else "Повна версія"
	_summary.text = "One purchase. Permanent access. No subscription." if _en else "Разова покупка. Постійний доступ без підписки."
	if full:
		_title.text = "Full Version active" if _en else "Повну версію відкрито"
		_summary.text = "You have permanent access to the entire 1.0 catalog." if _en else "Вам доступний увесь каталог версії 1.0 без обмежень у часі."
	_buy.disabled = FullVersion.busy or (FullVersion.status == "pending" and not full)
	_restore.disabled = FullVersion.busy
	if full:
		_buy.text = "Continue" if _en else "Продовжити"
	elif FullVersion.price.is_empty():
		_buy.text = "Reload price" if _en else "Оновити ціну"
	else:
		_buy.text = ("Unlock  ·  " if _en else "Відкрити  ·  ") + FullVersion.price
	var messages := {
		"refresh": ["Отримуємо дані магазину…", "Loading store…"],
		"buy": ["Очікуємо підтвердження…", "Waiting for confirmation…"],
		"restore": ["Перевіряємо покупки…", "Checking purchases…"],
		"cancelled": ["Покупку скасовано.", "Purchase cancelled."],
		"error": ["Не вдалося завершити операцію. Спробуйте ще раз.", "Could not complete the request. Try again."],
		"offline": ["Немає з’єднання з магазином.", "Store offline."],
		"pending": ["Покупка очікує схвалення.", "Purchase pending approval."],
		"restored": ["Покупку відновлено.", "Purchase restored."],
		"empty": ["Покупок для відновлення не знайдено.", "No purchase to restore."],
		"revoked": ["Покупку відкликано. Безкоштовний вміст доступний.", "Purchase revoked. Free content is still available."],
		"unavailable": ["Магазин недоступний. Спробуйте пізніше.", "Store unavailable. Try again later."],
	}
	_status.text = messages.get(FullVersion.status, ["", ""])[1 if _en else 0]
	_status.add_theme_color_override("font_color", V.GOOD if FullVersion.status == "restored" else V.YELLOW)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_previous_focus):
		_previous_focus.grab_focus()
