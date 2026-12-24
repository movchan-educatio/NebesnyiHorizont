extends Node

## Isolated simulation. No transmitter, UDP traffic or user profile writes required.
var failures := 0


func _check(ok: bool, label: String) -> void:
	print("[RC] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _frame(direction := Vector2.ZERO, yaw := 0.0) -> void:
	var packet := PackedByteArray([1, 16])
	for value in [direction.x, -direction.y, -1.0, yaw, -1.0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]:
		var raw := clampi(roundi(16384 + value * 16384), 0, 32767)
		packet.append(raw & 255)
		packet.append(raw >> 8)
	ElrsWifiInput._parse_channels(packet, "")


func _disconnect() -> void:
	ElrsWifiInput._last_frame_ms = Time.get_ticks_msec() - 65000
	ElrsWifiInput._process(0.01)


func _ready() -> void:
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	call_deferred("_run")


func _run() -> void:
	Controls.stick_smoothing = 0
	Controls.active_device = -1
	ElrsWifiInput.channel_map = {"roll": 0, "pitch": 1, "throttle": 2, "yaw": 3}
	ElrsWifiInput.invert_roll = false
	ElrsWifiInput.invert_pitch = false
	ElrsWifiInput.invert_yaw = false
	MobileInput.calibration.clear()
	Global.menu_settings["touch_input_mode"] = "auto"
	var radio := RadioController.new()
	add_child(radio)
	for mode in Global.PlayMode.values():
		Global.play_mode = mode
		TouchControls.set_enabled(true)
		_check(TouchControls.touch_mode, "touch fallback in mode %d" % mode)
		_frame(Vector2(.8, -.65))
		radio.read_input()
		_check(not TouchControls.touch_mode and radio.input[2] > .7 and radio.input[3] < -.55,
				"ELRS reaches RadioController in mode %d" % mode)
		TouchControls.set_enabled(false)
		TouchControls.set_enabled(true)
		_check(not TouchControls.touch_mode, "live controller survives HUD rebuild")
		_disconnect()
		_check(TouchControls.touch_mode and TouchControls.roll == 0, "disconnect clears axes and restores touch")
	Global.menu_settings["touch_input_mode"] = "touch"
	_frame()
	_check(TouchControls.touch_mode, "manual touch preference")
	_disconnect()
	Global.menu_settings["touch_input_mode"] = "controller"
	TouchControls._sync_auto_input()
	TouchControls.set_enabled(true)
	_check(not TouchControls.touch_mode, "controller lock without signal")
	Global.menu_settings["touch_input_mode"] = "auto"
	Controls.active_device = 12
	TouchControls._sync_auto_input()
	_check(Controls.has_radio_sticks() and not TouchControls.touch_mode, "bound HID selects controller")
	Controls.active_device = -1
	TouchControls._sync_auto_input()
	_check(TouchControls.touch_mode, "HID disconnect")
	TouchControls.set_enabled(false)
	radio.free()

	print("[RC] failures=", failures)
	get_tree().quit(int(failures > 0))
