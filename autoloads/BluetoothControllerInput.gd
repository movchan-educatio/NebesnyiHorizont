extends Node

## Isolated Bluetooth / HID game controller & FPV transmitter input layer.
##
## Mirrors the ElrsWifiInput axis, switch, hysteresis, arming, auto-detect, and
## calibration semantics on top of Godot 4.8's standard joypad stack
## (Input.get_connected_joypads, Input.joy_connection_changed,
## InputEventJoypadMotion, InputEventJoypadButton) for iOS (GCController) and PC.
##
## Strictly isolated from ElrsWifiInput:
##   - Separate persistence file: user://bluetooth_controller.cfg (keyed by GUID/name)
##   - Zero allocations inside _input() and _physics_process() hot paths
##   - Yields automatically whenever an active ELRS Wi-Fi stream is present

signal status_changed(text: String)
signal connection_changed(active: bool)
signal arm_state_changed(armed: bool)
signal profile_changed(profile_key: String)
signal action_triggered(action: String, active: bool)

const CONFIG_VERSION := 2
const DEFAULT_CONFIG_PATH := "user://bluetooth_controller.cfg"

const AXIS_COUNT := 16
const BUTTON_COUNT := 64

## Jitter-only floor matching ElrsWifiInput.AXIS_DEADBAND.
const AXIS_DEADBAND := 0.004
const DEFAULT_DEADZONE := 0.02
## Bottom deadband on unipolar FPV throttle so idle never fails THROTTLE_HIGH.
const THROTTLE_BOTTOM_DEADBAND := 0.035
const ASSIST_HOVER_THROTTLE := 0.45

## Default switch hysteresis in normalized -1..+1 axis space.
## Matches ElrsWifiInput's 18000 / 14000 hysteresis (~+0.10 / -0.15) with safe
## margin for Bluetooth ADC noise.
const DEFAULT_BIPOLAR_HIGH := 0.25
const DEFAULT_BIPOLAR_LOW := -0.15
## Dual-compatible positive switch thresholds (work cleanly on BOTH unipolar
## 0..+1 HID axes and bipolar -1..+1 / 3-pos -1/0/+1 switches without sticking ON at 0.0).
const DEFAULT_SWITCH_HIGH := 0.45
const DEFAULT_SWITCH_LOW := 0.15
## Unipolar/bipolar inverted rest-at-+1 thresholds (+1.0 = OFF, 0.0 or -1.0 = ON).
const DEFAULT_UNIPOLAR_INV_HIGH := -0.35
const DEFAULT_UNIPOLAR_INV_LOW := -0.65
const DEFAULT_TRIGGER_HIGH := 0.55
const DEFAULT_TRIGGER_LOW := 0.35

## One-shot utility/UI pulse actions that can safely fire on either transition of
## an RC transmitter's latching push-push button (e.g. SD) or scroll wheel (e.g. S1)
## once held past debounce. Never includes weapon/payload/arm actions.
const LATCHING_PULSE_ACTIONS := [
	"respawn",
	"cycle_video_mode",
	"cycle_flight_modes",
	"toggle_weather",
	"toggle_osd",
	"toggle_fpv_effects",
	"pause_menu",
]
const LATCHING_AXIS_RETRIGGER_MS := 450
const LATCHING_INV_BTN_RETRIGGER_MS := 250

const BIND_NONE := 0
const BIND_BUTTON := 1
const BIND_AXIS := 2

const MODE_EDGE := 0
const MODE_LEVEL := 1
const MODE_TOGGLE := 2

const STICKS := ["roll", "pitch", "throttle", "yaw"]

const ALL_ACTIONS := [
	"arm",
	"toggle_arm",
	"deploy_payload",
	"activate_payload",
	"fire_weapon",
	"cycle_flight_modes",
	"mode_turtle",
	"mode_angle",
	"mode_horizon",
	"mode_speed",
	"mode_position",
	"mode_launch",
	"altitude_hold",
	"cycle_video_mode",
	"respawn",
	"toggle_weather",
	"pause_menu",
	"toggle_osd",
	"toggle_fpv_effects",
]

const HELD_ACTIONS := [
	"fire_weapon",
	"altitude_hold",
	"mode_turtle",
	"mode_angle",
	"mode_horizon",
	"mode_speed",
	"mode_position",
	"mode_launch",
]

const RC_NAME_KEYWORDS := [
	"edgetx", "opentx", "radiomaster", "pocket", "boxer", "zorro",
	"tx16", "tx12", "jumper", "tbs", "tango", "mambo", "frsky",
	"betafpv", "elrs", "expresslrs", "commando", "iflight", "flysky",
	"crossfire", "rc transmitter", "fpv", "taranis", "horus", "spektrum",
]

const GAMEPAD_NAME_KEYWORDS := [
	"xbox", "playstation", "dualshock", "dualsense", "wireless controller",
	"mfi", "gamepad", "switch", "pro controller", "joy-con", "8bitdo",
	"backbone", "kishi", "nimbus", "steelseries", "logitech", "stadia",
	"luna", "razer", "gamesir", "gulikit", "flydigi",
]

## Configurable persistence path (overridable by headless tests).
var config_path: String = DEFAULT_CONFIG_PATH

var active_device: int = -1
var connected: bool = false
var device_name: String = ""
var device_guid: String = ""
var profile_key: String = ""
var status_text: String = "BT: НЕ ПІДКЛЮЧЕНО"

var is_gamepad_profile: bool = true
## "auto" | "fpv_full" | "gamepad_centered"
var throttle_mode: String = "auto"
var deadzone: float = DEFAULT_DEADZONE

## Stick calibration & mapping:
##   stick_name -> { "axis": int, "min": float, "max": float, "center": float,
##                   "invert": bool, "calibrated": bool }
var stick_config: Dictionary = {}

## Action bindings:
##   action_name -> { "type": "none"|"button"|"axis", "index": int,
##                    "threshold_high": float, "threshold_low": float,
##                    "invert": bool, "mode": "edge"|"level"|"toggle" }
var action_bindings: Dictionary = {}

## While true (e.g. during UI Auto-Detect capture), raw events update baselines
## and live monitors without firing gameplay actions.
var capture_mode: bool = false

## Pre-allocated zero-GC hot-path buffers.
var _raw_axes := PackedFloat32Array()
var _raw_buttons := PackedByteArray()
var _baseline_axes := PackedFloat32Array()
var _baseline_buttons := PackedByteArray()

## Cached flat stick parameters for zero-lookup physics ticks.
var _roll_axis: int = JOY_AXIS_RIGHT_X
var _roll_min: float = -1.0
var _roll_max: float = 1.0
var _roll_center: float = 0.0
var _roll_inv: bool = false

var _pitch_axis: int = JOY_AXIS_RIGHT_Y
var _pitch_min: float = -1.0
var _pitch_max: float = 1.0
var _pitch_center: float = 0.0
var _pitch_inv: bool = false

var _throttle_axis: int = JOY_AXIS_LEFT_Y
var _throttle_min: float = 1.0
var _throttle_max: float = -1.0
var _throttle_center: float = 0.0
var _throttle_inv: bool = false

var _yaw_axis: int = JOY_AXIS_LEFT_X
var _yaw_min: float = -1.0
var _yaw_max: float = 1.0
var _yaw_center: float = 0.0
var _yaw_inv: bool = false

## Cached flat active action table for zero-allocation event/tick evaluation.
var _bound_count: int = 0
var _bound_actions: Array[String] = []
var _bound_type := PackedInt32Array()
var _bound_index := PackedInt32Array()
var _bound_th_high := PackedFloat32Array()
var _bound_th_low := PackedFloat32Array()
var _bound_invert := PackedByteArray()
var _bound_mode := PackedInt32Array()
var _bound_state := PackedByteArray()
var _bound_last_on_msec := PackedInt64Array()
var _bound_latch_pulse := PackedByteArray()

var _armed_level_state: bool = false
var _detected_throttle_centered: bool = true
var _hardware_connected: bool = false
var _elrs_node: Node = null
var _preferred_guid: String = ""
var _last_event_usec: int = -1
var _hotplug_scan_accum: float = 0.0
var _last_pressed_button: int = -1
var _in_input_callback: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -110
	_raw_axes.resize(AXIS_COUNT)
	_raw_axes.fill(0.0)
	_raw_buttons.resize(BUTTON_COUNT)
	_raw_buttons.fill(0)
	_baseline_axes.resize(AXIS_COUNT)
	_baseline_axes.fill(0.0)
	_baseline_buttons.resize(BUTTON_COUNT)
	_baseline_buttons.fill(0)
	_reset_to_default_structures(true)
	_elrs_node = get_node_or_null("/root/ElrsWifiInput")
	_load_global_prefs()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	set_process(true)
	set_process_input(true)
	set_physics_process(true)
	refresh_connected_devices()


func _notification(what: int) -> void:
	# iOS: when returning from Settings -> Bluetooth after pairing a GCController,
	# rescan immediately so the controller becomes live on the very first frame.
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		call_deferred("scan_now")


