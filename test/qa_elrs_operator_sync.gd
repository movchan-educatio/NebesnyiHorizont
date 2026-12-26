extends Node

## End-to-end regression test for ExpressLRS Wi-Fi UDP 11000 reception,
## single-source-of-truth ELRS UI status badges in MobileMenu, and live-signal
## gating + channel/ARM handling in OperatorLaunchController.

const MOBILE_MENU_SCENE := "res://GUI/mobile/MobileMenu.tscn"
const RUINS_LEVEL_SCENE := "res://sceneries/RuinsLevel.tscn"
const OperatorLaunchScript := preload("res://scripts/util/operator_launch_controller.gd")

var _failures := 0
var _saved_mode := "auto"
var _saved_channels := PackedFloat32Array()
var _saved_map := {}
var _saved_actions := {}
var _saved_valid := false
var _saved_ip := ""


func _check(ok: bool, label: String) -> void:
	print("[ELRS_SYNC] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1


func _build_elrs_packet(roll: float, pitch: float, throttle01: float, yaw: float,
		arm_on: bool = false) -> PackedByteArray:
	var packet := PackedByteArray([1, 16])
	var values := [
		clampi(roundi(16384.0 + roll * 16384.0), 0, 32767),
		clampi(roundi(16384.0 - pitch * 16384.0), 0, 32767),
		clampi(roundi(throttle01 * 32767.0), 0, 32767),
		clampi(roundi(16384.0 + yaw * 16384.0), 0, 32767),
		28000 if arm_on else 4000,
	]
	while values.size() < 16:
		values.append(16384)
	for raw in values:
		packet.append(raw & 0xFF)
		packet.append((raw >> 8) & 0xFF)
	return packet


func _send_udp(payload: PackedByteArray) -> bool:
	var sender := PacketPeerUDP.new()
	var err := sender.connect_to_host("127.0.0.1", ElrsWifiInput.UDP_PORT)
	if err != OK:
		sender.close()
		return false
	err = sender.put_packet(payload)
	sender.close()
	return err == OK


func _ready() -> void:
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	OS.set_environment("DRONE_OPERATOR_LAUNCH", "1")
	call_deferred("_run")


func _run() -> void:
	_saved_mode = str(Global.menu_settings.get("touch_input_mode", "auto"))
	_saved_channels = ElrsWifiInput.channels.duplicate()
	_saved_map = ElrsWifiInput.channel_map.duplicate(true)
	_saved_actions = ElrsWifiInput.action_channels.duplicate(true)
	_saved_valid = ElrsWifiInput.valid
	_saved_ip = ElrsWifiInput.module_ip

	Controls.stick_smoothing = 0.0
	Controls.active_device = -1
	MobileInput.calibration.clear()
	ElrsWifiInput.channel_map = {"roll": 0, "pitch": 1, "throttle": 2, "yaw": 3}
	ElrsWifiInput.action_channels["arm"] = 4
	ElrsWifiInput.action_channels["toggle_arm"] = 4
	ElrsWifiInput.arm_channel = 4
	ElrsWifiInput.invert_roll = false
	ElrsWifiInput.invert_pitch = false
	ElrsWifiInput.invert_yaw = false
	ElrsWifiInput.invert_throttle = false
	Global.menu_settings["touch_input_mode"] = "auto"

	await _test_udp_and_http_status_truth()
	await _test_mobile_menu_badges_sync()
	await _test_operator_launch_elrs_and_touch_fallback()

	# Restore clean state
	ElrsWifiInput._mark_stream_lost()
	ElrsWifiInput.channels = _saved_channels
	ElrsWifiInput.channel_map = _saved_map
	ElrsWifiInput.action_channels = _saved_actions
	ElrsWifiInput.valid = _saved_valid
	ElrsWifiInput.module_ip = _saved_ip
	Global.menu_settings["touch_input_mode"] = _saved_mode
	print("[ELRS_SYNC] failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _test_udp_and_http_status_truth() -> void:
	ElrsWifiInput.ensure_started(false)
	ElrsWifiInput._mark_stream_lost()
	ElrsWifiInput.module_ip = ""

	# 1. HTTP 200 OK without UDP packets MUST NOT report CONNECTED or active stream.
	ElrsWifiInput._pending_ip = "10.0.0.1"
	ElrsWifiInput._http_busy = true
	ElrsWifiInput._on_http_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	var info_wait: Dictionary = ElrsWifiInput.get_display_status(false)
	_check(not ElrsWifiInput.is_stream_active(), "HTTP 200 OK alone does not mark stream active")
	_check(not bool(info_wait.get("active", true)) and str(info_wait.get("state", "")) == "waiting",
			"HTTP 200 OK without UDP reports waiting state")
	_check(str(info_wait.get("text", "")).find("ПІДКЛЮЧЕНО") < 0,
			"HTTP 200 OK without UDP never says ПІДКЛЮЧЕНО")

	# 2. Real loopback UDP beacon -> get_packet() before get_packet_ip() captures sender IP.
	ElrsWifiInput.module_ip = ""
	var sent_beacon := _send_udp("ELRS".to_utf8_buffer())
	await get_tree().process_frame
	ElrsWifiInput.poll_now()
	_check(sent_beacon and ElrsWifiInput.module_ip == "127.0.0.1",
			"real UDP beacon extracts sender IP (get_packet before get_packet_ip)")

	# 3. Real loopback UDP channel frame activates live stream and reads axes.
	var frame := _build_elrs_packet(0.65, -0.50, 0.50, -0.40, false)
	var sent_frame := _send_udp(frame)
	await get_tree().process_frame
	ElrsWifiInput.poll_now()
	var info_live: Dictionary = ElrsWifiInput.get_display_status(false)
	_check(sent_frame and ElrsWifiInput.is_stream_active(),
			"real UDP 11000 channel frame activates is_stream_active()")
	_check(bool(info_live.get("active", false)) and str(info_live.get("text", "")).find("127.0.0.1") >= 0,
			"live UDP stream updates unified display status with IP")
	_check(absf(ElrsWifiInput.roll() - 0.65) < 0.05 and absf(ElrsWifiInput.pitch() - (-0.50)) < 0.05
			and absf(ElrsWifiInput.yaw() - (-0.40)) < 0.05 and absf(ElrsWifiInput.throttle() - 0.50) < 0.05,
			"live UDP channel values map accurately to roll/pitch/throttle/yaw")


func _test_mobile_menu_badges_sync() -> void:
	var packed := load(MOBILE_MENU_SCENE) as PackedScene
	if packed == null:
		_check(false, "load MobileMenu.tscn")
		return
	var menu := packed.instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu.call("show_controls")
	await get_tree().process_frame

	var top_elrs: Label = menu.get("_elrs_label")
	var page_elrs: Label = menu.get("_source_status")
	var input_lbl: Label = menu.get("_input_label")

	# Case 1: HTTP 200 OK received, zero UDP frames -> both badges match and stay waiting, input = TOUCH.
	Global.menu_settings["touch_input_mode"] = "auto"
	ElrsWifiInput._mark_stream_lost()
	ElrsWifiInput._pending_ip = "10.0.0.1"
	ElrsWifiInput._http_busy = true
	ElrsWifiInput._on_http_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	menu.call("_update_status")
	_check(top_elrs != null and page_elrs != null and top_elrs.text == page_elrs.text,
			"top ELRS badge and Radio Setup badge show identical text while waiting")
	_check(top_elrs != null and top_elrs.text.find("ОЧІКУВАННЯ") >= 0,
			"waiting badges report ОЧІКУВАННЯ instead of false ПІДКЛЮЧЕНО")
	_check(input_lbl != null and input_lbl.text.find("СЕНСОР") >= 0,
			"input badge stays СЕНСОР when no live UDP packets arrive")

	# Case 2: Live UDP packets arrive -> both badges show connected/live, input auto-switches to ELRS.
	_send_udp(_build_elrs_packet(0.75, -0.35, 0.60, 0.25, false))
	await get_tree().process_frame
	ElrsWifiInput.poll_now()
	menu.call("_update_status")
	menu.call("_process_controls_screen")
	var bars: Dictionary = menu.get("_channel_bars")
	var roll_bar: ProgressBar = bars.get("roll") as ProgressBar
	_check(top_elrs != null and page_elrs != null and top_elrs.text == page_elrs.text
			and top_elrs.text.find("ПІДКЛЮЧЕНО") >= 0,
			"live ELRS stream synchronizes both badges to ПІДКЛЮЧЕНО")
	_check(input_lbl != null and input_lbl.text.find("ELRS") >= 0,
			"live ELRS stream automatically switches input indicator to ELRS")
	_check(roll_bar != null and roll_bar.value > 0.6,
			"Radio Setup live roll bar reflects incoming UDP stick value")

	# Case 3: Manual touch mode respected even while ELRS streams.
	Global.menu_settings["touch_input_mode"] = "touch"
	menu.call("_update_status")
	_check(input_lbl != null and input_lbl.text.find("СЕНСОР") >= 0,
			"manual touch mode keeps ВХІД: СЕНСОР even with live ELRS")
	Global.menu_settings["touch_input_mode"] = "auto"

	# Case 4: Stream lost -> both badges drop cleanly and ARM action is released.
	_send_udp(_build_elrs_packet(0.0, 0.0, 0.0, 0.0, true))
	await get_tree().process_frame
	ElrsWifiInput.poll_now()
	ElrsWifiInput._last_frame_ms = Time.get_ticks_msec() - 65000
	ElrsWifiInput._process(0.01)
	menu.call("_update_status")
	_check(not ElrsWifiInput.is_stream_active() and not Input.is_action_pressed("arm"),
			"stale disconnect clears live state and releases ARM action")
	_check(top_elrs != null and page_elrs != null and top_elrs.text == page_elrs.text
			and input_lbl != null and input_lbl.text.find("СЕНСОР") >= 0,
			"stale disconnect synchronizes badges and restores СЕНСОР")

	menu.queue_free()
	await get_tree().process_frame


func _test_operator_launch_elrs_and_touch_fallback() -> void:
	Global.play_mode = Global.PlayMode.COMBAT
	Global.game_mode = Global.GameMode.FREE
	Global.combat_training = false
	Global.special_mission = 0
	Global.combat_mission = 1
	Global.drone_preset = 0
	Global.menu_settings["operator_first_person_launch"] = true
	Global.menu_settings["touch_input_mode"] = "controller"
	ElrsWifiInput._mark_stream_lost()
	Controls.active_device = -1

	var packed := load(RUINS_LEVEL_SCENE) as PackedScene
	if packed == null:
		_check(false, "load RuinsLevel.tscn")
		return
	var lvl := packed.instantiate() as Node3D
	add_child(lvl)
	for _i in range(45):
		await get_tree().physics_frame
		await get_tree().process_frame
		if lvl.get("is_level_ready") == true:
			break
	await get_tree().physics_frame
	await get_tree().process_frame

	var op := lvl.get_node_or_null("OperatorLaunchController")
	_check(op != null and bool(lvl.call("is_operator_launch_active")),
			"OperatorLaunchController active in Ruins combat mission")
	if op == null:
		lvl.queue_free()
		return

	var walk_ctrl: Control = op.get("_walk_stick_ctrl") as Control
	var place_btn: Button = op.get("_place_btn") as Button
	var hint_panel: Control = op.get("_controller_hint_panel") as Control

	# A: Even with touch_input_mode='controller', NO live signal -> touch controls stay visible!
	op.call("refresh_input_mode_ui")
	_check(not bool(op.call("is_controller_mode_active")),
			"operator does NOT enter controller-only UI without live radio signal")
	_check(walk_ctrl != null and walk_ctrl.visible and place_btn != null and place_btn.visible
			and hint_panel != null and not hint_panel.visible,
			"touch walk stick and Place Drone button remain visible without live signal")

	# B: Live ELRS UDP frames arrive -> operator switches to controller mode and reads sticks + ARM.
	Global.menu_settings["touch_input_mode"] = "auto"
	_send_udp(_build_elrs_packet(0.0, 0.0, 0.50, 0.0, false))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_send_udp(_build_elrs_packet(0.60, -0.45, 0.85, 0.55, false))
	await get_tree().physics_frame
	await get_tree().physics_frame

	var sticks: Dictionary = op.call("_read_controller_sticks")
	var move_v: Vector2 = sticks.get("move", Vector2.ZERO)
	var look_v: Vector2 = sticks.get("look", Vector2.ZERO)
	_check(bool(op.call("is_controller_mode_active")),
			"operator activates controller mode when live ELRS packets arrive")
	_check(walk_ctrl != null and not walk_ctrl.visible and place_btn != null and not place_btn.visible
			and hint_panel != null and hint_panel.visible,
			"operator hides touch walk/place and shows controller hint with live ELRS")
	_check(bool(sticks.get("active", false)) and move_v.x > 0.2 and move_v.y < -0.2
			and look_v.x > 0.2 and look_v.y < -0.2,
			"operator reads live ELRS walk (yaw/throttle) and look (roll/pitch) channels")

	# C: Stream drops during operator phase -> touch controls automatically reappear!
	ElrsWifiInput._last_frame_ms = Time.get_ticks_msec() - 5000
	await get_tree().physics_frame
	_check(not bool(op.call("is_controller_mode_active"))
			and walk_ctrl != null and walk_ctrl.visible and place_btn != null and place_btn.visible,
			"losing ELRS packets during operator phase automatically restores touch controls")

	# D: Live ELRS returns -> 1st ARM places drone on valid spot, motors stay disarmed until DISARM->ARM.
	_send_udp(_build_elrs_packet(0.0, 0.0, 0.0, 0.0, false))
	await get_tree().physics_frame
	var body: Node3D = op.get("_operator_body") as Node3D
	var spot := (body.global_position if body != null else Vector3.ZERO) + Vector3(0.0, 0.0, -2.0)
	op.call("force_set_preview_for_qa", spot, Vector3.UP, true)
	_send_udp(_build_elrs_packet(0.0, 0.0, 0.0, 0.0, true))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var drone: Node = lvl.get_node_or_null("Drone")
	var fc: Node = drone.get("flight_controller") if drone != null else null
	_check(int(op.call("get_state")) == OperatorLaunchScript.State.PLACING_AND_GOGGLES,
			"1st ELRS ARM switch triggers drone placement in operator phase")
	_check(fc != null and not bool(fc.get("state_armed")),
			"drone motors remain disarmed during operator placement")

	lvl.queue_free()
	for _j in range(4):
		await get_tree().process_frame
