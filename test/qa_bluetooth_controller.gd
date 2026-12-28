extends Node

## Headless verification suite for the isolated BluetoothControllerInput layer.
## Tests raw InputEventJoypadMotion / InputEventJoypadButton handling, standard
## Bluetooth gamepads, non-centered FPV transmitters (-1..+1 and 0..+1),
## min/max/center calibration, deadzone, per-axis inversion, digital buttons,
## analog AUX switches with hysteresis, auto-detect, separate user:// profile
## persistence, RadioController & TouchControls integration, dual-mechanic
## (has_drop + kamikaze) touch button safety, and ELRS non-interference.

const TEST_CFG := "user://qa_bt_controller_test.cfg"
const MOBILE_MENU_SCENE := "res://GUI/mobile/MobileMenu.tscn"

var _failures := 0
var _received_actions: Array[Dictionary] = []
var _arm_signals: Array[bool] = []
var _conn_signals: Array[bool] = []


func _check(ok: bool, label: String) -> void:
	print("[BT-TEST] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1


func _input(event: InputEvent) -> void:
	if event is InputEventAction:
		var ae := event as InputEventAction
		_received_actions.append({"action": ae.action, "pressed": ae.pressed})


func _on_arm_signal(armed: bool) -> void:
	_arm_signals.append(armed)


func _on_conn_signal(active: bool) -> void:
	_conn_signals.append(active)


func _send_motion(dev: int, axis: int, val: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = dev
	ev.axis = axis
	ev.axis_value = val
	BluetoothControllerInput.handle_input_event(ev)


func _send_button(dev: int, btn: int, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = dev
	ev.button_index = btn
	ev.pressed = pressed
	BluetoothControllerInput.handle_input_event(ev)


func _ready() -> void:
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	call_deferred("_run")


func _run() -> void:
	var bt := BluetoothControllerInput
	var orig_cfg_path := bt.config_path
	var orig_mode := str(Global.menu_settings.get("touch_input_mode", "auto"))
	var orig_preset := Global.drone_preset
	var orig_play_mode := Global.play_mode
	var orig_elrs_valid := ElrsWifiInput.valid

	bt.config_path = TEST_CFG
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))

	bt.arm_state_changed.connect(_on_arm_signal)
	bt.connection_changed.connect(_on_conn_signal)

	ElrsWifiInput._mark_stream_lost()
	Controls.stick_smoothing = 0.0
	Controls.active_device = -1
	Global.menu_settings["touch_input_mode"] = "auto"

	await _test_script_compilation()
	await _test_bluetooth_gamepad_axes_and_buttons()
	await _test_fpv_bt_uncentered_axes_and_hysteresis()
	await _test_profile_persistence_and_reconnect()
	await _test_radio_touch_and_dual_payload_safety()
	await _test_mobile_menu_bt_badge()
	await _test_controls_screen_bt_sync()
	await _test_ingame_airport_actions_and_pause_isolation()

	bt.simulate_device_disconnected()
	if bt.arm_state_changed.is_connected(_on_arm_signal):
		bt.arm_state_changed.disconnect(_on_arm_signal)
	if bt.connection_changed.is_connected(_on_conn_signal):
		bt.connection_changed.disconnect(_on_conn_signal)

	bt.config_path = orig_cfg_path
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	Global.menu_settings["touch_input_mode"] = orig_mode
	Global.drone_preset = orig_preset
	Global.play_mode = orig_play_mode
	ElrsWifiInput.valid = orig_elrs_valid

	print("[BT-TEST] SUMMARY: ", "PASS" if _failures == 0 else "FAIL", " (failures=%d)" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _test_script_compilation() -> void:
	var scripts := [
		"res://autoloads/BluetoothControllerInput.gd",
		"res://autoloads/Controls.gd",
		"res://autoloads/TouchControls.gd",
		"res://drone/RadioController.gd",
		"res://drone/FlightController.gd",
		"res://combat/drone_weapon_controller.gd",
		"res://sceneries/Level.gd",
		"res://sceneries/BigLevel.gd",
		"res://scripts/util/operator_launch_controller.gd",
		"res://scripts/util/fixed_wing_catapult.gd",
		"res://GUI/mobile/MobileMenu.gd",
		"res://GUI/ControlsScreen.gd",
		"res://GUI/CalibrationScreen.gd",
		"res://GUI/PauseMenu.gd",
	]
	var all_ok := true
	for path in scripts:
		var scr := load(path) as GDScript
		if scr == null or not scr.can_instantiate():
			print("[BT-TEST] COMPILE FAIL: ", path)
			all_ok = false
	_check(all_ok, "all %d modified/added GDScript files compile cleanly under Godot 4.8" % scripts.size())


func _test_controls_screen_bt_sync() -> void:
	var bt := BluetoothControllerInput
	bt.simulate_device_connected(6, "RadioMaster Pocket BT", "bt-cs-sync-test", {
		0: 0.0, 1: 0.0, 2: -1.0, 3: 0.0, 4: -1.0,
	})
	var packed := load("res://GUI/ControlsScreen.tscn") as PackedScene
	if packed == null:
		_check(false, "load ControlsScreen.tscn")
		return
	var cs := packed.instantiate()
	add_child(cs)
	await get_tree().process_frame
	# Simulate switching to physical BT view
	cs.set("_active_virtual", "")
	cs.call("_refresh_binding_labels")
	var roll_val: float = float(cs.call("_channel_value", "roll"))
	_send_motion(6, 0, 0.85)
	var roll_after: float = float(cs.call("_channel_value", "roll"))
	_check(absf(roll_val) < 0.01 and roll_after > 0.75,
			"ControlsScreen reads live BluetoothControllerInput stick channels")
	cs.queue_free()
	await get_tree().process_frame


func _test_bluetooth_gamepad_axes_and_buttons() -> void:
	var bt := BluetoothControllerInput
	_conn_signals.clear()
	_arm_signals.clear()
	_received_actions.clear()

	bt.simulate_device_connected(7, "DualSense Wireless Controller", "bt-dualsense-guid-01", {
		JOY_AXIS_LEFT_X: 0.0,
		JOY_AXIS_LEFT_Y: 0.0,
		JOY_AXIS_RIGHT_X: 0.0,
		JOY_AXIS_RIGHT_Y: 0.0,
	})
	_check(bt.is_active() and bt.active_device == 7, "Bluetooth gamepad connects and activates")
	_check(_conn_signals.size() == 1 and _conn_signals[0] == true, "connection_changed(true) emitted")
	_check(bt.is_gamepad_profile and bt.is_throttle_centered(), "DualSense auto-detected as centered gamepad")
	_check(str(bt.get_display_status(false).get("text", "")).contains("DualSense"),
			"display status shows controller name")

	# Centered throttle: disarmed center = 0.0 (safe for ARM), armed center = hover (0.45)
	_check(absf(bt.throttle(false)) < 0.001, "gamepad disarmed center throttle is 0.0")
	_check(absf(bt.throttle(true) - 0.45) < 0.01, "gamepad armed center throttle is 0.45 hover")

	# Push throttle stick UP (-1.0 raw on JOY_AXIS_LEFT_Y) -> 1.0 full power
	_send_motion(7, JOY_AXIS_LEFT_Y, -1.0)
	_check(absf(bt.throttle(false) - 1.0) < 0.01 and absf(bt.throttle(true) - 1.0) < 0.01,
			"gamepad throttle up (-1.0 raw) reaches 1.0")
	# Pull throttle stick DOWN (+1.0 raw) -> 0.0
	_send_motion(7, JOY_AXIS_LEFT_Y, 1.0)
	_check(absf(bt.throttle(true)) < 0.01, "gamepad throttle down (+1.0 raw) reaches 0.0")
	_send_motion(7, JOY_AXIS_LEFT_Y, 0.0)

	# Roll / Pitch / Yaw raw motion + deadzone
	_send_motion(7, JOY_AXIS_RIGHT_X, 0.015) # inside 0.02 deadzone
	_check(absf(bt.roll()) < 0.0001, "deadzone snaps small roll jitter to 0.0")
	_send_motion(7, JOY_AXIS_RIGHT_X, 0.75)
	_send_motion(7, JOY_AXIS_RIGHT_Y, -0.60) # stick pushed forward = nose down (-0.60)
	_send_motion(7, JOY_AXIS_LEFT_X, -0.50)
	_check(bt.roll() > 0.70 and bt.pitch() < -0.55 and bt.yaw() < -0.45,
			"gamepad roll/pitch/yaw axes normalize with correct FPV polarity")

	# Per-axis inversion
	bt.set_stick_invert("roll", true, false)
	bt.set_stick_invert("pitch", true, false)
	bt.set_stick_invert("yaw", true, false)
	_check(bt.roll() < -0.70 and bt.pitch() > 0.55 and bt.yaw() > 0.45,
			"per-axis inversion flips roll/pitch/yaw signs")
	bt.set_stick_invert("roll", false, false)
	bt.set_stick_invert("pitch", false, false)
	bt.set_stick_invert("yaw", false, false)

	# Digital buttons (ARM toggle, DROP, WARHEAD, FIRE held, CYCLE MODES)
	_received_actions.clear()
	_arm_signals.clear()
	_send_button(7, JOY_BUTTON_RIGHT_STICK, true)
	await get_tree().process_frame
	_send_button(7, JOY_BUTTON_RIGHT_STICK, false)
	await get_tree().process_frame
	var toggle_arm_presses := 0
	for ev in _received_actions:
		if ev["action"] == "toggle_arm" and ev["pressed"]:
			toggle_arm_presses += 1
	_check(toggle_arm_presses == 1 and _arm_signals == [true, false],
			"momentary ARM button dispatches single toggle_arm press and emits arm_state_changed")
	_check(not bt.is_arm_switch_active(), "momentary ARM button does not latch is_arm_switch_active()")

	_received_actions.clear()
	_send_button(7, JOY_BUTTON_X, true)
	_send_button(7, JOY_BUTTON_Y, true)
	_send_button(7, JOY_BUTTON_A, true)
	_send_button(7, JOY_BUTTON_RIGHT_SHOULDER, true)
	await get_tree().process_frame
	var got_drop := false
	var got_wh := false
	var got_mode := false
	for ev in _received_actions:
		if ev["action"] == "deploy_payload" and ev["pressed"]:
			got_drop = true
		if ev["action"] == "activate_payload" and ev["pressed"]:
			got_wh = true
		if ev["action"] == "cycle_flight_modes" and ev["pressed"]:
			got_mode = true
	_check(got_drop and got_wh and got_mode, "digital BT buttons trigger DROP, WARHEAD (БЧ), and CYCLE MODES")
	_check(bt.is_gameplay_action_pressed("fire_weapon"), "held FIRE button stays active while pressed")
	_send_button(7, JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(not bt.is_gameplay_action_pressed("fire_weapon"), "releasing FIRE button clears fire_weapon")
	_send_button(7, JOY_BUTTON_X, false)
	_send_button(7, JOY_BUTTON_Y, false)
	_send_button(7, JOY_BUTTON_A, false)

	# Raw event ownership prevents duplicate InputMap firing
	var probe_btn := InputEventJoypadButton.new()
	probe_btn.device = 7
	probe_btn.button_index = JOY_BUTTON_X
	probe_btn.pressed = true
	_check(bt.consumes_raw_event(probe_btn) and not Controls.is_action_edge(probe_btn, "deploy_payload"),
			"consumes_raw_event prevents double-firing with legacy InputMap")


func _test_fpv_bt_uncentered_axes_and_hysteresis() -> void:
	var bt := BluetoothControllerInput
	bt.simulate_device_connected(3, "RadioMaster Pocket BT", "bt-rm-pocket-99", {
		0: 0.0, 1: 0.0, 2: -1.0, 3: 0.0, 4: -1.0, 5: -1.0, 6: 1.0,
	})
	_check(not bt.is_gamepad_profile and not bt.is_throttle_centered(),
			"FPV BT transmitter auto-detected as non-centered AETR")

	# Non-centered bipolar throttle (-1..+1)
	_send_motion(3, 2, -1.0)
	_check(absf(bt.throttle(false)) < 0.0001 and absf(bt.throttle(true)) < 0.0001,
			"FPV bipolar throttle at -1.0 reads exact 0.0")
	_send_motion(3, 2, 0.0)
	_check(bt.throttle(true) > 0.45 and bt.throttle(true) < 0.52,
			"FPV bipolar throttle at 0.0 reads mid-power (~0.48)")
	_send_motion(3, 2, 1.0)
	_check(absf(bt.throttle(true) - 1.0) < 0.001, "FPV bipolar throttle at +1.0 reads 1.0")

	# Throttle inversion
	bt.set_stick_invert("throttle", true, false)
	_send_motion(3, 2, 1.0)
	_check(absf(bt.throttle(true)) < 0.001, "inverted FPV throttle maps +1.0 to 0.0")
	_send_motion(3, 2, -1.0)
	_check(absf(bt.throttle(true) - 1.0) < 0.001, "inverted FPV throttle maps -1.0 to 1.0")
	bt.set_stick_invert("throttle", false, false)

	# Non-centered unipolar throttle (0..+1)
	bt.set_throttle_range_preset("fpv_unipolar", false)
	_send_motion(3, 2, 0.0)
	_check(absf(bt.throttle(true)) < 0.001, "FPV unipolar (0..+1) throttle at 0.0 reads 0.0")
	_send_motion(3, 2, 0.5)
	_check(bt.throttle(true) > 0.45 and bt.throttle(true) < 0.52,
			"FPV unipolar (0..+1) throttle at 0.5 reads mid-power")
	_send_motion(3, 2, 1.0)
	_check(absf(bt.throttle(true) - 1.0) < 0.001, "FPV unipolar (0..+1) throttle at 1.0 reads 1.0")

	# Asymmetric min/max/center calibration on roll
	bt.set_stick_calibration("roll", -0.82, 0.76, 0.02, 0, false)
	_send_motion(3, 0, 0.02)
	_check(absf(bt.roll()) < 0.001, "calibrated asymmetric roll center (+0.02) reads 0.0")
	_send_motion(3, 0, -0.82)
	_check(absf(bt.roll() + 1.0) < 0.001, "calibrated asymmetric roll min (-0.82) reaches -1.0")
	_send_motion(3, 0, 0.76)
	_check(absf(bt.roll() - 1.0) < 0.001, "calibrated asymmetric roll max (+0.76) reaches +1.0")

	# Reject binding AUX action onto stick axis (0..3)
	_check(not bt.bind_action_axis("deploy_payload", 0, 0.25, -0.15, false, "", false),
			"AUX action binding rejects primary stick axis (0..3)")

	# Analog AUX ARM switch with hysteresis (axis 4: th_high=0.25, th_low=-0.15)
	_arm_signals.clear()
	_send_motion(3, 4, -1.0)
	_check(not bt.is_arm_switch_active(), "AUX ARM starts disarmed at -1.0")
	_send_motion(3, 4, 0.20) # below th_high
	_check(not bt.is_arm_switch_active(), "AUX ARM stays OFF below threshold_high (0.20)")
	_send_motion(3, 4, 0.65) # crosses th_high -> ON
	_check(bt.is_arm_switch_active() and _arm_signals == [true], "AUX ARM switches ON above threshold_high")
	_send_motion(3, 4, 0.0) # inside hysteresis deadband -> MUST stay ON
	_send_motion(3, 4, -0.10) # still above th_low (-0.15) -> MUST stay ON
	_check(bt.is_arm_switch_active() and _arm_signals == [true],
			"AUX ARM hysteresis holds ON cleanly inside deadband without chatter")
	_send_motion(3, 4, -0.25) # crosses below th_low -> OFF
	_check(not bt.is_arm_switch_active() and _arm_signals == [true, false],
			"AUX ARM disarms cleanly below threshold_low")

	# Auto-detect inverted analog AUX switch for deploy_payload (+1.0 resting -> -1.0 flipped)
	bt.set_capture_mode(true)
	_send_motion(3, 6, 1.0)
	bt.capture_baseline()
	_send_motion(3, 6, -1.0)
	var detected := bt.detect_action_input(0.45)
	_check(String(detected.get("type", "")) == "axis" and int(detected.get("index", -1)) == 6,
			"auto-detect captures flipped AUX axis 6")
	var bound_ok := bt.bind_action_axis_from_delta("deploy_payload", 6,
			float(detected["baseline"]), float(detected["value"]), false)
	bt.set_capture_mode(false)
	_check(bound_ok, "bind_action_axis_from_delta succeeds for inverted AUX switch")
	_received_actions.clear()
	_send_motion(3, 6, 1.0) # OFF
	_send_motion(3, 6, -0.9) # ON
	await get_tree().process_frame
	var fired_drop := false
	for ev in _received_actions:
		if ev["action"] == "deploy_payload" and ev["pressed"]:
			fired_drop = true
	_check(fired_drop, "inverted AUX axis 6 dispatches deploy_payload on flip")

	# Digital button auto-detect on RC transmitter (activate_payload -> button 12)
	bt.set_capture_mode(true)
	bt.capture_baseline()
	_send_button(3, 12, true)
	var det_btn := bt.detect_action_input(0.28)
	_check(String(det_btn.get("type", "")) == "button" and int(det_btn.get("index", -1)) == 12,
			"auto-detect captures digital BT button 12")
	bt.bind_action_button("activate_payload", 12, "", false)
	bt.set_capture_mode(false)
	_send_button(3, 12, false)

	# Regression 1: unipolar +1.0 -> 0.0 capture (e.g. RadioMaster Pocket ELRS BLE SD on axis 7)
	# MUST produce (-0.35 / -0.65, inv=true) so BOTH unipolar (1->0) and bipolar (1->-1) work cleanly.
	bt.bind_action_axis_from_delta("respawn", 7, 1.0, 0.0, false)
	var rb := bt.get_action_binding("respawn")
	_check(absf(float(rb.get("threshold_high", 0.0)) + 0.35) < 0.01
			and absf(float(rb.get("threshold_low", 0.0)) + 0.65) < 0.01
			and bool(rb.get("invert", false)),
			"unipolar +1.0 -> 0.0 respawn capture produces (-0.35 / -0.65, invert=true)")
	# Start already latched ON (0.0): first click (0.0 -> 1.0) MUST fire respawn immediately!
	_send_motion(3, 7, 0.0)
	bt._sync_initial_switch_states()
	_received_actions.clear()
	_send_motion(3, 7, 1.0) # unlatch click -> fires because started latched!
	await get_tree().process_frame
	var fired_respawn_unlatch := false
	for ev in _received_actions:
		if ev["action"] == "respawn" and ev["pressed"]:
			fired_respawn_unlatch = true
	_check(fired_respawn_unlatch, "latching respawn button starting ON fires on very first click (0.0 -> 1.0)")

	# Normal press (1.0 -> 0.0) fires respawn; immediate momentary release (<450ms) MUST NOT double-fire!
	_received_actions.clear()
	_send_motion(3, 7, 0.0) # ON -> fires
	_send_motion(3, 7, 1.0) # immediate release (<450ms) -> ignored
	await get_tree().process_frame
	var respawn_count := 0
	for ev in _received_actions:
		if ev["action"] == "respawn" and ev["pressed"]:
			respawn_count += 1
	_check(respawn_count == 1, "unipolar respawn press (1.0 -> 0.0) fires once and rapid release does not double-fire")

	# Safety: activate_payload (БЧ) and deploy_payload (СКИД) MUST NEVER fire on ON -> OFF release!
	bt.bind_action_axis("activate_payload", 5, 0.45, 0.15, false, "edge", false)
	_send_motion(3, 5, 1.0) # already ON
	bt._sync_initial_switch_states()
	_received_actions.clear()
	_send_motion(3, 5, 0.0) # ON -> OFF (3-pos middle) MUST reset without detonating!
	await get_tree().process_frame
	var accidental_wh := false
	for ev in _received_actions:
		if ev["action"] == "activate_payload" and ev["pressed"]:
			accidental_wh = true
	_check(not accidental_wh and not bt.is_action_active("activate_payload"),
			"activate_payload (БЧ) resets cleanly at 0.0 and NEVER fires on ON -> OFF")
	_received_actions.clear()
	_send_motion(3, 5, 1.0) # 0.0 -> +1.0 -> fires cleanly!
	await get_tree().process_frame
	var intentional_wh := false
	for ev in _received_actions:
		if ev["action"] == "activate_payload" and ev["pressed"]:
			intentional_wh = true
	_check(intentional_wh, "activate_payload (БЧ) fires cleanly on 0.0 -> +1.0 after 3-pos reset")

	# Regression 2: scroll wheel / dial on CH9-CH16 digital button starting HIGH (1 -> 0) MUST auto-detect
	# and fire in BOTH directions once settled (starting at 0 -> turning to 1 works on first turn!).
	_send_button(3, 1, true)
	bt.set_capture_mode(true)
	bt.capture_baseline()
	_send_button(3, 1, false)
	var det_wheel_btn := bt.detect_action_input(0.28)
	_check(String(det_wheel_btn.get("type", "")) == "button" and int(det_wheel_btn.get("index", -1)) == 1
			and bool(det_wheel_btn.get("invert", false)),
			"auto-detect captures scroll wheel / CH10 button transitioning 1 -> 0")
	bt.bind_action_button("cycle_video_mode", 1, "", false, bool(det_wheel_btn.get("invert", false)))
	bt.set_capture_mode(false)
	# Wheel currently left at 0 (latched ON): turning to 1 fires immediately!
	_received_actions.clear()
	_send_button(3, 1, true)
	await get_tree().process_frame
	var fired_wheel_dir1 := false
	for ev in _received_actions:
		if ev["action"] == "cycle_video_mode" and ev["pressed"]:
			fired_wheel_dir1 = true
	_check(fired_wheel_dir1, "scroll wheel button starting latched fires on first turn (0 -> 1)")
	_received_actions.clear()
	_send_button(3, 1, false)
	await get_tree().process_frame
	var fired_wheel_dir2 := false
	for ev in _received_actions:
		if ev["action"] == "cycle_video_mode" and ev["pressed"]:
			fired_wheel_dir2 = true
	_check(fired_wheel_dir2, "scroll wheel button also fires on return turn (1 -> 0)")

	# Regression 3: legacy v1 profile with broken inverted respawn (+0.25 / -0.15) auto-migrates to (-0.35 / -0.65)
	var v1_cfg := ConfigFile.new()
	var sec := "profile_legacy_v1_guid_elrs_1_0_0"
	v1_cfg.set_value("bluetooth", "version", 1)
	v1_cfg.set_value(sec, "name", "ELRS 1.0.0")
	v1_cfg.set_value(sec, "name_key", "elrs_1_0_0")
	v1_cfg.set_value(sec, "guid", "legacy_v1_guid")
	v1_cfg.set_value(sec, "is_gamepad_profile", false)
	v1_cfg.set_value(sec, "throttle_mode", "fpv_full")
	v1_cfg.set_value(sec, "stick_roll_axis", 0)
	v1_cfg.set_value(sec, "stick_pitch_axis", 1)
	v1_cfg.set_value(sec, "stick_throttle_axis", 4)
	v1_cfg.set_value(sec, "stick_yaw_axis", 5)
	v1_cfg.set_value(sec, "action_respawn_type", "axis")
	v1_cfg.set_value(sec, "action_respawn_index", 7)
	v1_cfg.set_value(sec, "action_respawn_th_high", 0.25)
	v1_cfg.set_value(sec, "action_respawn_th_low", -0.15)
	v1_cfg.set_value(sec, "action_respawn_invert", true)
	v1_cfg.set_value(sec, "action_respawn_mode", "edge")
	v1_cfg.set_value(sec, "action_activate_payload_type", "axis")
	v1_cfg.set_value(sec, "action_activate_payload_index", 2)
	v1_cfg.set_value(sec, "action_activate_payload_th_high", 0.20)
	v1_cfg.set_value(sec, "action_activate_payload_th_low", -0.20)
	v1_cfg.set_value(sec, "action_activate_payload_invert", false)
	v1_cfg.set_value(sec, "action_activate_payload_mode", "edge")
	v1_cfg.save(TEST_CFG)
	bt.simulate_device_connected(8, "ELRS 1.0.0", "legacy_v1_guid", {2: 0.0, 7: 1.0})
	var mig_r := bt.get_action_binding("respawn")
	var mig_a := bt.get_action_binding("activate_payload")
	_check(absf(float(mig_r.get("threshold_high", 0.0)) + 0.35) < 0.01
			and absf(float(mig_a.get("threshold_high", 0.0)) - 0.45) < 0.01,
			"v1 ELRS BLE profile auto-migrates inverted respawn (-0.35/-0.65) and 3-pos payload (0.45/0.15)")
	_received_actions.clear()
	_send_motion(8, 7, 0.0)
	await get_tree().process_frame
	var mig_respawn_fired := false
	for ev in _received_actions:
		if ev["action"] == "respawn" and ev["pressed"]:
			mig_respawn_fired = true
	_check(mig_respawn_fired, "migrated v1 respawn binding fires cleanly on 1.0 -> 0.0")
	# Restore Pocket device 3 for persistence test below
	bt.simulate_device_connected(3, "RadioMaster Pocket BT", "bt-rm-pocket-99", {
		0: 0.0, 1: 0.0, 2: -1.0, 3: 0.0, 4: -1.0, 5: -1.0, 6: 1.0,
	})


func _test_profile_persistence_and_reconnect() -> void:
	var bt := BluetoothControllerInput
	var elrs_snapshot := (GameSettings.hud_config.get("elrs_action_channels", {}) as Dictionary).duplicate(true)

	# Configure custom Pocket BT profile & save to user://qa_bt_controller_test.cfg
	bt.set_deadzone(0.06, false)
	bt.set_stick_invert("yaw", true, false)
	bt.set_stick_calibration("roll", -0.82, 0.76, 0.02, 0, false)
	bt.set_throttle_range_preset("fpv_unipolar", false)
	bt.bind_action_axis("arm", 4, 0.30, -0.20, false, "level", false)
	bt.bind_action_axis("deploy_payload", 6, 0.25, -0.15, true, "edge", false)
	bt.bind_action_button("activate_payload", 12, "edge", false)
	var err := bt.save_profile()
	_check(err == OK and FileAccess.file_exists(TEST_CFG), "Bluetooth profile saves to separate user:// config")

	# Disconnect and connect a totally different device first
	bt.simulate_device_disconnected(3)
	_check(not bt.is_active(), "disconnect clears active state")
	bt.simulate_device_connected(9, "Xbox Wireless Controller", "bt-xbox-guid-other")
	_check(bt.is_gamepad_profile and not bt.is_stick_inverted("yaw"),
			"different controller loads its own independent defaults")

	# Reconnect original controller by exact GUID -> all settings restored immediately
	bt.simulate_device_connected(1, "RadioMaster Pocket BT", "bt-rm-pocket-99", {2: 0.0, 4: -1.0, 6: 1.0})
	_check(absf(bt.deadzone - 0.06) < 0.001, "reconnect by GUID restores deadzone")
	_check(bt.is_stick_inverted("yaw"), "reconnect by GUID restores yaw inversion")
	_check(bt.throttle_mode == "fpv_full" and absf(float((bt.stick_config["throttle"] as Dictionary)["min"])) < 0.01,
			"reconnect by GUID restores unipolar FPV throttle range")
	_check(absf(float((bt.stick_config["roll"] as Dictionary)["min"]) + 0.82) < 0.001,
			"reconnect by GUID restores roll calibration min/max/center")
	var ab_drop := bt.get_action_binding("deploy_payload")
	var ab_wh := bt.get_action_binding("activate_payload")
	_check(String(ab_drop.get("type", "")) == "axis" and int(ab_drop.get("index", -1)) == 6 and bool(ab_drop.get("invert", false)),
			"reconnect by GUID restores AUX axis switch with inversion")
	_check(String(ab_wh.get("type", "")) == "button" and int(ab_wh.get("index", -1)) == 12,
			"reconnect by GUID restores digital button binding")

	# Reconnect same controller name with a DIFFERENT GUID (e.g. iOS/Windows BT re-pair)
	bt.simulate_device_disconnected()
	bt.simulate_device_connected(2, "RadioMaster Pocket BT", "bt-rm-pocket-new-guid-after-repair", {2: 0.0, 4: -1.0, 6: 1.0})
	_check(bt.is_stick_inverted("yaw") and int(bt.get_action_binding("activate_payload").get("index", -1)) == 12,
			"reconnect with new GUID falls back to saved profile by controller name")

	# Confirm ELRS config in GameSettings was completely untouched
	var elrs_after := (GameSettings.hud_config.get("elrs_action_channels", {}) as Dictionary)
	_check(elrs_after == elrs_snapshot, "ELRS config in GameSettings.hud_config is 100% untouched")


func _test_radio_touch_and_dual_payload_safety() -> void:
	var bt := BluetoothControllerInput
	var radio := RadioController.new()
	add_child(radio)
	await get_tree().process_frame

	bt.simulate_device_connected(4, "RadioMaster Pocket BT", "bt-radio-live-test", {
		0: 0.70, 1: -0.50, 2: 0.50, 3: -0.40, 4: -1.0,
	})
	bt.apply_fpv_aetr_preset(false)
	_send_motion(4, 0, 0.70) # roll right
	_send_motion(4, 1, 0.50) # pitch stick up -> -0.50 nose down
	_send_motion(4, 2, 0.50) # throttle ~74%
	_send_motion(4, 3, -0.40) # yaw left

	Global.menu_settings["touch_input_mode"] = "auto"
	TouchControls.set_enabled(true)
	_check(not TouchControls.touch_mode, "TouchControls auto-hides touch sticks when BT controller is connected")

	radio.read_input()
	_check(radio.input[0] > 0.68 and radio.input[1] < -0.35 and radio.input[2] > 0.65 and radio.input[3] < -0.45,
			"RadioController receives BT throttle/yaw/roll/pitch cleanly")

	# Disconnect BT -> touch mode returns automatically AND dual-mechanic / kamikaze touch buttons stay intact!
	bt.simulate_device_disconnected(4)
	await get_tree().process_frame
	_check(TouchControls.touch_mode, "BT disconnect restores TouchControls touch mode")

	# Verify dual-mechanic preset (has_drop + kamikaze) shows BOTH СКИД and БЧ buttons in touch mode
	Global.play_mode = Global.PlayMode.COMBAT
	var dual_idx := -1
	var kamikaze_idx := -1
	for idx in range(DroneCatalog.PRESETS.size()):
		var p: Dictionary = DroneCatalog.preset(idx)
		if DroneCatalog.is_uman(idx):
			continue
		if bool(p.get("has_drop", false)) and bool(p.get("kamikaze", false)) and dual_idx < 0:
			dual_idx = idx
		elif bool(p.get("kamikaze", false)) and not bool(p.get("has_drop", false)) and kamikaze_idx < 0:
			kamikaze_idx = idx

	if dual_idx >= 0:
		Global.drone_preset = dual_idx
		TouchControls.call("_sync_payload_buttons")
		var b_left := TouchControls.get("_drop_button") as Button
		var b_right := TouchControls.get("_drop_button_right") as Button
		_check(b_left != null and b_left.visible and b_right != null and b_right.visible,
				"dual-mechanic preset (has_drop + kamikaze) preserves BOTH СКИД and БЧ touch buttons")
	else:
		_check(true, "no dual-mechanic preset in catalog (skipped)")

	if kamikaze_idx >= 0:
		Global.drone_preset = kamikaze_idx
		TouchControls.call("_sync_payload_buttons")
		var b_wh := TouchControls.get("_drop_button") as Button
		_check(b_wh != null and b_wh.visible and (b_wh.text == "БЧ" or b_wh.text == "WH"),
				"kamikaze preset preserves БЧ touch button")

	TouchControls.set_enabled(false)
	radio.queue_free()
	await get_tree().process_frame


func _test_mobile_menu_bt_badge() -> void:
	var bt := BluetoothControllerInput
	bt.simulate_device_connected(5, "Xbox Wireless Controller", "bt-xbox-ui-test")
	var packed := load(MOBILE_MENU_SCENE) as PackedScene
	if packed == null:
		_check(false, "load MobileMenu.tscn")
		return
	var menu := packed.instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu.call("show_controls")
	await get_tree().process_frame
	menu.call("_update_status")
	menu.call("_process_controls_screen")

	var page_status: Label = menu.get("_source_status")
	var bt_hdr_lbl: Label = menu.get("_bt_status_label")
	var input_lbl: Label = menu.get("_input_label")
	var bt_panel: Control = menu.get("_bt_info_panel")
	_check(page_status != null and page_status.text.contains("Xbox"),
			"MobileMenu Radio Setup badge displays connected Bluetooth controller name")
	_check(bt_hdr_lbl != null and bt_hdr_lbl.text.contains("Xbox"),
			"MobileMenu dedicated BT header pill displays connected Bluetooth controller name")
	_check(input_lbl != null and input_lbl.text.contains("BT"),
			"MobileMenu input badge displays BT source")
	_check(bt_panel != null and bt_panel.visible,
			"MobileMenu shows Bluetooth quick-profile & throttle mode bar when BT is active")

	# Disconnected state MUST still keep BT card and BT header pill visible for iPhone & PC pairing
	bt.simulate_device_disconnected()
	await get_tree().process_frame
	menu.call("_update_status")
	menu.call("_process_controls_screen")
	_check(bt_panel != null and bt_panel.visible and bt_hdr_lbl != null and bt_hdr_lbl.text.contains("BT:"),
			"MobileMenu keeps Bluetooth pairing card and header pill visible while waiting for controller")

	# Distinct iOS GCController names with shared generic GUID must not collide
	var k1 := BluetoothControllerInput.build_profile_key("__GCMFi", "Xbox Wireless Controller")
	var k2 := BluetoothControllerInput.build_profile_key("__GCMFi", "DualSense Wireless Controller")
	_check(k1 != k2, "distinct iOS GCController names keep separate profile keys even with shared GUID")

	menu.queue_free()
	await get_tree().process_frame


func _test_ingame_airport_actions_and_pause_isolation() -> void:
	var bt := BluetoothControllerInput
	var orig_vm := int(Graphics.fpv_video_mode)
	var orig_weapon := str(Global.get_drone_weapon())
	var orig_mission := Global.combat_mission

	# Configure an exact RadioMaster Pocket ELRS BLE HID layout on device 0
	bt.simulate_device_connected(0, "ELRS 1.0.0", "bt-ingame-airport-test", {
		0: 0.0, 1: 0.0, 2: -1.0, 3: 0.0, 4: -1.0, 5: 0.0, 6: 0.0, 7: 1.0,
	})
	bt.set_stick_axis("roll", 0, false)
	bt.set_stick_axis("pitch", 1, false)
	bt.set_stick_axis("throttle", 4, false)
	bt.set_stick_axis("yaw", 5, false)
	bt.bind_action_axis("arm", 3, 0.45, 0.15, false, "level", false)
	bt.bind_action_axis("deploy_payload", 6, 0.45, 0.15, false, "edge", false)
	bt.bind_action_axis("activate_payload", 2, 0.45, 0.15, false, "edge", false)
	bt.bind_action_axis_from_delta("respawn", 7, 1.0, 0.0, false)
	bt.bind_action_button("fire_weapon", 0, "level", false, false)
	bt.bind_action_button("cycle_video_mode", 1, "edge", false, true)
	bt.bind_action_button("pause_menu", 7, "edge", false, false)

	# Load real AirportLevel (Combat Mission 1) as child to test BigLevel + Level + PauseMenu!
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	# Pick a drop-capable preset first to test physical DROP + ARM + VIDEO + RESPAWN + PAUSE
	var drop_preset := -1
	for idx in range(DroneCatalog.PRESETS.size()):
		var p: Dictionary = DroneCatalog.preset(idx)
		if not DroneCatalog.is_uman(idx) and bool(p.get("has_drop", false)) and bool(p.get("combat", false)):
			drop_preset = idx
			break
	Global.drone_preset = drop_preset if drop_preset >= 0 else 0
	Global.menu_settings["drone_weapon"] = "none"
	Graphics.set_fpv_video_mode(1)

	var packed := load("res://sceneries/AirportLevel.tscn") as PackedScene
	if packed == null:
		_check(false, "load AirportLevel.tscn for in-game Bluetooth test")
		return
	var lvl := packed.instantiate()
	add_child(lvl)
	for _i in range(20):
		await get_tree().physics_frame
	if lvl.has_method("force_close_operator_launch"):
		lvl.call("force_close_operator_launch", true)
	for _i in range(5):
		await get_tree().physics_frame

	# 1. ARM via raw InputEventJoypadMotion on axis 3
	var drone := lvl.get_node_or_null("Drone")
	var fc = drone.get("flight_controller") if drone != null else null
	if fc != null and fc.has_method("set_require_disarm_before_arm"):
		fc.call("set_require_disarm_before_arm", false)
	var ev_arm := InputEventJoypadMotion.new()
	ev_arm.device = 0; ev_arm.axis = 3; ev_arm.axis_value = 1.0
	Input.parse_input_event(ev_arm)
	for _i in range(3):
		await get_tree().physics_frame
	_check(fc != null and bool(fc.get("state_armed")),
			"in-game AirportLevel: BT axis 3 arms the drone cleanly")

	# 2. cycle_video_mode via S1 wheel (button 1, invert=true) MUST step by EXACTLY +1 (not +2!)
	var vm0 := int(Graphics.fpv_video_mode)
	var ev_w0 := InputEventJoypadButton.new()
	ev_w0.device = 0; ev_w0.button_index = 1; ev_w0.pressed = true
	Input.parse_input_event(ev_w0)
	await get_tree().process_frame
	await get_tree().process_frame
	var vm1 := int(Graphics.fpv_video_mode)
	var ev_w1 := InputEventJoypadButton.new()
	ev_w1.device = 0; ev_w1.button_index = 1; ev_w1.pressed = false
	Input.parse_input_event(ev_w1)
	await get_tree().process_frame
	await get_tree().process_frame
	var vm2 := int(Graphics.fpv_video_mode)
	_check(((vm1 - vm0 + 4) % 4) == 1 and ((vm2 - vm1 + 4) % 4) == 1,
			"in-game AirportLevel: cycle_video_mode steps by EXACTLY +1 (no double-fire) in both wheel directions")

	# 3. Raw BT button 4 (default InputMap pause_menu) MUST NOT hijack PauseMenu when unbound on BT!
	var pm = lvl.get("pause_menu")
	var ev_raw_b4 := InputEventJoypadButton.new()
	ev_raw_b4.device = 0; ev_raw_b4.button_index = 4; ev_raw_b4.pressed = true
	Input.parse_input_event(ev_raw_b4)
	await get_tree().process_frame
	_check(not get_tree().paused and (pm == null or not pm.visible),
			"in-game PauseMenu ignores unbound raw BT button 4 (Back)")
	var ev_raw_b4_up := InputEventJoypadButton.new()
	ev_raw_b4_up.device = 0; ev_raw_b4_up.button_index = 4; ev_raw_b4_up.pressed = false
	Input.parse_input_event(ev_raw_b4_up)
	await get_tree().process_frame

	# 4. Physical DROP (axis 6 -> 1.0) drops real payload on drop-capable drone when airborne
	if drop_preset >= 0 and drone != null:
		drone.global_position.y += 14.0
		await get_tree().physics_frame
		var cs := lvl.get_node_or_null("CombatSystem")
		var ammo_before := int(cs.get("ammo")) if cs != null else 0
		var ev_drop := InputEventJoypadMotion.new()
		ev_drop.device = 0; ev_drop.axis = 6; ev_drop.axis_value = 1.0
		Input.parse_input_event(ev_drop)
		for _i in range(3):
			await get_tree().physics_frame
		var ammo_after := int(cs.get("ammo")) if cs != null else 0
		_check(ammo_before > 0 and ammo_after == ammo_before - 1,
				"in-game AirportLevel: BT deploy_payload (axis 6) drops bomb and decrements CombatSystem ammo")

	# 5. Respawn via SD latching button (axis 7: 1.0 -> 0.0) increments _respawn_seq!
	var rseq0 := int(lvl.get("_respawn_seq"))
	var ev_resp := InputEventJoypadMotion.new()
	ev_resp.device = 0; ev_resp.axis = 7; ev_resp.axis_value = 0.0
	Input.parse_input_event(ev_resp)
	for _i in range(4):
		await get_tree().physics_frame
	_check(int(lvl.get("_respawn_seq")) == rseq0 + 1,
			"in-game AirportLevel: BT respawn (axis 7, 1.0 -> 0.0) triggers request_respawn()")

	lvl.queue_free()
	await get_tree().process_frame
	Graphics.set_fpv_video_mode(orig_vm)
	Global.menu_settings["drone_weapon"] = orig_weapon
	Global.combat_mission = orig_mission