func _process(delta: float) -> void:
	# Low-frequency (1 Hz) hot-plug watchdog so BLE HID transmitters (e.g.
	# ExpressLRS BLE Joystick waking from sleep on Windows/iOS) are discovered
	# immediately even if the OS delays or omits a joy_connection_changed event.
	_hotplug_scan_accum += delta
	if _hotplug_scan_accum < 1.0:
		return
	_hotplug_scan_accum = 0.0
	if connected and not _hardware_connected:
		return
	var pads := Input.get_connected_joypads()
	if connected and _hardware_connected:
		if not pads.has(active_device):
			_deactivate_device(true)
			if not pads.is_empty():
				var next_dev := _pick_preferred_device(pads)
				_activate_device(next_dev, Input.get_joy_name(next_dev), Input.get_joy_guid(next_dev), true)
	elif not pads.is_empty():
		var pick := _pick_preferred_device(pads)
		_activate_device(pick, Input.get_joy_name(pick), Input.get_joy_guid(pick), true)


## Immediate manual rescan of connected Bluetooth/HID controllers.
func scan_now() -> bool:
	_hotplug_scan_accum = 0.0
	refresh_connected_devices()
	emit_signal("status_changed", status_text)
	return is_active()


## Opens OS Bluetooth settings on desktop platforms so the pilot can pair or
## reconnect a Bluetooth gamepad / ELRS BLE Joystick in one click.
func open_system_bluetooth_settings() -> bool:
	var os_name := OS.get_name()
	if os_name == "Windows":
		return OS.shell_open("ms-settings:bluetooth") == OK
	if os_name == "macOS":
		return OS.shell_open("x-apple.systempreferences:com.apple.BluetoothSettings") == OK
	return false


## Compact live readout of raw axes & pressed buttons for setup diagnostics.
func get_live_diagnostic_text(english: bool = false) -> String:
	if not is_active():
		return "No active Bluetooth/HID signal" if english else "Немає активного сигналу Bluetooth/HID"
	var parts := PackedStringArray()
	for ax in range(8):
		parts.append("A%d:%+.2f" % [ax + 1, _raw_axes[ax]])
	var active_btns := PackedStringArray()
	for b in range(mini(BUTTON_COUNT, 24)):
		if _raw_buttons[b] != 0:
			active_btns.append(button_short_name(b))
	var btn_str := ",".join(active_btns) if not active_btns.is_empty() \
			else (button_short_name(_last_pressed_button) if _last_pressed_button >= 0 else "—")
	return "%s  |  %s: %s" % [" ".join(parts), "BTN" if english else "КН", btn_str]


# ------------------------------------------------------------------ Hot-Plug

func _on_joy_connection_changed(device: int, is_connected_now: bool) -> void:
	if is_connected_now:
		# Prefer newly connected device if none active, or if it matches preferred GUID.
		if not connected or active_device < 0 \
				or (not _preferred_guid.is_empty() and Input.get_joy_guid(device) == _preferred_guid):
			_activate_device(device, Input.get_joy_name(device), Input.get_joy_guid(device), true)
		else:
			emit_signal("status_changed", status_text)
	else:
		if device == active_device:
			_deactivate_device(true)
			var pads := Input.get_connected_joypads()
			if not pads.is_empty():
				var next_dev := _pick_preferred_device(pads)
				_activate_device(next_dev, Input.get_joy_name(next_dev), Input.get_joy_guid(next_dev), true)


func refresh_connected_devices() -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		if _hardware_connected:
			_deactivate_device(true)
		return
	if connected and _hardware_connected and pads.has(active_device):
		return
	var pick := _pick_preferred_device(pads)
	_activate_device(pick, Input.get_joy_name(pick), Input.get_joy_guid(pick), true)


func select_device(device: int) -> bool:
	var pads := Input.get_connected_joypads()
	if not pads.has(device):
		return false
	if connected and _hardware_connected and active_device == device:
		return true
	_preferred_guid = Input.get_joy_guid(device)
	_activate_device(device, Input.get_joy_name(device), _preferred_guid, true)
	return true


## Test/virtual hook: connect a controller identity without requiring OS USB/BT hardware.
func simulate_device_connected(device: int, p_name: String, p_guid: String = "",
		initial_axes: Dictionary = {}) -> void:
	_activate_device(device, p_name, p_guid, false)
	for ax_key in initial_axes.keys():
		var ax := int(ax_key)
		if ax >= 0 and ax < AXIS_COUNT:
			_raw_axes[ax] = clampf(float(initial_axes[ax_key]), -1.0, 1.0)
	_update_auto_throttle_detection()
	_sync_initial_switch_states()


func simulate_device_disconnected(device: int = -1) -> void:
	if device < 0 or device == active_device:
		_deactivate_device(false)


func _pick_preferred_device(pads: Array[int]) -> int:
	if not _preferred_guid.is_empty():
		for dev in pads:
			if Input.get_joy_guid(dev) == _preferred_guid:
				return dev
	return pads[0]


func _activate_device(device: int, p_name: String, p_guid: String, from_hardware: bool) -> void:
	var was_connected := connected
	if was_connected:
		_release_held_actions()
	active_device = device
	connected = true
	_hardware_connected = from_hardware
	device_name = p_name.strip_edges()
	if device_name.is_empty():
		device_name = "Bluetooth Controller #%d" % device
	device_guid = p_guid.strip_edges()
	profile_key = build_profile_key(device_guid, device_name)

	_raw_axes.fill(0.0)
	_raw_buttons.fill(0)
	_armed_level_state = false
	_last_event_usec = -1
	_last_pressed_button = -1

	var loaded := _load_profile_for_device(device_guid, device_name, from_hardware)
	if not loaded:
		var gamepad_like := _classify_as_gamepad(device, device_name, from_hardware)
		_apply_default_profile(gamepad_like, false)
	_rebuild_runtime_cache()

	if from_hardware:
		_poll_hardware_state()
		if OS.is_debug_build() and DisplayServer.get_name() != "headless":
			print_verbose("[BT] connected dev=%d name=%s guid=%s gamepad=%s" % [
				device, device_name, device_guid, str(is_gamepad_profile)])
	_update_auto_throttle_detection()
	_sync_initial_switch_states()

	status_text = "BT: " + _short_device_name()
	emit_signal("profile_changed", profile_key)
	emit_signal("status_changed", status_text)
	if not was_connected:
		emit_signal("connection_changed", true)


func _deactivate_device(check_disarm: bool) -> void:
	var was_connected := connected
	_release_held_actions()
	if check_disarm and _armed_level_state:
		_trigger_safety_disarm()
	_armed_level_state = false
	active_device = -1
	connected = false
	_hardware_connected = false
	device_name = ""
	device_guid = ""
	profile_key = ""
	_raw_axes.fill(0.0)
	_raw_buttons.fill(0)
	_bound_state.fill(0)
	_last_pressed_button = -1
	status_text = "BT: НЕ ПІДКЛЮЧЕНО"
	emit_signal("status_changed", status_text)
	if was_connected:
		emit_signal("connection_changed", false)


func _short_device_name() -> String:
	if device_name.length() <= 26:
		return device_name
	return device_name.substr(0, 25).strip_edges() + "…"


static func build_profile_key(p_guid: String, p_name: String) -> String:
	var g := p_guid.strip_edges()
	var n := p_name.strip_edges().to_lower()
	var raw := ""
	if not g.is_empty() and g != "00000000000000000000000000000000" and not n.is_empty():
		raw = g + "_" + n
	elif not g.is_empty() and g != "00000000000000000000000000000000":
		raw = g
	else:
		raw = n
	var out := ""
	for i in range(raw.length()):
		var c := raw.unicode_at(i)
		var is_alnum := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) \
				or (c >= 97 and c <= 122) or c == 95 or c == 45
		out += char(c) if is_alnum else "_"
	out = out.strip_edges()
	if out.is_empty():
		return "default_bt"
	return out.substr(0, 64)


static func _normalize_name_key(p_name: String) -> String:
	return build_profile_key("", p_name)


func _classify_as_gamepad(device: int, p_name: String, from_hardware: bool) -> bool:
	var lower := p_name.to_lower()
	for kw in RC_NAME_KEYWORDS:
		if lower.contains(kw):
			return false
	for kw in GAMEPAD_NAME_KEYWORDS:
		if lower.contains(kw):
			return true
	if from_hardware and device >= 0 and Input.is_joy_known(device):
		return true
	# Default unknown Bluetooth HID on iOS GCController to gamepad layout,
	# and unknown raw desktop HID to RC AETR unless known.
	return OS.get_name() == "iOS"


# ------------------------------------------------------------------ Status API

func is_active() -> bool:
	return connected and active_device >= 0


func is_elrs_overriding() -> bool:
	if _elrs_node == null or not is_instance_valid(_elrs_node):
		_elrs_node = get_node_or_null("/root/ElrsWifiInput")
	if _elrs_node == null:
		return false
	if _elrs_node.has_method("is_stream_active"):
		return bool(_elrs_node.call("is_stream_active"))
	return _elrs_node.get("valid") == true


