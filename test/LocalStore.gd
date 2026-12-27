extends Node
## Editor and isolated phone QA only. Never exported in the App Store build.
signal snapshot(full: bool, price: String, result: String, working: bool)

const Volt := preload("res://GUI/mobile/VoltTheme.gd")
const ACCOUNT := "user://test_store_account.cfg"
const INSTALL := "user://test_store_install.cfg"
var online := true
var outcome := "success"
var purchases := 0
var full := false
var _price := ""


func _ready() -> void:
	full = _read(INSTALL)


func _read(path: String) -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(path) == OK and cfg.get_value("test", FullVersion.PRODUCT_ID, false) == true


func _write(path: String, value: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("test", FullVersion.PRODUCT_ID, value)
	if cfg.save(path) != OK:
		push_error("Could not persist test store state")


func request(action: String) -> void:
	await get_tree().process_frame
	var result := ""
	if not online:
		result = "offline"
	elif action == "buy" and outcome != "success":
		result = outcome
	else:
		full = _read(ACCOUNT)
		if action == "buy" and not full:
			full = true
			purchases += 1
			_write(ACCOUNT, true)
		if action == "restore":
			result = "restored" if full else "empty"
		_write(INSTALL, full)
		_price = "$3.99"
	snapshot.emit(full, _price, result, false)


func refund() -> void:
	full = false
	_write(ACCOUNT, false)
	_write(INSTALL, false)
	snapshot.emit(false, _price, "revoked", false)


func reinstall() -> void:
	_write(INSTALL, false)
	full = false
	snapshot.emit(false, _price, "", false)


func add_controls(row: HBoxContainer, en: bool) -> void:
	if OS.has_feature("ios") or "--phone-qa" in OS.get_cmdline_user_args():
		_add_phone_switch(row)
		return
	if "--capture-offer" in OS.get_cmdline_user_args():
		return
	var options := OptionButton.new()
	options.name = "Simulator"
	options.add_theme_font_size_override("font_size", 21)
	var choices := ["success", "cancelled", "error", "pending", "offline", "reinstall", "refund"]
	var names := ["Success", "Cancel", "Error", "Pending", "Offline", "Reinstall", "Refund"] if en else [
			"Успіх", "Скасування", "Помилка", "Очікування", "Офлайн", "Перевстановити", "Повернення"]
	for label in names:
		options.add_item(("TEST · " if en else "ТЕСТ · ") + label)
	options.select(choices.find(outcome) if online else 4)
	options.item_selected.connect(func(i: int):
		if FullVersion.busy:
			return
		online = i != 4
		outcome = choices[i] if i < 4 else "success"
		if i == 5:
			reinstall()
			options.select(0)
		elif i == 6:
			refund()
			options.select(0)
		else:
			FullVersion.request("refresh")
	)
	row.add_child(options)


func _add_phone_switch(row: HBoxContainer) -> void:
	for target in [false, true]:
		var button := Button.new()
		button.name = "TestFull" if target else "TestFree"
		button.text = "TEST · FULL" if target else "TEST · FREE"
		button.custom_minimum_size = Vector2(202, 78)
		button.add_theme_font_size_override("font_size", 24)
		var update := func():
			Volt.apply_button_variant(button, "primary" if FullVersion.owned == target else "secondary")
			button.disabled = FullVersion.busy
		button.pressed.connect(_set_phone_mode.bind(target))
		FullVersion.store_changed.connect(update)
		button.tree_exiting.connect(func(): FullVersion.store_changed.disconnect(update))
		row.add_child(button)
		update.call()
	row.add_spacer(false).custom_minimum_size.x = 16


func _set_phone_mode(target: bool) -> void:
	if FullVersion.busy:
		return
	full = target
	_write(ACCOUNT, full)
	_write(INSTALL, full)
	snapshot.emit(full, _price, "", false)
