extends VBoxContainer

const Session := preload("res://scripts/util/mobile_session_log.gd")
var _toggle: Button
var _copy: Button
var _status: Label
var _en: bool
var _timer := Timer.new()


func configure(english: bool, toggle: Button, copy: Button, status: Label) -> void:
	_en = english
	_toggle = toggle
	_copy = copy
	_status = status
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	add_child(toggle)
	add_child(copy)
	toggle.pressed.connect(_toggle_run)
	copy.pressed.connect(_copy_report)
	_timer.wait_time = 1.0
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	visibility_changed.connect(_refresh)
	_refresh()


func _active() -> Node:
	var session := Graphics.get_node_or_null("DeviceSession")
	return session if session != null and not session.is_queued_for_deletion() else null


func _refresh() -> void:
	if not is_visible_in_tree():
		_timer.stop()
		return
	var session := _active()
	if session != null:
		if _timer.is_stopped():
			_timer.start()
		var seconds := int(session.get("_elapsed")) / 1000000
		_toggle.text = ("STOP TEST  %02d:%02d" if _en else "ЗУПИНИТИ ТЕСТ  %02d:%02d") % [seconds / 60, seconds % 60]
	else:
		_timer.stop()
		_toggle.text = "START 30 MIN TEST" if _en else "ПОЧАТИ ТЕСТ НА 30 ХВ"
	_copy.disabled = not FileAccess.file_exists(Session.DEVICE_REPORT)


func _toggle_run() -> void:
	var session := _active()
	if session != null:
		session.stop_recording()
	else:
		var logger := Session.new()
		logger.name = "DeviceSession"
		logger.device_report = true
		Graphics.add_child(logger)
		if logger.is_queued_for_deletion():
			_status.text = "Cannot save report" if _en else "Не вдалося зберегти звіт"
	_copy.text = "COPY REPORT" if _en else "КОПІЮВАТИ ЗВІТ"
	_refresh()


func _copy_report() -> void:
	var text := FileAccess.get_file_as_string(Session.DEVICE_REPORT)
	if text.is_empty() or not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		_copy.text = "COPY UNAVAILABLE" if _en else "КОПІЮВАННЯ НЕДОСТУПНЕ"
		return
	DisplayServer.clipboard_set(text)
	_copy.text = "COPIED" if _en else "СКОПІЙОВАНО"