## True when this autoload owns raw joypad button/axis events for the device
## so legacy InputMap / Level / RadioController handlers do not double-fire.
func consumes_raw_event(event: InputEvent) -> bool:
	if not is_active() or capture_mode or is_elrs_overriding():
		return false
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).device == active_device
	if event is InputEventJoypadMotion:
		return (event as InputEventJoypadMotion).device == active_device
	return false


func get_display_status(english: bool = false) -> Dictionary:
	var active_now := is_active()
	var text := ""
	if active_now:
		text = ("BT: " if english else "BT: ") + _short_device_name()
	else:
		text = "BT: DISCONNECTED" if english else "BT: НЕ ПІДКЛЮЧЕНО"
	return {
		"active": active_now,
		"state": "connected" if active_now else "disconnected",
		"text": text,
		"name": device_name,
		"guid": device_guid,
		"device": active_device,
		"profile_key": profile_key,
		"is_gamepad": is_gamepad_profile,
		"throttle_mode": throttle_mode,
		"throttle_centered": is_throttle_centered(),
	}


func get_last_event_latency_ms() -> float:
	if _last_event_usec < 0:
		return -1.0
	return float(Time.get_ticks_usec() - _last_event_usec) / 1000.0


# ------------------------------------------------------------------ Input & Tick

func _input(event: InputEvent) -> void:
	_in_input_callback = true
	handle_input_event(event)
	_in_input_callback = false


## Processes raw InputEventJoypadMotion and InputEventJoypadButton events.
## Zero allocations on hot paths.
func handle_input_event(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if not connected or active_device < 0:
			# Auto-attach if an OS joypad event arrives before joy_connection_changed.
			if Input.get_connected_joypads().has(motion.device):
				_activate_device(motion.device, Input.get_joy_name(motion.device),
						Input.get_joy_guid(motion.device), true)
			else:
				return
		if motion.device != active_device:
			return
		var ax := motion.axis
		if ax < 0 or ax >= AXIS_COUNT:
			return
		_raw_axes[ax] = clampf(motion.axis_value, -1.0, 1.0)
		_last_event_usec = Time.get_ticks_usec()
		if not capture_mode and not is_elrs_overriding():
			_evaluate_axis_actions(ax)
	elif event is InputEventJoypadButton:
		var btn := event as InputEventJoypadButton
		if not connected or active_device < 0:
			if Input.get_connected_joypads().has(btn.device):
				_activate_device(btn.device, Input.get_joy_name(btn.device),
						Input.get_joy_guid(btn.device), true)
			else:
				return
		if btn.device != active_device:
			return
		var idx := btn.button_index
		if idx < 0 or idx >= BUTTON_COUNT:
			return
		_raw_buttons[idx] = 1 if btn.pressed else 0
		if btn.pressed:
			_last_pressed_button = idx
		_last_event_usec = Time.get_ticks_usec()
		if not capture_mode and not is_elrs_overriding():
			_evaluate_button_actions(idx, btn.pressed)


func _physics_process(_delta: float) -> void:
	if not connected or active_device < 0:
		return
	if not _hardware_connected:
		return
	# Hot-plug disconnect is tracked via Input.joy_connection_changed so the
	# 120 Hz physics tick performs zero array allocations.
	_poll_hardware_state()
	if not capture_mode and not is_elrs_overriding():
		_evaluate_all_bound_actions()


func _poll_hardware_state() -> void:
	var dev := active_device
	for ax in range(AXIS_COUNT):
		_raw_axes[ax] = clampf(Input.get_joy_axis(dev, ax), -1.0, 1.0)
	if capture_mode:
		for b in range(BUTTON_COUNT):
			_raw_buttons[b] = 1 if Input.is_joy_button_pressed(dev, b) else 0
		return
	for i in range(_bound_count):
		if _bound_type[i] == BIND_BUTTON:
			var b := _bound_index[i]
			if b >= 0 and b < BUTTON_COUNT:
				_raw_buttons[b] = 1 if Input.is_joy_button_pressed(dev, b) else 0


# ------------------------------------------------------------------ Stick Readings

func raw_axis(axis_index: int) -> float:
	if axis_index < 0 or axis_index >= AXIS_COUNT:
		return 0.0
	return _raw_axes[axis_index]


func raw_button(button_index: int) -> bool:
	if button_index < 0 or button_index >= BUTTON_COUNT:
		return false
	return _raw_buttons[button_index] != 0


func raw_stick_axis(stick_name: String) -> float:
	match stick_name:
		"roll": return raw_axis(_roll_axis)
		"pitch": return raw_axis(_pitch_axis)
		"throttle": return raw_axis(_throttle_axis)
		"yaw": return raw_axis(_yaw_axis)
	return 0.0


func _normalize_bipolar(raw: float, lo: float, hi: float, center: float, inv: bool) -> float:
	var span := hi - lo
	if absf(span) < 0.05:
		return 0.0
	var pos_span := hi - center
	var neg_span := lo - center
	var value: float
	if absf(pos_span) < 0.001 or absf(neg_span) < 0.001:
		value = clampf((raw - lo) / span * 2.0 - 1.0, -1.0, 1.0)
	else:
		var delta := raw - center
		if absf(delta) < 0.0001:
			value = 0.0
		elif (delta > 0.0) == (pos_span > 0.0):
			value = clampf(delta / pos_span, -1.0, 1.0)
		else:
			value = clampf(-delta / neg_span, -1.0, 1.0)
	if inv:
		value = -value
	var dz := maxf(AXIS_DEADBAND, deadzone)
	if absf(value) <= dz:
		return 0.0
	return signf(value) * clampf((absf(value) - dz) / maxf(1.0 - dz, 0.01), 0.0, 1.0)


## Direct normalized roll (-1..+1): -1 = left, +1 = right.
func roll() -> float:
	if not connected:
		return 0.0
	var raw := _raw_axes[_roll_axis] if (_roll_axis >= 0 and _roll_axis < AXIS_COUNT) else 0.0
	return _normalize_bipolar(raw, _roll_min, _roll_max, _roll_center, _roll_inv)


## Direct normalized pitch (-1..+1): -1 = nose down / stick forward, +1 = nose up / stick back.
func pitch() -> float:
	if not connected:
		return 0.0
	var raw := _raw_axes[_pitch_axis] if (_pitch_axis >= 0 and _pitch_axis < AXIS_COUNT) else 0.0
	return _normalize_bipolar(raw, _pitch_min, _pitch_max, _pitch_center, _pitch_inv)


## Direct normalized yaw (-1..+1): -1 = left, +1 = right.
func yaw() -> float:
	if not connected:
		return 0.0
	var raw := _raw_axes[_yaw_axis] if (_yaw_axis >= 0 and _yaw_axis < AXIS_COUNT) else 0.0
	return _normalize_bipolar(raw, _yaw_min, _yaw_max, _yaw_center, _yaw_inv)


## Physical stick value without manual inversion (for HUD / 3D radio display).
func physical_stick(stick_name: String) -> float:
	if not connected:
		return 0.0
	match stick_name:
		"roll":
			var r := _raw_axes[_roll_axis] if (_roll_axis >= 0 and _roll_axis < AXIS_COUNT) else 0.0
			return _normalize_bipolar(r, _roll_min, _roll_max, _roll_center, false)
		"pitch":
			var p := _raw_axes[_pitch_axis] if (_pitch_axis >= 0 and _pitch_axis < AXIS_COUNT) else 0.0
			return _normalize_bipolar(p, _pitch_min, _pitch_max, _pitch_center, false)
		"yaw":
			var y := _raw_axes[_yaw_axis] if (_yaw_axis >= 0 and _yaw_axis < AXIS_COUNT) else 0.0
			return _normalize_bipolar(y, _yaw_min, _yaw_max, _yaw_center, false)
		"throttle":
			return throttle_signed(false)
	return 0.0


func is_throttle_centered() -> bool:
	if throttle_mode == "fpv_full":
		return false
	if throttle_mode == "gamepad_centered":
		return true
	return _detected_throttle_centered


## Signed throttle (-1..+1): -1 = bottom/idle, 0 = center, +1 = full up.
func throttle_signed(apply_invert: bool = true) -> float:
	if not connected:
		return -1.0
	var raw := _raw_axes[_throttle_axis] if (_throttle_axis >= 0 and _throttle_axis < AXIS_COUNT) else 0.0
	var inv := _throttle_inv if apply_invert else false
	if is_throttle_centered():
		return _normalize_bipolar(raw, _throttle_min, _throttle_max, _throttle_center, inv)
	var span := _throttle_max - _throttle_min
	if absf(span) < 0.05:
		return -1.0
	var t := clampf((raw - _throttle_min) / span, 0.0, 1.0)
	if inv:
		t = 1.0 - t
	var bottom_dz := maxf(THROTTLE_BOTTOM_DEADBAND, deadzone)
	if t <= bottom_dz:
		return -1.0
	var rescaled := clampf((t - bottom_dz) / maxf(1.0 - bottom_dz, 0.01), 0.0, 1.0)
	return rescaled * 2.0 - 1.0


## Direct normalized throttle power (0.0..1.0).
## Supports non-centered FPV throttle (-1..+1 or 0..+1) and centered gamepad throttle.
func throttle(armed: bool = false) -> float:
	if not connected:
		return 0.0
	var raw := _raw_axes[_throttle_axis] if (_throttle_axis >= 0 and _throttle_axis < AXIS_COUNT) else 0.0
	if is_throttle_centered():
		var signed := _normalize_bipolar(raw, _throttle_min, _throttle_max, _throttle_center, _throttle_inv)
		if not armed:
			return clampf(signed, 0.0, 1.0)
		var center_dz := maxf(0.05, deadzone)
		if absf(signed) < center_dz:
			return ASSIST_HOVER_THROTTLE
		if signed < 0.0:
			return clampf((signed + 1.0) * ASSIST_HOVER_THROTTLE, 0.0, ASSIST_HOVER_THROTTLE)
		return clampf(ASSIST_HOVER_THROTTLE + signed * (1.0 - ASSIST_HOVER_THROTTLE),
				ASSIST_HOVER_THROTTLE, 1.0)
	var span := _throttle_max - _throttle_min
	if absf(span) < 0.05:
		return 0.0
	var t := clampf((raw - _throttle_min) / span, 0.0, 1.0)
	if _throttle_inv:
		t = 1.0 - t
	var bottom_dz := maxf(THROTTLE_BOTTOM_DEADBAND, deadzone)
	if t <= bottom_dz:
		return 0.0
	return clampf((t - bottom_dz) / maxf(1.0 - bottom_dz, 0.01), 0.0, 1.0)


func _update_auto_throttle_detection() -> void:
	if throttle_mode == "fpv_full":
		_detected_throttle_centered = false
		return
	if throttle_mode == "gamepad_centered":
		_detected_throttle_centered = true
		return
	var cfg: Dictionary = stick_config.get("throttle", {})
	var calibrated := bool(cfg.get("calibrated", false))
	var lo := _throttle_min
	var hi := _throttle_max
	var span := absf(hi - lo)
	if calibrated and span > 0.2:
		# If calibrated resting center is near the idle end, it's an FPV non-centering stick.
		var dist_lo := absf(_throttle_center - lo) / span
		var dist_hi := absf(_throttle_center - hi) / span
		if dist_lo < 0.22 or dist_hi < 0.22:
			_detected_throttle_centered = false
			return
		_detected_throttle_centered = true
		return
	if not is_gamepad_profile:
		_detected_throttle_centered = false
		return
	# For auto-detected gamepads, inspect resting throttle sample.
	var sample := raw_axis(_throttle_axis)
	_detected_throttle_centered = absf(sample - _throttle_center) < 0.35


# ------------------------------------------------------------------ Switch & Action Engine

func _sync_initial_switch_states() -> void:
	for i in range(_bound_count):
		var btype := _bound_type[i]
		var idx := _bound_index[i]
		var on := false
		if btype == BIND_BUTTON and idx >= 0 and idx < BUTTON_COUNT:
			var raw_pressed := _raw_buttons[idx] != 0
			on = (not raw_pressed) if _bound_invert[i] != 0 else raw_pressed
		elif btype == BIND_AXIS and idx >= 0 and idx < AXIS_COUNT:
			on = _eval_axis_switch(_raw_axes[idx], _bound_th_high[i], _bound_th_low[i],
					_bound_invert[i] != 0, false)
		_bound_state[i] = 1 if on else 0
		# Treat any switch already latched ON at sync/level-entry as held long ago,
		# so the pilot's very first press of a latching button/wheel fires immediately.
		_bound_last_on_msec[i] = -10000
		if _bound_actions[i] == "arm" and _bound_mode[i] == MODE_LEVEL:
			_armed_level_state = on


func _eval_axis_switch(raw: float, th_high: float, th_low: float,
		inv: bool, prev_on: bool) -> bool:
	var v := -raw if inv else raw
	if prev_on:
		return v > th_low
	return v >= th_high


func _evaluate_axis_actions(axis_index: int) -> void:
	var raw := _raw_axes[axis_index]
	for i in range(_bound_count):
		if _bound_type[i] != BIND_AXIS or _bound_index[i] != axis_index:
			continue
		var prev_on := _bound_state[i] != 0
		var now_on := _eval_axis_switch(raw, _bound_th_high[i], _bound_th_low[i],
				_bound_invert[i] != 0, prev_on)
		if now_on != prev_on:
			_bound_state[i] = 1 if now_on else 0
			_fire_bound_transition(i, now_on)


func _evaluate_button_actions(button_index: int, pressed: bool) -> void:
	for i in range(_bound_count):
		if _bound_type[i] != BIND_BUTTON or _bound_index[i] != button_index:
			continue
		var now_on := (not pressed) if _bound_invert[i] != 0 else pressed
		var prev_on := _bound_state[i] != 0
		if now_on != prev_on:
			_bound_state[i] = 1 if now_on else 0
			_fire_bound_transition(i, now_on)


func _evaluate_all_bound_actions() -> void:
	for i in range(_bound_count):
		var btype := _bound_type[i]
		var idx := _bound_index[i]
		var prev_on := _bound_state[i] != 0
		var now_on := prev_on
		if btype == BIND_BUTTON and idx >= 0 and idx < BUTTON_COUNT:
			var raw_pressed := _raw_buttons[idx] != 0
			now_on = (not raw_pressed) if _bound_invert[i] != 0 else raw_pressed
		elif btype == BIND_AXIS and idx >= 0 and idx < AXIS_COUNT:
			now_on = _eval_axis_switch(_raw_axes[idx], _bound_th_high[i], _bound_th_low[i],
					_bound_invert[i] != 0, prev_on)
		if now_on != prev_on:
			_bound_state[i] = 1 if now_on else 0
			_fire_bound_transition(i, now_on)


func _fire_bound_transition(slot: int, on: bool) -> void:
	var action := _bound_actions[slot]
	var mode := _bound_mode[slot]
	var now_ms := Time.get_ticks_msec()
	emit_signal("action_triggered", action, on)

	# Unified ARM handling (mirrors ElrsWifiInput for level switches AND
	# supports clean momentary toggle buttons for Bluetooth gamepads).
	if action == "arm" or action == "toggle_arm":
		if on:
			_bound_last_on_msec[slot] = now_ms
		if mode == MODE_LEVEL:
			_armed_level_state = on
			emit_signal("arm_state_changed", on)
			_dispatch_action_event("arm", on, true)
			if on:
				_trigger_arm()
			else:
				_trigger_safety_disarm()
		else:
			emit_signal("arm_state_changed", on)
			if on:
				if not _is_operator_launch_active():
					_dispatch_action_event("toggle_arm", true, false)
		return

	var hold_level := (mode == MODE_LEVEL) or (action in HELD_ACTIONS)
	if hold_level:
		if on:
			_bound_last_on_msec[slot] = now_ms
		_dispatch_action_event(action, on, true)
		return

	if on:
		_bound_last_on_msec[slot] = now_ms
		_dispatch_action_event(action, true, false)
	elif not is_gamepad_profile and _bound_latch_pulse[slot] != 0:
		# RC transmitter latching push-push button (e.g. RadioMaster SD) or
		# CH9-CH16 scroll wheel (e.g. S1): fire cleanly on 1->0 as well once held
		# past the momentary-flick guard so every click / wheel turn works
		# (including the first move if it started latched), while quick taps
		# (< 450 ms) on momentary buttons never double-fire.
		var min_hold := LATCHING_INV_BTN_RETRIGGER_MS if (_bound_type[slot] == BIND_BUTTON and _bound_invert[slot] != 0) else LATCHING_AXIS_RETRIGGER_MS
		if (now_ms - _bound_last_on_msec[slot]) >= min_hold:
			_bound_last_on_msec[slot] = now_ms
			_dispatch_action_event(action, true, false)


func _dispatch_action_event(action: String, on: bool, hold_level: bool) -> void:
	if action.is_empty() or not InputMap.has_action(action):
		return
	# Godot 4.8 silently drops Input.parse_input_event() called re-entrantly
	# from inside an active _input() callback. Deferring to the end of the
	# current frame delivers the synthetic InputEventAction to every scene
	# _input() handler reliably on both Windows and iOS with zero frame loss.
	if _in_input_callback:
		call_deferred("_emit_action_event", action, on, hold_level)
	else:
		_emit_action_event(action, on, hold_level)


func _emit_action_event(action: String, on: bool, hold_level: bool) -> void:
	if action.is_empty() or not InputMap.has_action(action):
		return
	var event := InputEventAction.new()
	event.action = action
	event.pressed = on
	event.strength = 1.0 if on else 0.0
	# Parse the synthetic event BEFORE Input.action_press() (exact same order
	# as ElrsWifiInput) so scene _input handlers always see a clean press edge.
	Input.parse_input_event(event)
	if on:
		Input.action_press(action)
		if not hold_level:
			call_deferred("_release_action", action)
	else:
		Input.action_release(action)


func _release_action(action: String) -> void:
	if InputMap.has_action(action):
		Input.action_release(action)


func _release_held_actions() -> void:
	_release_action("arm")
	for act in HELD_ACTIONS:
		_release_action(act)


func _is_operator_launch_active() -> bool:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	var cur := tree.current_scene
	return cur.has_method("is_operator_launch_active") \
			and bool(cur.call("is_operator_launch_active"))


func _trigger_arm() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var cur := tree.current_scene
	if cur.has_method("is_operator_launch_active") \
			and bool(cur.call("is_operator_launch_active")):
		return
	var drone := cur.get_node_or_null("Drone")
	if drone != null:
		var fc = drone.get("flight_controller")
		if fc != null and fc.has_method("request_arm"):
			fc.request_arm(true)


func _trigger_safety_disarm() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var cur := tree.current_scene
	if cur.has_method("is_operator_launch_active") \
			and bool(cur.call("is_operator_launch_active")):
		return
	var drone := cur.get_node_or_null("Drone")
	if drone != null:
		var fc = drone.get("flight_controller")
		if fc != null and fc.has_method("request_disarm"):
			fc.request_disarm()


## True when a latching/level ARM switch on the Bluetooth controller is held ON.
## Momentary toggle buttons return false once released so arming never locks out.
func is_arm_switch_active() -> bool:
	if not is_active():
		return false
	for i in range(_bound_count):
		if _bound_actions[i] == "arm" and _bound_mode[i] == MODE_LEVEL:
			return _bound_state[i] != 0
	return _armed_level_state


func is_action_active(action: String) -> bool:
	if not is_active():
		return false
	var target := "arm" if action == "toggle_arm" else action
	for i in range(_bound_count):
		if _bound_actions[i] == target:
			return _bound_state[i] != 0
	return false


## Zero-allocation gameplay state query that prevents legacy InputMap joypad
## defaults from ghost-firing when a Bluetooth profile has rebound or cleared them.
func is_gameplay_action_pressed(action: String) -> bool:
	if not is_active() or is_elrs_overriding():
		return InputMap.has_action(action) and Input.is_action_pressed(action)
	if is_action_active(action):
		return true
	match action:
		"fire_weapon":
			return Input.is_key_pressed(KEY_V)
		"mode_horizon":
			return Input.is_key_pressed(KEY_H)
		"deploy_payload":
			return Input.is_key_pressed(KEY_G)
		"activate_payload":
			return Input.is_key_pressed(KEY_F)
	return false


# ------------------------------------------------------------------ Configuration API

func set_capture_mode(enabled_now: bool) -> void:
	capture_mode = enabled_now
	if not enabled_now and connected:
		_sync_initial_switch_states()


func set_deadzone(value: float, save_now: bool = true) -> void:
	deadzone = clampf(value, 0.0, 0.25)
	if save_now and connected:
		save_profile()


func set_throttle_mode(mode: String, save_now: bool = true) -> void:
	var clean := mode.to_lower()
	if not (clean in ["auto", "fpv_full", "gamepad_centered"]):
		clean = "auto"
	throttle_mode = clean
	_update_auto_throttle_detection()
	if save_now and connected:
		save_profile()


func set_throttle_range_preset(preset: String, save_now: bool = true) -> void:
	var cfg: Dictionary = stick_config.get("throttle", {})
	match preset:
		"fpv_bipolar":
			throttle_mode = "fpv_full"
			cfg["min"] = -1.0
			cfg["max"] = 1.0
			cfg["center"] = 0.0
			cfg["calibrated"] = true
		"fpv_unipolar":
			throttle_mode = "fpv_full"
			cfg["min"] = 0.0
			cfg["max"] = 1.0
			cfg["center"] = 0.0
			cfg["calibrated"] = true
		"gamepad_centered":
			throttle_mode = "gamepad_centered"
			cfg["min"] = 1.0
			cfg["max"] = -1.0
			cfg["center"] = 0.0
			cfg["calibrated"] = false
		_:
			throttle_mode = "auto"
	stick_config["throttle"] = cfg
	_rebuild_runtime_cache()
	_update_auto_throttle_detection()
	if save_now and connected:
		save_profile()


func get_stick_axis(stick_name: String) -> int:
	var cfg: Dictionary = stick_config.get(stick_name, {})
	return int(cfg.get("axis", -1))


func set_stick_axis(stick_name: String, axis_index: int, save_now: bool = true) -> void:
	if not (stick_name in STICKS):
		return
	var clamped := clampi(axis_index, 0, AXIS_COUNT - 1)
	var cfg: Dictionary = stick_config.get(stick_name, _default_stick_entry(clamped))
	var old_axis := int(cfg.get("axis", -1))
	# Prevent two sticks from silently sharing one physical axis.
	for other in STICKS:
		if other == stick_name:
			continue
		var ocfg: Dictionary = stick_config.get(other, {})
		if int(ocfg.get("axis", -1)) == clamped and old_axis >= 0:
			ocfg["axis"] = old_axis
			stick_config[other] = ocfg
	cfg["axis"] = clamped
	stick_config[stick_name] = cfg
	# Never leave an AUX action bound to a primary stick axis.
	_clear_actions_on_axis(clamped)
	_rebuild_runtime_cache()
	_update_auto_throttle_detection()
	if save_now and connected:
		save_profile()


func set_stick_invert(stick_name: String, inverted: bool, save_now: bool = true) -> void:
	if not (stick_name in STICKS):
		return
	var cfg: Dictionary = stick_config.get(stick_name, _default_stick_entry(0))
	cfg["invert"] = inverted
	stick_config[stick_name] = cfg
	_rebuild_runtime_cache()
	if save_now and connected:
		save_profile()


func is_stick_inverted(stick_name: String) -> bool:
	var cfg: Dictionary = stick_config.get(stick_name, {})
	return bool(cfg.get("invert", false))


## Store calibrated endpoints for one stick axis.
## `negative_end` is raw value at roll-left / pitch-forward / throttle-down / yaw-left;
## `positive_end` is the opposite extreme; `center` is measured rest position.
func set_stick_calibration(stick_name: String, negative_end: float,
		positive_end: float, center: float = NAN, axis_index: int = -1,
		save_now: bool = true) -> bool:
	if not (stick_name in STICKS):
		return false
	if absf(positive_end - negative_end) < 0.15:
		return false
	var cfg: Dictionary = stick_config.get(stick_name, _default_stick_entry(0))
	if axis_index >= 0 and axis_index < AXIS_COUNT:
		cfg["axis"] = axis_index
		_clear_actions_on_axis(axis_index)
	var mid := (negative_end + positive_end) * 0.5
	if is_nan(center):
		center = mid
	var low := minf(negative_end, positive_end)
	var high := maxf(negative_end, positive_end)
	cfg["min"] = negative_end
	cfg["max"] = positive_end
	if stick_name == "throttle":
		cfg["center"] = clampf(center, low, high)
	else:
		cfg["center"] = clampf(center, low + 0.01, high - 0.01)
	cfg["calibrated"] = true
	stick_config[stick_name] = cfg
	_rebuild_runtime_cache()
	if stick_name == "throttle":
		_update_auto_throttle_detection()
	if save_now and connected:
		save_profile()
	return true


func is_stick_axis(axis_index: int) -> bool:
	return axis_index == _roll_axis or axis_index == _pitch_axis \
			or axis_index == _throttle_axis or axis_index == _yaw_axis


func _clear_actions_on_axis(axis_index: int) -> void:
	for act in action_bindings.keys():
		var b: Dictionary = action_bindings[act]
		if String(b.get("type", "none")) == "axis" and int(b.get("index", -1)) == axis_index:
			action_bindings[act] = _empty_binding()


func get_action_binding(action: String) -> Dictionary:
	var b = action_bindings.get(action, null)
	if b is Dictionary:
		return (b as Dictionary).duplicate()
	return _empty_binding()


func bind_action_button(action: String, button_index: int, mode: String = "",
		save_now: bool = true, invert: bool = false) -> void:
	if action.is_empty():
		return
	var target_action := "arm" if action == "toggle_arm" else action
	if button_index < 0 or button_index >= BUTTON_COUNT:
		clear_action_binding(target_action, save_now)
		return
	var resolved_mode := mode
	if resolved_mode.is_empty():
		if target_action == "arm":
			resolved_mode = "toggle"
		elif target_action in HELD_ACTIONS:
			resolved_mode = "level"
		else:
			resolved_mode = "edge"
	# Clear conflicts on other actions using this button.
	for other in action_bindings.keys():
		if other == target_action or other == "toggle_arm":
			continue
		var ob: Dictionary = action_bindings[other]
		if String(ob.get("type", "none")) == "button" and int(ob.get("index", -1)) == button_index:
			action_bindings[other] = _empty_binding()
	var entry := {
		"type": "button",
		"index": button_index,
		"threshold_high": DEFAULT_TRIGGER_HIGH,
		"threshold_low": DEFAULT_TRIGGER_LOW,
		"invert": invert,
		"mode": resolved_mode,
	}
	action_bindings[target_action] = entry
	if target_action == "arm":
		action_bindings["toggle_arm"] = entry.duplicate()
	_rebuild_runtime_cache()
	_sync_initial_switch_states()
	if save_now and connected:
		save_profile()


func bind_action_axis(action: String, axis_index: int,
		threshold_high: float = DEFAULT_BIPOLAR_HIGH,
		threshold_low: float = DEFAULT_BIPOLAR_LOW,
		invert: bool = false, mode: String = "",
		save_now: bool = true) -> bool:
	if action.is_empty():
		return false
	var target_action := "arm" if action == "toggle_arm" else action
	if axis_index < 0 or axis_index >= AXIS_COUNT:
		clear_action_binding(target_action, save_now)
		return true
	# Never bind an AUX action onto a primary flight stick axis (same rule as ELRS).
	if is_stick_axis(axis_index):
		return false
	var th_hi := threshold_high
	var th_lo := threshold_low
	if th_lo >= th_hi:
		th_lo = th_hi - 0.15
	var resolved_mode := mode
	if resolved_mode.is_empty():
		if target_action == "arm" or target_action in HELD_ACTIONS:
			resolved_mode = "level"
		else:
			resolved_mode = "edge"
	# Clear conflicting actions on the same axis+polarity.
	for other in action_bindings.keys():
		if other == target_action or other == "toggle_arm":
			continue
		var ob: Dictionary = action_bindings[other]
		if String(ob.get("type", "none")) == "axis" \
				and int(ob.get("index", -1)) == axis_index \
				and bool(ob.get("invert", false)) == invert:
			action_bindings[other] = _empty_binding()
	var entry := {
		"type": "axis",
		"index": axis_index,
		"threshold_high": th_hi,
		"threshold_low": th_lo,
		"invert": invert,
		"mode": resolved_mode,
	}
	action_bindings[target_action] = entry
	if target_action == "arm":
		action_bindings["toggle_arm"] = entry.duplicate()
	_rebuild_runtime_cache()
	_sync_initial_switch_states()
	if save_now and connected:
		save_profile()
	return true


## Computes threshold & hysteresis from observed (baseline -> target) axis travel.
## Handles ALL Bluetooth/HID axis ranges accurately:
##   - Unipolar 0..+1 / 0..-1 (triggers, DirectInput sliders, 3-pos 0/0.5/1)
##   - Inverted unipolar +1..0 / -1..0 (e.g. ELRS BLE HID latching buttons like SD)
##   - Bipolar -1..+1 / +1..-1 (2-pos and 3-pos RC switches, including mid-travel)
func bind_action_axis_from_delta(action: String, axis_index: int,
		baseline: float, target: float, save_now: bool = true) -> bool:
	var delta := target - baseline
	if absf(delta) < 0.25:
		return false
	var inv := delta < 0.0
	var v_base := -baseline if inv else baseline
	var v_targ := -target if inv else target
	# Case 1: Resting near 0.0 and moving toward +1.0 (or -1.0 when inv):
	# unipolar trigger / 0..+1 slider / 3-pos center -> end.
	if absf(v_base) < 0.25 and v_targ >= 0.25:
		return bind_action_axis(action, axis_index, 0.42, 0.18, inv, "", save_now)
	# Case 2: Resting at extreme (+1.0 with inv, or -1.0 without inv) and target
	# landed near 0.0 (unipolar +1->0 like ELRS BLE SD, or bipolar caught mid-travel).
	# (-0.35 / -0.65) cleanly separates rest (-1.0) from active (0.0 OR +1.0)!
	if v_base < -0.40 and absf(v_targ) < 0.25:
		return bind_action_axis(action, axis_index, DEFAULT_UNIPOLAR_INV_HIGH, DEFAULT_UNIPOLAR_INV_LOW, inv, "", save_now)
	# Case 3: Full bipolar swing (-1 -> +1 or +1 -> -1). Using (0.45 / 0.15)
	# works for 2-pos switches AND lets 3-pos switches reset cleanly at 0.0.
	if v_base < -0.40 and v_targ >= 0.25:
		return bind_action_axis(action, axis_index, DEFAULT_SWITCH_HIGH, DEFAULT_SWITCH_LOW, inv, "", save_now)
	# Case 4: Partial upper/lower segment (e.g. 0.5 -> 1.0 on a 3-pos switch).
	var mid := (v_base + v_targ) * 0.5
	var hyst := clampf((v_targ - v_base) * 0.18, 0.06, 0.15)
	return bind_action_axis(action, axis_index, mid + hyst, mid - hyst, inv, "", save_now)


func clear_action_binding(action: String, save_now: bool = true) -> void:
	var target_action := "arm" if action == "toggle_arm" else action
	action_bindings[target_action] = _empty_binding()
	if target_action == "arm":
		action_bindings["toggle_arm"] = _empty_binding()
	_rebuild_runtime_cache()
	if save_now and connected:
		save_profile()


func describe_action_binding(action: String, english: bool = false) -> String:
	var key := "arm" if action == "toggle_arm" else action
	var b: Dictionary = action_bindings.get(key, {})
	var btype := String(b.get("type", "none"))
	var idx := int(b.get("index", -1))
	if btype == "button" and idx >= 0:
		return "BTN %s" % button_short_name(idx)
	if btype == "axis" and idx >= 0:
		var sign_tag := "−" if bool(b.get("invert", false)) else "+"
		return ("AX %d (%s)" if english else "ВІСЬ %d (%s)") % [idx + 1, sign_tag]
	return "OFF" if english else "ВИМК."


func describe_stick_axis(stick_name: String, english: bool = false) -> String:
	var ax := get_stick_axis(stick_name)
	if ax < 0:
		return "—"
	var inv_tag := (" (inv)" if english else " (інв)") if is_stick_inverted(stick_name) else ""
	return "%s%s" % [axis_short_name(ax, english), inv_tag]


static func axis_short_name(axis_index: int, english: bool = false) -> String:
	match axis_index:
		JOY_AXIS_LEFT_X: return "AX 1 (LX)" if english else "ВІСЬ 1 (LX)"
		JOY_AXIS_LEFT_Y: return "AX 2 (LY)" if english else "ВІСЬ 2 (LY)"
		JOY_AXIS_RIGHT_X: return "AX 3 (RX)" if english else "ВІСЬ 3 (RX)"
		JOY_AXIS_RIGHT_Y: return "AX 4 (RY)" if english else "ВІСЬ 4 (RY)"
		JOY_AXIS_TRIGGER_LEFT: return "AX 5 (LT)" if english else "ВІСЬ 5 (LT)"
		JOY_AXIS_TRIGGER_RIGHT: return "AX 6 (RT)" if english else "ВІСЬ 6 (RT)"
	return ("AX %d" if english else "ВІСЬ %d") % [axis_index + 1]


static func button_short_name(button_index: int) -> String:
	match button_index:
		JOY_BUTTON_A: return "A"
		JOY_BUTTON_B: return "B"
		JOY_BUTTON_X: return "X"
		JOY_BUTTON_Y: return "Y"
		JOY_BUTTON_BACK: return "Back"
		JOY_BUTTON_GUIDE: return "Guide"
		JOY_BUTTON_START: return "Start"
		JOY_BUTTON_LEFT_STICK: return "L3"
		JOY_BUTTON_RIGHT_STICK: return "R3"
		JOY_BUTTON_LEFT_SHOULDER: return "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB"
		JOY_BUTTON_DPAD_UP: return "D-Up"
		JOY_BUTTON_DPAD_DOWN: return "D-Down"
		JOY_BUTTON_DPAD_LEFT: return "D-Left"
		JOY_BUTTON_DPAD_RIGHT: return "D-Right"
		JOY_BUTTON_MISC1: return "Misc"
	return "#%d" % button_index


# ------------------------------------------------------------------ Auto-Detect Helpers

func capture_baseline() -> void:
	if connected and _hardware_connected and active_device >= 0:
		var dev := active_device
		for ax in range(AXIS_COUNT):
			_raw_axes[ax] = clampf(Input.get_joy_axis(dev, ax), -1.0, 1.0)
		for b in range(BUTTON_COUNT):
			_raw_buttons[b] = 1 if Input.is_joy_button_pressed(dev, b) else 0
	for i in range(AXIS_COUNT):
		_baseline_axes[i] = _raw_axes[i]
	for b in range(BUTTON_COUNT):
		_baseline_buttons[b] = _raw_buttons[b]


## Returns moved axis index (0..15), or -1 if none crossed `threshold`.
## Set `exclude_sticks = true` when capturing AUX switches.
func detect_moved_axis(threshold: float = 0.28, exclude_sticks: bool = false) -> int:
	var best_ax := -1
	var best_delta := 0.0
	for ax in range(AXIS_COUNT):
		if exclude_sticks and is_stick_axis(ax):
			continue
		var d := absf(_raw_axes[ax] - _baseline_axes[ax])
		if d >= threshold and d > best_delta:
			best_delta = d
			best_ax = ax
	return best_ax


## Detects either a digital button change (0->1 OR 1->0, e.g. CH9-CH16 wheel/switch)
## OR a moved non-stick analog axis (including pots / scroll wheels).
## Returns {} when nothing moved yet, or:
##   {"type": "button", "index": int, "invert": bool}
##   {"type": "axis", "index": int, "baseline": float, "value": float}
func detect_action_input(axis_threshold: float = 0.28) -> Dictionary:
	for b in range(BUTTON_COUNT):
		if _raw_buttons[b] != _baseline_buttons[b]:
			return {
				"type": "button",
				"index": b,
				"invert": (_raw_buttons[b] == 0 and _baseline_buttons[b] != 0),
			}
	var ax := detect_moved_axis(axis_threshold, true)
	if ax >= 0:
		return {
			"type": "axis",
			"index": ax,
			"baseline": _baseline_axes[ax],
			"value": _raw_axes[ax],
		}
	return {}


# ------------------------------------------------------------------ Presets

func apply_gamepad_preset(save_now: bool = true) -> void:
	_apply_default_profile(true, save_now)


func apply_fpv_aetr_preset(save_now: bool = true) -> void:
	_apply_default_profile(false, save_now)


func apply_fpv_taer_preset(save_now: bool = true) -> void:
	_apply_default_profile(false, false)
	stick_config["throttle"] = _default_stick_entry(0, -1.0, 1.0, 0.0)
	stick_config["roll"] = _default_stick_entry(1, -1.0, 1.0, 0.0)
	stick_config["pitch"] = _default_stick_entry(2, 1.0, -1.0, 0.0)
	stick_config["yaw"] = _default_stick_entry(3, -1.0, 1.0, 0.0)
	throttle_mode = "fpv_full"
	_rebuild_runtime_cache()
	_update_auto_throttle_detection()
	_sync_initial_switch_states()
	if save_now and connected:
		save_profile()


func reset_current_profile(save_now: bool = true) -> void:
	var gamepad_like := _classify_as_gamepad(active_device, device_name, _hardware_connected)
	_apply_default_profile(gamepad_like, save_now)


func _reset_to_default_structures(gamepad_like: bool) -> void:
	_apply_default_profile(gamepad_like, false)


func _default_stick_entry(axis_index: int, lo: float = -1.0, hi: float = 1.0,
		center: float = 0.0, inv: bool = false) -> Dictionary:
	return {
		"axis": axis_index,
		"min": lo,
		"max": hi,
		"center": center,
		"invert": inv,
		"calibrated": false,
	}


func _empty_binding() -> Dictionary:
	return {
		"type": "none",
		"index": -1,
		"threshold_high": DEFAULT_BIPOLAR_HIGH,
		"threshold_low": DEFAULT_BIPOLAR_LOW,
		"invert": false,
		"mode": "edge",
	}


func _apply_default_profile(gamepad_like: bool, save_now: bool) -> void:
	is_gamepad_profile = gamepad_like
	deadzone = DEFAULT_DEADZONE
	stick_config.clear()
	action_bindings.clear()
	for act in ALL_ACTIONS:
		action_bindings[act] = _empty_binding()

	if gamepad_like:
		# Standard Bluetooth gamepad (Xbox / PlayStation / MFi / iOS GCController)
		# Left stick = Yaw (X) + Throttle (Y, up = -1.0), Right stick = Roll (X) + Pitch (Y, up = -1.0)
		throttle_mode = "auto"
		stick_config["yaw"] = _default_stick_entry(JOY_AXIS_LEFT_X, -1.0, 1.0, 0.0)
		stick_config["throttle"] = _default_stick_entry(JOY_AXIS_LEFT_Y, 1.0, -1.0, 0.0)
		stick_config["roll"] = _default_stick_entry(JOY_AXIS_RIGHT_X, -1.0, 1.0, 0.0)
		stick_config["pitch"] = _default_stick_entry(JOY_AXIS_RIGHT_Y, -1.0, 1.0, 0.0)

		var arm_entry := {
			"type": "button", "index": JOY_BUTTON_RIGHT_STICK,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "toggle",
		}
		action_bindings["arm"] = arm_entry
		action_bindings["toggle_arm"] = arm_entry.duplicate()
		action_bindings["deploy_payload"] = {
			"type": "button", "index": JOY_BUTTON_X,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "edge",
		}
		action_bindings["activate_payload"] = {
			"type": "button", "index": JOY_BUTTON_Y,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "edge",
		}
		action_bindings["fire_weapon"] = {
			"type": "button", "index": JOY_BUTTON_RIGHT_SHOULDER,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "level",
		}
		action_bindings["cycle_flight_modes"] = {
			"type": "button", "index": JOY_BUTTON_A,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "edge",
		}
		action_bindings["respawn"] = {
			"type": "button", "index": JOY_BUTTON_LEFT_SHOULDER,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "edge",
		}
		action_bindings["altitude_hold"] = {
			"type": "button", "index": JOY_BUTTON_LEFT_STICK,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "level",
		}
		action_bindings["mode_horizon"] = {
			"type": "button", "index": JOY_BUTTON_DPAD_UP,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "level",
		}
		action_bindings["mode_angle"] = {
			"type": "button", "index": JOY_BUTTON_DPAD_RIGHT,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "level",
		}
		action_bindings["mode_turtle"] = {
			"type": "button", "index": JOY_BUTTON_DPAD_DOWN,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "level",
		}
		action_bindings["cycle_video_mode"] = {
			"type": "button", "index": JOY_BUTTON_DPAD_LEFT,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "edge",
		}
		action_bindings["pause_menu"] = {
			"type": "button", "index": JOY_BUTTON_START if MenuUI.is_mobile_ui() else JOY_BUTTON_BACK,
			"threshold_high": DEFAULT_TRIGGER_HIGH, "threshold_low": DEFAULT_TRIGGER_LOW,
			"invert": false, "mode": "edge",
		}
	else:
		# FPV RC Transmitter over Bluetooth HID (EdgeTX / RadioMaster / OpenTX)
		# Default AETR matching ElrsWifiInput: CH1=Roll, CH2=Pitch, CH3=Throttle, CH4=Yaw
		# Only ARM (AUX1 / Axis 4) is bound out of the box (ELRS v2 safe-defaults policy).
		throttle_mode = "fpv_full"
		stick_config["roll"] = _default_stick_entry(0, -1.0, 1.0, 0.0)
		stick_config["pitch"] = _default_stick_entry(1, 1.0, -1.0, 0.0)
		stick_config["throttle"] = _default_stick_entry(2, -1.0, 1.0, 0.0)
		stick_config["yaw"] = _default_stick_entry(3, -1.0, 1.0, 0.0)
		var rc_arm := {
			"type": "axis", "index": 4,
			"threshold_high": DEFAULT_BIPOLAR_HIGH, "threshold_low": DEFAULT_BIPOLAR_LOW,
			"invert": false, "mode": "level",
		}
		action_bindings["arm"] = rc_arm
		action_bindings["toggle_arm"] = rc_arm.duplicate()

	_rebuild_runtime_cache()
	_update_auto_throttle_detection()
	_sync_initial_switch_states()
	if save_now and connected:
		save_profile()


func _rebuild_runtime_cache() -> void:
	var r: Dictionary = stick_config.get("roll", {})
	_roll_axis = clampi(int(r.get("axis", JOY_AXIS_RIGHT_X)), 0, AXIS_COUNT - 1)
	_roll_min = float(r.get("min", -1.0))
	_roll_max = float(r.get("max", 1.0))
	_roll_center = float(r.get("center", 0.0))
	_roll_inv = bool(r.get("invert", false))

	var p: Dictionary = stick_config.get("pitch", {})
	_pitch_axis = clampi(int(p.get("axis", JOY_AXIS_RIGHT_Y)), 0, AXIS_COUNT - 1)
	_pitch_min = float(p.get("min", -1.0))
	_pitch_max = float(p.get("max", 1.0))
	_pitch_center = float(p.get("center", 0.0))
	_pitch_inv = bool(p.get("invert", false))

	var t: Dictionary = stick_config.get("throttle", {})
	_throttle_axis = clampi(int(t.get("axis", JOY_AXIS_LEFT_Y)), 0, AXIS_COUNT - 1)
	_throttle_min = float(t.get("min", 1.0))
	_throttle_max = float(t.get("max", -1.0))
	_throttle_center = float(t.get("center", 0.0))
	_throttle_inv = bool(t.get("invert", false))

	var y: Dictionary = stick_config.get("yaw", {})
	_yaw_axis = clampi(int(y.get("axis", JOY_AXIS_LEFT_X)), 0, AXIS_COUNT - 1)
	_yaw_min = float(y.get("min", -1.0))
	_yaw_max = float(y.get("max", 1.0))
	_yaw_center = float(y.get("center", 0.0))
	_yaw_inv = bool(y.get("invert", false))

	_bound_actions.clear()
	var types := PackedInt32Array()
	var indices := PackedInt32Array()
	var th_highs := PackedFloat32Array()
	var th_lows := PackedFloat32Array()
	var inverts := PackedByteArray()
	var modes := PackedInt32Array()
	var states := PackedByteArray()
	var last_on := PackedInt64Array()
	var latch_pulses := PackedByteArray()

	for act in ALL_ACTIONS:
		# "arm" and "toggle_arm" share one authoritative slot ("arm") so an
		# arming input never fires twice.
		if act == "toggle_arm":
			continue
		var b: Dictionary = action_bindings.get(act, {})
		var btype_str := String(b.get("type", "none"))
		var idx := int(b.get("index", -1))
		if btype_str == "none" or idx < 0:
			continue
		if btype_str == "axis" and is_stick_axis(idx):
			continue
		var btype := BIND_BUTTON if btype_str == "button" else (BIND_AXIS if btype_str == "axis" else BIND_NONE)
		if btype == BIND_NONE:
			continue
		var mode_str := String(b.get("mode", "edge"))
		var mode_i := MODE_LEVEL if mode_str == "level" else (MODE_TOGGLE if mode_str == "toggle" else MODE_EDGE)
		var inv_b := 1 if bool(b.get("invert", false)) else 0
		var is_latch_pulse := 1 if (mode_i == MODE_EDGE and (act in LATCHING_PULSE_ACTIONS)) else 0
		_bound_actions.append(act)
		types.append(btype)
		indices.append(idx)
		th_highs.append(float(b.get("threshold_high", DEFAULT_BIPOLAR_HIGH)))
		th_lows.append(float(b.get("threshold_low", DEFAULT_BIPOLAR_LOW)))
		inverts.append(inv_b)
		modes.append(mode_i)
		states.append(0)
		last_on.append(-10000)
		latch_pulses.append(is_latch_pulse)

	_bound_count = _bound_actions.size()
	_bound_type = types
	_bound_index = indices
	_bound_th_high = th_highs
	_bound_th_low = th_lows
	_bound_invert = inverts
	_bound_mode = modes
	_bound_state = states
	_bound_last_on_msec = last_on
	_bound_latch_pulse = latch_pulses


# ------------------------------------------------------------------ Persistence (user://)

func _load_global_prefs() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(config_path) != OK:
		return
	_preferred_guid = str(cfg.get_value("bluetooth", "preferred_guid", ""))


func save_profile() -> int:
	if profile_key.is_empty():
		return ERR_UNCONFIGURED
	var dir_path := ProjectSettings.globalize_path(config_path).get_base_dir()
	if not dir_path.is_empty() and not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var cfg := ConfigFile.new()
	cfg.load(config_path)
	cfg.set_value("bluetooth", "version", CONFIG_VERSION)
	cfg.set_value("bluetooth", "last_profile_key", profile_key)
	if not device_guid.is_empty():
		cfg.set_value("bluetooth", "preferred_guid", device_guid)
		_preferred_guid = device_guid

	var section := "profile_" + profile_key
	cfg.set_value(section, "name", device_name)
	cfg.set_value(section, "name_key", _normalize_name_key(device_name))
	cfg.set_value(section, "guid", device_guid)
	cfg.set_value(section, "is_gamepad_profile", is_gamepad_profile)
	cfg.set_value(section, "throttle_mode", throttle_mode)
	cfg.set_value(section, "deadzone", deadzone)

	for stick_name in STICKS:
		var s: Dictionary = stick_config.get(stick_name, {})
		cfg.set_value(section, "stick_%s_axis" % stick_name, int(s.get("axis", 0)))
		cfg.set_value(section, "stick_%s_min" % stick_name, float(s.get("min", -1.0)))
		cfg.set_value(section, "stick_%s_max" % stick_name, float(s.get("max", 1.0)))
		cfg.set_value(section, "stick_%s_center" % stick_name, float(s.get("center", 0.0)))
		cfg.set_value(section, "stick_%s_invert" % stick_name, bool(s.get("invert", false)))
		cfg.set_value(section, "stick_%s_calibrated" % stick_name, bool(s.get("calibrated", false)))

	for act in ALL_ACTIONS:
		var b: Dictionary = action_bindings.get(act, _empty_binding())
		cfg.set_value(section, "action_%s_type" % act, String(b.get("type", "none")))
		cfg.set_value(section, "action_%s_index" % act, int(b.get("index", -1)))
		cfg.set_value(section, "action_%s_th_high" % act, float(b.get("threshold_high", DEFAULT_BIPOLAR_HIGH)))
		cfg.set_value(section, "action_%s_th_low" % act, float(b.get("threshold_low", DEFAULT_BIPOLAR_LOW)))
		cfg.set_value(section, "action_%s_invert" % act, bool(b.get("invert", false)))
		cfg.set_value(section, "action_%s_mode" % act, String(b.get("mode", "edge")))

	return cfg.save(config_path)


func _load_profile_for_device(p_guid: String, p_name: String, from_hardware: bool) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(config_path) != OK:
		return false

	var exact_section := "profile_" + build_profile_key(p_guid, p_name)
	var section := ""
	if cfg.has_section(exact_section):
		section = exact_section
	else:
		# Fallback match by normalized controller name (handles BT GUID drift across reconnects).
		var want_name_key := _normalize_name_key(p_name)
		for sec in cfg.get_sections():
			if not sec.begins_with("profile_"):
				continue
			if str(cfg.get_value(sec, "name_key", "")) == want_name_key and not want_name_key.is_empty():
				section = sec
				break

	if section.is_empty():
		return false

	var default_gamepad := _classify_as_gamepad(active_device, p_name, from_hardware)
	is_gamepad_profile = bool(cfg.get_value(section, "is_gamepad_profile", default_gamepad))
	throttle_mode = str(cfg.get_value(section, "throttle_mode", "auto"))
	deadzone = clampf(float(cfg.get_value(section, "deadzone", DEFAULT_DEADZONE)), 0.0, 0.25)

	stick_config.clear()
	for stick_name in STICKS:
		stick_config[stick_name] = {
			"axis": clampi(int(cfg.get_value(section, "stick_%s_axis" % stick_name, 0)), 0, AXIS_COUNT - 1),
			"min": float(cfg.get_value(section, "stick_%s_min" % stick_name, -1.0)),
			"max": float(cfg.get_value(section, "stick_%s_max" % stick_name, 1.0)),
			"center": float(cfg.get_value(section, "stick_%s_center" % stick_name, 0.0)),
			"invert": bool(cfg.get_value(section, "stick_%s_invert" % stick_name, false)),
			"calibrated": bool(cfg.get_value(section, "stick_%s_calibrated" % stick_name, false)),
		}

	var cfg_version := int(cfg.get_value("bluetooth", "version", 1))
	var migrated := false
	action_bindings.clear()
	for act in ALL_ACTIONS:
		var btype := str(cfg.get_value(section, "action_%s_type" % act, "none"))
		var idx := int(cfg.get_value(section, "action_%s_index" % act, -1))
		if not (btype in ["none", "button", "axis"]) or idx < -1:
			btype = "none"
			idx = -1
		var th_hi := float(cfg.get_value(section, "action_%s_th_high" % act, DEFAULT_BIPOLAR_HIGH))
		var th_lo := float(cfg.get_value(section, "action_%s_th_low" % act, DEFAULT_BIPOLAR_LOW))
		var inv := bool(cfg.get_value(section, "action_%s_invert" % act, false))
		# Migrate v1 profiles: an inverted axis saved with (+0.25 / -0.15) is
		# mathematically unreachable on unipolar 0..+1 HID axes (like ELRS BLE SD);
		# (-0.35 / -0.65) handles both unipolar +1->0 AND bipolar +1->-1 cleanly.
		# Likewise, a non-inverted 3-pos RC axis with (+0.20 / -0.20) sticks ON at 0.0;
		# (0.45 / 0.15) resets cleanly at 0.0 while keeping +1.0 active.
		if cfg_version < 2 and btype == "axis" and not is_gamepad_profile:
			if inv and is_equal_approx(th_hi, DEFAULT_BIPOLAR_HIGH) and is_equal_approx(th_lo, DEFAULT_BIPOLAR_LOW):
				th_hi = DEFAULT_UNIPOLAR_INV_HIGH
				th_lo = DEFAULT_UNIPOLAR_INV_LOW
				migrated = true
			elif not inv and th_hi > 0.0 and th_hi < 0.30 and th_lo < 0.0 and act != "arm" and act != "toggle_arm":
				th_hi = DEFAULT_SWITCH_HIGH
				th_lo = DEFAULT_SWITCH_LOW
				migrated = true
		action_bindings[act] = {
			"type": btype,
			"index": idx,
			"threshold_high": th_hi,
			"threshold_low": th_lo,
			"invert": inv,
			"mode": str(cfg.get_value(section, "action_%s_mode" % act, "edge")),
		}

	# Keep arm and toggle_arm synchronized.
	if String((action_bindings.get("arm", {}) as Dictionary).get("type", "none")) == "none" \
			and String((action_bindings.get("toggle_arm", {}) as Dictionary).get("type", "none")) != "none":
		action_bindings["arm"] = (action_bindings["toggle_arm"] as Dictionary).duplicate()
	elif String((action_bindings.get("arm", {}) as Dictionary).get("type", "none")) != "none":
		action_bindings["toggle_arm"] = (action_bindings["arm"] as Dictionary).duplicate()

	if migrated:
		save_profile()
	return true
